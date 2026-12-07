const test = require('node:test');
const assert = require('node:assert/strict');
const { busyDays, dayRange, eventId } = require('../src/calendar');
const { createService } = require('../src/service');

function fakeDatabase(initial) {
  const docs = new Map(Object.entries(initial));
  let auditId = 0;
  let chain = Promise.resolve();
  function snapshot(path) {
    return { exists: docs.has(path), data: () => docs.get(path) };
  }
  function ref(path) {
    return { path, id: path.split('/').pop(), get: async () => snapshot(path) };
  }
  const db = {
    collection(name) {
      return {
        doc(id) { return ref(`${name}/${id || `audit-${++auditId}`}`); },
        where() {
          return {
            where(_field, _op, end) {
              return {
                async get() {
                  return { docs: [...docs.entries()]
                    .filter(([path, value]) => path.startsWith(`${name}/`) && value.day < end)
                    .map(([, value]) => ({ data: () => value })) };
                },
              };
            },
          };
        },
      };
    },
    runTransaction(callback) {
      const run = async () => {
        const writes = [];
        const tx = {
          get: async (target) => snapshot(target.path),
          create: (target, value) => writes.push(() => docs.set(target.path, value)),
          update: (target, value) => writes.push(() => docs.set(target.path, { ...docs.get(target.path), ...value })),
          delete: (target) => writes.push(() => docs.delete(target.path)),
        };
        const result = await callback(tx);
        for (const write of writes) write();
        return result;
      };
      const result = chain.then(run);
      chain = result.catch(() => {});
      return result;
    },
  };
  return { db, docs };
}

function fixture() {
  const timestamp = Date.parse('2030-04-15T15:00:00Z');
  const { db, docs } = fakeDatabase({
    'userProfiles/admin': { role: 'admin', active: true },
    'serviceRequests/a': { status: 'pending', scheduledAt: { toMillis: () => timestamp } },
    'serviceRequests/b': { status: 'pending', scheduledAt: { toMillis: () => timestamp } },
  });
  let busy = [];
  let failAfterCreate = false;
  const events = new Map();
  const calendar = {
    async freeBusy() { return busy; },
    async getEvent(id) { return events.get(id) || null; },
    async createEvent(event) {
      events.set(event.id, event);
      if (failAfterCreate) throw new Error('connection lost');
    },
  };
  return {
    docs, events,
    setBusy: (value) => { busy = value; },
    failAfterCreate: (value) => { failAfterCreate = value; },
    service: createService({
      db, calendar, fieldValue: { serverTimestamp: () => 'server-time' },
      now: () => Date.parse('2030-04-01T05:00:00Z'),
    }),
  };
}

test('busy intervals map to Colombian calendar days across midnight', () => {
  const days = busyDays('2030-04', [
    { start: '2030-04-01T04:30:00Z', end: '2030-04-01T05:30:00Z' },
    { start: '2030-04-15T23:00:00Z', end: '2030-04-16T05:00:00Z' },
    { start: '2030-05-01T04:59:00Z', end: '2030-05-01T05:01:00Z' },
  ]);
  assert.deepEqual([...days], ['2030-04-01', '2030-04-15', '2030-04-30']);
  assert.equal(dayRange('2030-04-15').end - dayRange('2030-04-15').start, 86400000);
  assert.throws(() => dayRange('2030-02-30'));
});

test('approval creates one all-day event and blocks another request', async () => {
  const f = fixture();
  await f.service.respond('admin', 'a', 'approved', 100, 'confirmado');
  const event = f.events.get(eventId('a'));
  assert.deepEqual(event.start, { date: '2030-04-15' });
  assert.deepEqual(event.end, { date: '2030-04-16' });
  assert.equal(f.docs.get('serviceRequests/a').status, 'approved');
  assert.deepEqual((await f.service.availability('2030-04')).unavailableDays, ['2030-04-15']);
  await assert.rejects(() => f.service.respond('admin', 'b', 'approved', 100, ''), /no está disponible/);
  await assert.rejects(() => f.service.respond('admin', 'a', 'rejected', null, ''), /no se puede modificar/);
  await f.service.respond('admin', 'a', 'approved', 100, 'confirmado');
  assert.equal(f.events.size, 1);
});

test('calendar conflict blocks approval without exposing event details', async () => {
  const f = fixture();
  f.setBusy([{ start: '2030-04-15T12:00:00Z', end: '2030-04-15T13:00:00Z' }]);
  await assert.rejects(() => f.service.respond('admin', 'a', 'approved', 100, ''), /no está disponible/);
  assert.equal(f.docs.get('serviceRequests/a').status, 'pending');
  assert.equal(f.events.size, 0);
  assert.equal(f.docs.has('calendarDays/2030-04-15'), false);
  f.setBusy([]);
  await f.service.respond('admin', 'b', 'approved', 100, '');
  assert.equal(f.docs.get('serviceRequests/b').status, 'approved');
});

test('retry recovers an event created before an interrupted response', async () => {
  const f = fixture();
  f.failAfterCreate(true);
  await assert.rejects(() => f.service.respond('admin', 'a', 'approved', 100, ''), /connection lost/);
  assert.equal(f.docs.get('serviceRequests/a').status, 'pending');
  f.failAfterCreate(false);
  await f.service.respond('admin', 'a', 'approved', 100, '');
  assert.equal(f.docs.get('serviceRequests/a').status, 'approved');
  assert.equal(f.events.size, 1);
});

test('concurrent approvals cannot reserve the same day', async () => {
  const f = fixture();
  const results = await Promise.allSettled([
    f.service.respond('admin', 'a', 'approved', 100, ''),
    f.service.respond('admin', 'b', 'approved', 100, ''),
  ]);
  assert.equal(results.filter((result) => result.status === 'fulfilled').length, 1);
  assert.equal(results.filter((result) => result.status === 'rejected').length, 1);
  assert.equal(f.events.size, 1);
  assert.equal(['a', 'b'].filter((id) => f.docs.get(`serviceRequests/${id}`).status === 'approved').length, 1);
});

test('a concurrent retry of the same request cannot disturb its lock', async () => {
  const f = fixture();
  f.docs.set('calendarDays/2030-04-15', {
    day: '2030-04-15', requestId: 'a', operationId: 'in-progress', attempted: false,
  });
  await assert.rejects(() => f.service.respond('admin', 'a', 'approved', 100, ''), /en proceso/);
  assert.equal(f.docs.get('calendarDays/2030-04-15').operationId, 'in-progress');
  assert.equal(f.events.size, 0);
});

test('revoked administrative access cannot approve a request', async () => {
  const f = fixture();
  f.docs.set('userProfiles/admin', { role: 'customer', active: true });
  await assert.rejects(() => f.service.respond('admin', 'a', 'approved', 100, ''), /permiso/);
  assert.equal(f.events.size, 0);
});
