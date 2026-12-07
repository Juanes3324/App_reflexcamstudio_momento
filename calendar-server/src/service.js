const { CalendarError, monthRange, dayOf, dayRange, busyDays, eventId } = require('./calendar');
const { randomUUID } = require('node:crypto');

function createService({ db, calendar, fieldValue, now = Date.now }) {
  async function availability(month) {
    const { start, end } = monthRange(month);
    const [busy, locks] = await Promise.all([
      calendar.freeBusy(start, end),
      db.collection('calendarDays').where('day', '>=', `${month}-01`)
        .where('day', '<', dayOf(end)).get(),
    ]);
    const days = busyDays(month, busy);
    for (const doc of locks.docs) days.add(doc.data().day);
    return { unavailableDays: [...days].sort() };
  }

  async function respond(uid, requestId, status, amount, note) {
    if (typeof requestId !== 'string' || !/^[A-Za-z0-9_-]{1,128}$/.test(requestId) ||
        !['quoted', 'approved', 'rejected'].includes(status) ||
        typeof note !== 'string' || note.trim().length > 2000 ||
        (status === 'rejected' ? amount !== null :
          !Number.isInteger(amount) || amount <= 0 || amount > 1000000000)) {
      throw new CalendarError(400, 'Revisa la respuesta y la cotización.');
    }
    note = note.trim();
    const ref = db.collection('serviceRequests').doc(requestId);
    const audit = db.collection('auditLogs').doc();
    const snapshot = await ref.get();
    if (!snapshot.exists) throw new CalendarError(404, 'La solicitud no existe.');
    const data = snapshot.data();
    if (!data.scheduledAt || typeof data.scheduledAt.toMillis !== 'function') {
      throw new Error('La solicitud no tiene una fecha válida.');
    }
    const day = dayOf(data.scheduledAt.toMillis());
    const range = dayRange(day);
    const lock = db.collection('calendarDays').doc(day);
    const profile = db.collection('userProfiles').doc(uid);
    function checkAdmin(snapshot) {
      if (!snapshot.exists || snapshot.data().active === false ||
          !['super_admin', 'admin', 'project_manager'].includes(snapshot.data().role)) {
        throw new CalendarError(403, 'La cuenta ya no tiene permiso para responder solicitudes.');
      }
    }

    if (status !== 'approved') {
      await db.runTransaction(async (tx) => {
        const [current, locked, admin] = await Promise.all([tx.get(ref), tx.get(lock), tx.get(profile)]);
        checkAdmin(admin);
        if (!current.exists) throw new CalendarError(404, 'La solicitud no existe.');
        if (current.data().status === 'approved') {
          throw new CalendarError(409, 'Una solicitud aprobada no se puede modificar.');
        }
        if (locked.exists && locked.data().requestId === requestId) {
          throw new CalendarError(409, 'Hay una aprobación pendiente; vuelve a intentar aprobarla.');
        }
        writeResponse(tx, ref, audit, current.data().status, uid, requestId, status, amount, note);
      });
      return;
    }
    if (range.end <= now()) throw new CalendarError(409, 'La fecha ya pasó.');

    const operationId = randomUUID();
    const alreadyApproved = await db.runTransaction(async (tx) => {
      const [current, locked, admin] = await Promise.all([tx.get(ref), tx.get(lock), tx.get(profile)]);
      checkAdmin(admin);
      if (!current.exists) throw new CalendarError(404, 'La solicitud no existe.');
      const currentData = current.data();
      if (currentData.status === 'approved') {
        if (!locked.exists || locked.data().requestId !== requestId || locked.data().eventId !== eventId(requestId)) {
          throw new CalendarError(409, 'Esta aprobación anterior no está vinculada al calendario; requiere revisión.');
        }
        if (currentData.quoteAmount !== amount || currentData.adminNote !== note) {
          throw new CalendarError(409, 'Una solicitud aprobada no se puede modificar.');
        }
        return true;
      }
      if (locked.exists && locked.data().requestId !== requestId) {
        throw new CalendarError(409, 'Este día ya no está disponible.');
      }
      if (locked.exists && locked.data().operationId) {
        throw new CalendarError(409, 'Esta aprobación ya está en proceso; inténtalo más tarde.');
      }
      if (!locked.exists) {
        tx.create(lock, { day, requestId, operationId, attempted: false, createdAt: fieldValue.serverTimestamp() });
      } else {
        tx.update(lock, { operationId });
      }
      return false;
    });
    if (alreadyApproved) return;

    try {
      const id = eventId(requestId);
      const existing = await calendar.getEvent(id);
      if (existing) {
        if (existing.status === 'cancelled' ||
            existing.extendedProperties?.private?.reflexcamRequest !== requestId ||
            existing.start?.date !== day || existing.end?.date !== dayOf(range.end)) {
          throw new Error('El evento de calendario no coincide con la solicitud; requiere revisión.');
        }
      } else {
        const busy = await calendar.freeBusy(range.start, range.end);
        if (busyDays(day.slice(0, 7), busy).has(day)) {
          await db.runTransaction(async (tx) => {
            const current = await tx.get(lock);
            if (current.exists && current.data().operationId === operationId && !current.data().attempted) {
              tx.delete(lock);
            }
          });
          throw new CalendarError(409, 'Este día ya no está disponible en Google Calendar.');
        }
        await db.runTransaction(async (tx) => {
          const current = await tx.get(lock);
          if (!current.exists || current.data().operationId !== operationId) {
            throw new Error('El bloqueo de calendario no está disponible.');
          }
          tx.update(lock, { attempted: true });
        });
        await calendar.createEvent({
          id,
          summary: 'Sesión Reflexcam',
          visibility: 'private',
          transparency: 'opaque',
          start: { date: day },
          end: { date: dayOf(range.end) },
          extendedProperties: { private: { reflexcamRequest: requestId } },
        });
      }

      await db.runTransaction(async (tx) => {
        const [current, locked, admin] = await Promise.all([tx.get(ref), tx.get(lock), tx.get(profile)]);
        checkAdmin(admin);
        if (!current.exists || !locked.exists || locked.data().operationId !== operationId) {
          throw new Error('No se pudo completar la aprobación; requiere revisión.');
        }
        if (current.data().status === 'approved') {
          if (current.data().quoteAmount !== amount || current.data().adminNote !== note) {
            throw new CalendarError(409, 'Una solicitud aprobada no se puede modificar.');
          }
          return;
        }
        writeResponse(tx, ref, audit, current.data().status, uid, requestId, status, amount, note);
        tx.update(lock, { eventId: id, operationId: null, approvedAt: fieldValue.serverTimestamp() });
      });
    } finally {
      await db.runTransaction(async (tx) => {
        const current = await tx.get(lock);
        if (current.exists && current.data().operationId === operationId) {
          tx.update(lock, { operationId: null });
        }
      });
    }
  }

  function writeResponse(tx, ref, audit, previousStatus, uid, requestId, status, amount, note) {
    tx.update(ref, {
      status, quoteAmount: amount, adminNote: note,
      lastAuditId: audit.id, updatedAt: fieldValue.serverTimestamp(),
    });
    tx.create(audit, {
      actorUid: uid, action: 'respond_service_request', entityType: 'serviceRequest',
      entityId: requestId, details: { previousStatus, status, quoteAmount: amount, adminNote: note },
      createdAt: fieldValue.serverTimestamp(),
    });
  }
  return { availability, respond };
}

module.exports = { createService };
