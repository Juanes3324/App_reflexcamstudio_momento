const http = require('node:http');
const { initializeApp, applicationDefault } = require('firebase-admin/app');
const { getAuth } = require('firebase-admin/auth');
const { getFirestore, FieldValue } = require('firebase-admin/firestore');
const { GoogleAuth } = require('google-auth-library');
const { CalendarError } = require('./calendar');
const { createService } = require('./service');

const calendarId = process.env.GOOGLE_CALENDAR_ID;
const projectId = process.env.GOOGLE_CLOUD_PROJECT;
if (!calendarId || !projectId) {
  throw new Error('Configura GOOGLE_CALENDAR_ID y GOOGLE_CLOUD_PROJECT.');
}

initializeApp({ credential: applicationDefault(), projectId });
const db = getFirestore();
const google = new GoogleAuth({ scopes: ['https://www.googleapis.com/auth/calendar.events', 'https://www.googleapis.com/auth/calendar.freebusy', 'https://www.googleapis.com/auth/calendar.readonly'] });
const calendarUrl = `https://www.googleapis.com/calendar/v3/calendars/${encodeURIComponent(calendarId)}`;

async function calendarClient() {
  const client = await google.getClient();
  const response = await client.request({ url: calendarUrl, timeout: 15000 });
  if (response.data.timeZone !== 'America/Bogota') {
    throw new CalendarError(503, 'El calendario debe tener la zona horaria America/Bogota.');
  }
  return client;
}

const calendar = {
  async freeBusy(start, end) {
    const client = await calendarClient();
    const response = await client.request({
      url: 'https://www.googleapis.com/calendar/v3/freeBusy',
      method: 'POST',
      timeout: 15000,
      data: { timeMin: new Date(start).toISOString(), timeMax: new Date(end).toISOString(), items: [{ id: calendarId }] },
    });
    const result = response.data.calendars?.[calendarId];
    if (!result || result.errors?.length || !Array.isArray(result.busy)) {
      throw new Error('No se pudo consultar la disponibilidad en Google Calendar.');
    }
    return result.busy;
  },
  async getEvent(id) {
    const client = await calendarClient();
    try {
      return (await client.request({ url: `${calendarUrl}/events/${id}`, timeout: 15000 })).data;
    } catch (error) {
      if (error.response?.status === 404 || error.response?.status === 410) return null;
      throw error;
    }
  },
  async createEvent(event) {
    const client = await calendarClient();
    await client.request({ url: `${calendarUrl}/events`, method: 'POST', data: event, timeout: 15000 });
  },
};

const service = createService({ db, calendar, fieldValue: FieldValue });

async function authenticate(req) {
  const match = /^Bearer (.+)$/.exec(req.headers.authorization || '');
  if (!match) throw new CalendarError(401, 'Inicia sesión para continuar.');
  let token;
  try {
    token = await getAuth().verifyIdToken(match[1], true);
  } catch (error) {
    if (error.code?.startsWith('auth/')) {
      throw new CalendarError(401, 'La sesión no es válida o ha caducado.');
    }
    throw error;
  }
  const profile = await db.collection('userProfiles').doc(token.uid).get();
  if (!profile.exists || profile.data().active === false) {
    throw new CalendarError(403, 'La cuenta no está autorizada.');
  }
  return { uid: token.uid, role: profile.data().role };
}

async function bodyJson(req) {
  let body = '';
  for await (const chunk of req) {
    body += chunk;
    if (body.length > 10000) throw new CalendarError(413, 'La solicitud es demasiado grande.');
  }
  try {
    const parsed = JSON.parse(body);
    if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) throw new Error('invalid');
    return parsed;
  } catch {
    throw new CalendarError(400, 'La solicitud no tiene un formato válido.');
  }
}

function send(res, status, data) {
  res.writeHead(status, {
    'Content-Type': 'application/json; charset=utf-8',
    'Cache-Control': 'no-store',
    'Access-Control-Allow-Origin': '*',
    'Access-Control-Allow-Headers': 'Authorization, Content-Type',
    'Access-Control-Allow-Methods': 'GET, POST, OPTIONS',
  });
  res.end(JSON.stringify(data));
}

http.createServer(async (req, res) => {
  if (req.method === 'OPTIONS') return send(res, 204, {});
  try {
    const user = await authenticate(req);
    const settings = await db.collection('settings').doc('calendar').get();
    if (!settings.exists || settings.data().enabled !== true) {
      throw new CalendarError(503, 'La integración de calendario no está habilitada.');
    }
    const url = new URL(req.url, 'http://localhost');
    if (req.method === 'GET' && url.pathname === '/availability') {
      if (!['customer', 'super_admin', 'admin', 'project_manager'].includes(user.role)) {
        throw new CalendarError(403, 'No tienes permiso para consultar la disponibilidad.');
      }
      return send(res, 200, await service.availability(url.searchParams.get('month') || ''));
    }
    if (req.method === 'POST' && url.pathname === '/responses') {
      if (!['super_admin', 'admin', 'project_manager'].includes(user.role)) {
        throw new CalendarError(403, 'No tienes permiso para responder solicitudes.');
      }
      const body = await bodyJson(req);
      await service.respond(user.uid, body.requestId, body.status, body.quoteAmount, body.note);
      return send(res, 200, { ok: true });
    }
    throw new CalendarError(404, 'Ruta no encontrada.');
  } catch (error) {
    if (!(error instanceof CalendarError)) {
      console.error('Error en integración de calendario:', error.name);
    }
    return send(res, error instanceof CalendarError ? error.status : 500, {
      error: error instanceof CalendarError
        ? error.message
        : 'No se pudo completar la operación. Contacta al administrador.',
    });
  }
}).listen(Number(process.env.PORT || 8080), '0.0.0.0', () => {
  console.log('Servicio de calendario iniciado.');
});
