const assert = require('node:assert/strict');
const test = require('node:test');

const project = process.env.GCLOUD_PROJECT || 'demo-reflexcam';
const host = process.env.FIRESTORE_EMULATOR_HOST;
if (!host) throw new Error('FIRESTORE_EMULATOR_HOST is required');
const root = `projects/${project}/databases/(default)/documents`;
const base = `http://${host}/v1/${root}`;
const now = new Date('2026-01-01T00:00:00Z');
const titles = [
  'Solicitud recibida',
  'Cotización y aprobación',
  'Planificación',
  'Producción audiovisual',
  'Edición y postproducción',
  'Revisión',
  'Entrega final',
  'Proyecto finalizado',
];
const progress = [0, 1429, 2857, 4286, 5714, 7143, 8571, 10000];

function value(input) {
  if (input === null) return { nullValue: null };
  if (input instanceof Date) return { timestampValue: input.toISOString() };
  if (typeof input === 'string') return { stringValue: input };
  if (typeof input === 'boolean') return { booleanValue: input };
  if (typeof input === 'number') return { integerValue: String(input) };
  if (Array.isArray(input)) return { arrayValue: { values: input.map(value) } };
  return { mapValue: { fields: fields(input) } };
}
function fields(input) {
  return Object.fromEntries(Object.entries(input).map(([key, item]) => [key, value(item)]));
}
function jwt(uid) {
  const encode = (input) => Buffer.from(JSON.stringify(input)).toString('base64url');
  return `${encode({ alg: 'none', typ: 'JWT' })}.${encode({
    iss: `https://securetoken.google.com/${project}`,
    aud: project,
    sub: uid,
    user_id: uid,
    iat: 1700000000,
    exp: 4102444800,
    firebase: { sign_in_provider: 'password' },
  })}.`;
}
function write(path, data) {
  return { update: { name: `${root}/${path}`, fields: fields(data) } };
}
function writeWithTime(path, data, names) {
  return {
    ...write(path, data),
    updateTransforms: names.map((fieldPath) => ({ fieldPath, setToServerValue: 'REQUEST_TIME' })),
  };
}
async function request(path, token, body) {
  const response = await fetch(`${base}${path}`, {
    method: body === undefined ? 'GET' : 'POST',
    headers: {
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
  return { status: response.status, text: await response.text() };
}
async function commit(token, writes) {
  return request(':commit', token, { writes });
}
function standard(selected) {
  return {
    bookingId: '',
    clientUid: 'client',
    businessId: 'business-a',
    title: 'Proyecto',
    status: selected === 7 ? 'completed' : 'active',
    currentPhaseId: `phase_${selected + 1}`,
    progressBasisPoints: progress[selected],
    phases: titles.map((title, index) => {
      const status = index < selected || selected === 7
        ? 'completed' : index === selected ? 'in_progress' : 'pending';
      return {
        id: `phase_${index + 1}`,
        title,
        description: '',
        order: index + 1,
        status,
        updatedAt: index <= selected ? now : null,
        ...(status === 'completed' ? { completedAt: now } : {}),
      };
    }),
    createdAt: now,
    updatedAt: now,
  };
}
function projectChange(path, before, after, auditId, legacy = false, observation = '') {
  const projectId = path.split('/').pop();
  const histories = after.phases.flatMap((phase, index) => {
    const previousStatus = legacy ? 'pending' : before.phases[index].status;
    const note = phase.id === after.currentPhaseId ? observation : '';
    if (previousStatus === phase.status && !note) return [];
    return [writeWithTime(`${path}/history/${auditId}-${index}`, {
      phaseId: phase.id,
      phaseTitle: phase.title,
      previousStatus,
      status: phase.status,
      observation: note,
      actorUid: 'admin',
      auditId,
    }, ['createdAt'])];
  });
  const selectedIndex = after.phases.findIndex((phase) => phase.id === after.currentPhaseId);
  const selectedHistory = histories.find((history) =>
    history.update.name.endsWith(`/history/${auditId}-${selectedIndex}`));
  return [
    write(path, {
      ...after,
      lastAuditId: auditId,
      ...(selectedHistory
        ? { lastHistoryId: `${auditId}-${selectedIndex}` }
        : before.lastHistoryId ? { lastHistoryId: before.lastHistoryId } : {}),
    }),
    writeWithTime(`auditLogs/${auditId}`, {
      actorUid: 'admin',
      action: legacy ? 'migrate_project_timeline' : 'select_project_phase',
      entityType: 'project',
      entityId: projectId,
      details: {
        previousPhaseId: before.currentPhaseId,
        phaseId: after.currentPhaseId,
        progressBasisPoints: after.progressBasisPoints,
        observation,
      },
    }, ['createdAt']),
    ...histories,
  ];
}
function ok(result) {
  assert.equal(result.status, 200, result.text);
}
function denied(result) {
  assert.equal(result.status, 403, result.text);
}

test('project list includes only the assigned business', async () => {
  const client = jwt('home-client');
  ok(await commit('owner', [
    write('userProfiles/home-client', { role: 'customer', active: true, businessId: 'home-a' }),
    write('businesses/home-a', { name: 'A', contactEmail: '', active: true, createdAt: now, updatedAt: now }),
    write('businesses/home-b', { name: 'B', contactEmail: '', active: true, createdAt: now, updatedAt: now }),
    write('projects/home-active', { ...standard(3), businessId: 'home-a' }),
    write('projects/home-completed', { ...standard(7), businessId: 'home-a' }),
    write('projects/home-other', { ...standard(3), businessId: 'home-b' }),
  ]));
  const query = businessId => ({
    structuredQuery: {
      from: [{ collectionId: 'projects' }],
      where: { fieldFilter: { field: { fieldPath: 'businessId' }, op: 'EQUAL', value: value(businessId) } },
    },
  });
  const result = await request(':runQuery', client, query('home-a'));
  ok(result);
  assert.match(result.text, /projects\/home-active/);
  assert.match(result.text, /projects\/home-completed/);
  assert.doesNotMatch(result.text, /projects\/home-other/);
  denied(await request(':runQuery', client, query('home-b')));
});

test('timeline rules protect progress and preserve legacy migrations', async () => {
  const admin = jwt('admin');
  const client = jwt('client');
  const other = jwt('other');
  const legacy = {
    bookingId: '',
    clientUid: 'client',
    title: 'Anterior',
    status: 'active',
    currentPhaseId: 'old_1',
    phases: [{ id: 'old_1', title: 'Original', status: 'in_progress' }],
    createdAt: now,
    updatedAt: now,
  };
  ok(await commit('owner', [
    write('userProfiles/admin', { role: 'super_admin', active: true }),
    write('userProfiles/client', { role: 'customer', active: true, businessId: 'business-a' }),
    write('userProfiles/colleague', { role: 'customer', active: true, businessId: 'business-a' }),
    write('userProfiles/other', { role: 'customer', active: true, businessId: 'business-b' }),
    write('businesses/business-a', { name: 'A', contactEmail: '', active: true, createdAt: now, updatedAt: now }),
    write('businesses/business-b', { name: 'B', contactEmail: '', active: true, createdAt: now, updatedAt: now }),
    write('projects/legacy', legacy),
    write('projects/legacy/history/original', { phaseTitle: 'Original' }),
    write('galleryPhotos/legacy-photo', { projectId: 'legacy', clientUid: 'client' }),
    write('projects/other-project', { ...standard(0), clientUid: 'other', businessId: 'business-b' }),
    write('galleryPhotos/other-photo', { projectId: 'other-project', clientUid: 'other' }),
    write('bookings/old-booking', { userId: 'client' }),
    write('projects/old-booking', { ...legacy, bookingId: 'old-booking' }),
  ]));

  denied(await commit(admin, [write('projects/new', standard(1))]));
  denied(await commit(admin, [write('projects/new', { ...standard(0), businessId: 'business-b' })]));
  denied(await commit(admin, [write('projects/new', { ...standard(0), businessId: '' })]));
  ok(await commit(admin, [write('projects/new', standard(0))]));
  ok(await request('/projects/new', client));
  ok(await request('/projects/new', jwt('colleague')));
  denied(await request('/projects/new', other));
  denied(await commit(client, [write('projects/new', standard(1))]));
  denied(await request('/projects/legacy', client));
  denied(await request('/galleryPhotos/legacy-photo', client));

  denied(await commit(admin, [write('projects/new', standard(1))]));
  const forged = projectChange('projects/new', standard(0), standard(1), 'forged');
  forged[1].update.fields.details.mapValue.fields.previousPhaseId = value('phase_8');
  denied(await commit(admin, forged));
  const missingHistory = projectChange('projects/new', standard(0), standard(1), 'missing-history');
  denied(await commit(admin, missingHistory.slice(0, 2)));
  const forgedHistory = projectChange('projects/new', standard(0), standard(1), 'forged-history');
  forgedHistory[2].update.fields.previousStatus = value('pending');
  denied(await commit(admin, forgedHistory));
  denied(await commit(admin, [writeWithTime('projects/new/history/standalone', {
    phaseId: 'phase_1',
    phaseTitle: titles[0],
    previousStatus: 'pending',
    status: 'completed',
    observation: '',
    actorUid: 'admin',
    auditId: 'phase-1',
  }, ['createdAt'])]));
  let previous = standard(0);
  for (let index = 1; index < 8; index++) {
    const next = standard(index);
    ok(await commit(admin, projectChange('projects/new', previous, next, `phase-${index}`)));
    previous = { ...next, lastAuditId: `phase-${index}`, lastHistoryId: `phase-${index}-${index}` };
  }
  ok(await commit(admin, projectChange('projects/new', previous, standard(1), 'phase-back')));
  previous = { ...standard(1), lastAuditId: 'phase-back', lastHistoryId: 'phase-back-1' };
  ok(await commit(admin, projectChange('projects/new', previous, standard(1), 'phase-note', false, 'Revisado')));
  previous = { ...standard(1), lastAuditId: 'phase-note', lastHistoryId: 'phase-note-1' };
  ok(await commit(admin, projectChange('projects/new', previous, standard(1), 'phase-unchanged')));
  previous = { ...previous, lastAuditId: 'phase-unchanged' };
  const invalidPhase = standard(1);
  invalidPhase.phases[0].status = 'pending';
  denied(await commit(admin, projectChange('projects/new', previous, invalidPhase, 'invalid-phase')));
  const first = standard(0);
  const last = standard(7);
  ok(await commit(admin, [write('projects/batch', first)]));
  ok(await commit(admin, [
    ...projectChange('projects/batch', first, last, 'phase-batch'),
  ]));
  const invalid = standard(1);
  invalid.progressBasisPoints = 2857;
  denied(await commit(admin, projectChange('projects/new', previous, invalid, 'invalid-progress')));

  ok(await commit(admin, [write('projects/legacy', { ...legacy, businessId: 'business-a' })]));
  ok(await request('/projects/legacy', client));
  ok(await request('/galleryPhotos/legacy-photo', client));
  denied(await request('/galleryPhotos/legacy-photo', other));
  denied(await commit(admin, [write('projects/legacy', { ...legacy, businessId: 'business-b' })]));
  denied(await request('/bookings/old-booking', client));
  denied(await commit(client, [write('bookings/old-booking', { userId: 'client', businessId: 'business-a' })]));
  ok(await commit(admin, [
    write('projects/old-booking', { ...legacy, bookingId: 'old-booking', businessId: 'business-a' }),
    write('bookings/old-booking', { userId: 'client', businessId: 'business-a' }),
  ]));
  ok(await request('/bookings/old-booking', client));
  denied(await request('/bookings/old-booking', other));
  ok(await commit('owner', [write('userProfiles/client', {
    role: 'customer', active: true, businessId: 'business-b',
  })]));
  denied(await request('/projects/legacy', client));
  denied(await request('/galleryPhotos/legacy-photo', client));
  denied(await request('/bookings/old-booking', client));
  ok(await commit('owner', [write('userProfiles/client', {
    role: 'customer', active: true, businessId: 'business-a',
  })]));
  const galleryQuery = {
    structuredQuery: {
      from: [{ collectionId: 'galleryPhotos' }],
      where: { fieldFilter: { field: { fieldPath: 'projectId' }, op: 'EQUAL', value: value('legacy') } },
    },
  };
  const myGallery = await request(':runQuery', client, galleryQuery);
  ok(myGallery);
  assert.match(myGallery.text, /legacy-photo/);
  denied(await request(':runQuery', other, galleryQuery));
  const otherGalleryQuery = structuredClone(galleryQuery);
  otherGalleryQuery.structuredQuery.where.fieldFilter.value = value('other-project');
  denied(await request(':runQuery', client, otherGalleryQuery));
  const myProjectsQuery = {
    structuredQuery: {
      from: [{ collectionId: 'projects' }],
      where: { fieldFilter: { field: { fieldPath: 'businessId' }, op: 'EQUAL', value: value('business-a') } },
    },
  };
  const myProjects = await request(':runQuery', client, myProjectsQuery);
  ok(myProjects);
  assert.match(myProjects.text, /projects\/new/);
  assert.doesNotMatch(myProjects.text, /other-project/);
  denied(await request(':runQuery', client, { structuredQuery: { from: [{ collectionId: 'projects' }] } }));

  const migrated = { ...standard(6), title: legacy.title, timelineBackupId: 'backup' };
  const legacyAssigned = { ...legacy, businessId: 'business-a' };
  denied(await commit(admin, projectChange('projects/legacy', legacyAssigned, migrated, 'migration-missing-backup', true)));
  const backup = {
    phases: legacy.phases,
    currentPhaseId: legacy.currentPhaseId,
    status: legacy.status,
    actorUid: 'admin',
    createdAt: now,
  };
  ok(await commit(admin, [
    ...projectChange('projects/legacy', legacyAssigned, migrated, 'migration', true),
    write('projects/legacy/timelineBackups/backup', backup),
  ]));
  const originalHistory = await request('/projects/legacy/history/original', client);
  ok(originalHistory);
  assert.equal(JSON.parse(originalHistory.text).fields.phaseTitle.stringValue, 'Original');
  denied(await request('/projects/legacy/history/original', other));
  const savedBackup = await request('/projects/legacy/timelineBackups/backup', admin);
  ok(savedBackup);
  assert.deepEqual(JSON.parse(savedBackup.text).fields.phases, value(legacy.phases));
  denied(await request('/projects/legacy/timelineBackups/backup', client));
  denied(await commit(admin, [write('projects/legacy/timelineBackups/backup', backup)]));
});

test('business assignment and role changes require authorized accounts', async () => {
  const admin = jwt('security-admin');
  const client = jwt('security-client');
  const other = jwt('security-other');
  const userManager = jwt('security-user-manager');
  const profile = (role, extra = {}) => ({ role, active: true, updatedAt: now, ...extra });
  const business = { name: 'Negocio A', contactEmail: '', active: true, createdAt: now, updatedAt: now };
  const clientProfile = profile('customer');
  ok(await commit('owner', [
    write('userProfiles/security-admin', profile('super_admin')),
    write('userProfiles/security-client', clientProfile),
    write('userProfiles/security-other', profile('customer', { businessId: 'security-business-b' })),
    write('userProfiles/security-user-manager', profile('user_manager')),
    write('userProfiles/security-inactive', profile('customer', { active: false, businessId: 'security-business-a' })),
    write('businesses/security-business-a', business),
    write('businesses/security-business-b', { ...business, name: 'Negocio B' }),
  ]));

  denied(await commit(client, [write('userProfiles/security-client', { ...clientProfile, role: 'super_admin' })]));
  denied(await commit(client, [write('userProfiles/security-client', { ...clientProfile, businessId: 'security-business-a' })]));
  denied(await commit(admin, [write('userProfiles/security-client', { ...clientProfile, businessId: 'missing-business' })]));
  denied(await commit(userManager, [write('userProfiles/security-client', { ...clientProfile, role: 'project_manager' })]));
  ok(await commit(admin, [write('userProfiles/security-client', { ...clientProfile, businessId: 'security-business-a' })]));
  ok(await request('/businesses/security-business-a', client));
  denied(await request('/businesses/security-business-b', client));
  denied(await request('/businesses/security-business-a', other));
  denied(await request('/businesses/security-business-a', jwt('security-inactive')));
  denied(await commit(client, [write('businesses/security-business-a', { ...business, name: 'Alterado' })]));
});

test('manual requests require an approved business and only admins can quote', async () => {
  const admin = jwt('request-admin');
  const client = jwt('request-client');
  const colleague = jwt('request-colleague');
  const other = jwt('request-other');
  const pending = jwt('request-pending');
  const activeBusiness = { name: 'A', contactEmail: '', active: true, createdAt: now, updatedAt: now };
  ok(await commit('owner', [
    write('userProfiles/request-admin', { role: 'admin', active: true }),
    write('userProfiles/request-client', { role: 'customer', active: true, businessId: 'request-business-a' }),
    write('userProfiles/request-colleague', { role: 'customer', active: true, businessId: 'request-business-a' }),
    write('userProfiles/request-other', { role: 'customer', active: true, businessId: 'request-business-b' }),
    write('userProfiles/request-pending', { role: 'customer', active: true }),
    write('businesses/request-business-a', activeBusiness),
    write('businesses/request-business-b', { ...activeBusiness, name: 'B' }),
  ]));
  const requestData = {
    userId: 'request-client',
    businessId: 'request-business-a',
    serviceIds: ['photo'],
    serviceTitles: ['Fotografía'],
    extraIds: [],
    scheduledAt: new Date('2035-01-01T00:00:00Z'),
    location: { type: 'external', address: 'Pereira' },
    logistics: '',
    fingerprint: 'test',
    status: 'pending',
    quoteAmount: null,
    adminNote: '',
  };
  const create = (data) => writeWithTime('serviceRequests/request-1', data, ['createdAt', 'updatedAt', 'acceptedTermsAt']);
  denied(await commit(other, [create(requestData)]));
  denied(await commit(pending, [create({ ...requestData, userId: 'request-pending' })]));
  denied(await commit(client, [create({ ...requestData, status: 'approved', quoteAmount: 1 })]));
  denied(await commit(client, [create({ ...requestData, serviceIds: ['photo', 'photo'], serviceTitles: ['A', 'B'] })]));
  denied(await commit(client, [create({ ...requestData, scheduledAt: now })]));
  denied(await commit(client, [create({ ...requestData, location: { type: 'external', address: '', latitude: 300, longitude: 0 } })]));
  ok(await commit(client, [create(requestData)]));
  denied(await commit(client, [create(requestData)]));
  ok(await request('/serviceRequests/request-1', colleague));
  denied(await request('/serviceRequests/request-1', other));
  const query = {
    structuredQuery: {
      from: [{ collectionId: 'serviceRequests' }],
      where: { fieldFilter: { field: { fieldPath: 'businessId' }, op: 'EQUAL', value: value('request-business-a') } },
    },
  };
  const list = await request(':runQuery', client, query);
  ok(list);
  assert.match(list.text, /request-1/);
  denied(await request(':runQuery', other, query));
  denied(await request(':runQuery', client, { structuredQuery: { from: [{ collectionId: 'serviceRequests' }] } }));
  const saved = await request('/serviceRequests/request-1', admin);
  ok(saved);
  const existing = JSON.parse(saved.text).fields;
  const quote = {
    update: { name: `${root}/serviceRequests/request-1`, fields: {
      ...existing,
      status: value('quoted'),
      quoteAmount: value(250000),
      adminNote: value('Propuesta'),
      lastAuditId: value('request-response'),
    } },
    updateTransforms: [{ fieldPath: 'updatedAt', setToServerValue: 'REQUEST_TIME' }],
  };
  denied(await commit(client, [quote]));
  denied(await commit(admin, [quote]));
  const audit = {
    actorUid: 'request-admin',
    action: 'respond_service_request',
    entityType: 'serviceRequest',
    entityId: 'request-1',
    details: {
      previousStatus: 'pending',
      status: 'quoted',
      quoteAmount: 250000,
      adminNote: 'Propuesta',
    },
  };
  denied(await commit(admin, [writeWithTime('auditLogs/request-response', audit, ['createdAt'])]));
  denied(await commit(admin, [
    quote,
    writeWithTime('auditLogs/request-response', {
      ...audit,
      details: { ...audit.details, previousStatus: 'approved' },
    }, ['createdAt']),
  ]));
  ok(await commit('owner', [write('settings/calendar', { enabled: true })]));
  denied(await commit(admin, [
    quote,
    writeWithTime('auditLogs/request-response', audit, ['createdAt']),
  ]));
  denied(await commit(admin, [write('settings/calendar', { enabled: false })]));
  ok(await commit('owner', [write('settings/calendar', { enabled: false })]));
  ok(await commit(admin, [
    quote,
    writeWithTime('auditLogs/request-response', audit, ['createdAt']),
  ]));
  denied(await commit(admin, [
    quote,
    writeWithTime('auditLogs/request-response', audit, ['createdAt']),
  ]));
  const quoted = await request('/serviceRequests/request-1', client);
  ok(quoted);
  assert.equal(JSON.parse(quoted.text).fields.quoteAmount.integerValue, '250000');
});
