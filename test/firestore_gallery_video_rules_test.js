const test = require('node:test');
const assert = require('node:assert/strict');

const host = process.env.FIRESTORE_EMULATOR_HOST;
const project = process.env.GCLOUD_PROJECT || 'demo-reflexcam';
if (!host || !/^(localhost|127\.0\.0\.1):\d+$/.test(host) ||
    project !== 'demo-reflexcam') {
  throw new Error('Esta prueba requiere el emulador local demo-reflexcam.');
}
const root = `projects/${project}/databases/(default)/documents`;
const base = `http://${host}/v1/${root}`;
function value(input) {
  if (typeof input === 'string') return { stringValue: input };
  if (typeof input === 'boolean') return { booleanValue: input };
  if (typeof input === 'number') return { integerValue: String(input) };
  throw new TypeError('Dato ficticio no admitido.');
}
function write(path, data, timestamp = false) {
  return {
    update: {
      name: `${root}/${path}`,
      fields: Object.fromEntries(Object.entries(data).map(([k, v]) => [k, value(v)])),
    },
    ...(timestamp ? {
      updateTransforms: [{ fieldPath: 'createdAt', setToServerValue: 'REQUEST_TIME' }],
    } : {}),
  };
}
function token(uid) {
  const enc = (v) => Buffer.from(JSON.stringify(v)).toString('base64url');
  return `${enc({ alg: 'none', typ: 'JWT' })}.${enc({
    iss: `https://securetoken.google.com/${project}`,
    aud: project,
    sub: uid,
    user_id: uid,
    iat: 1700000000,
    exp: 4102444800,
    firebase: { sign_in_provider: 'password' },
  })}.`;
}
async function request(path, auth, body) {
  const response = await fetch(`${base}${path}`, {
    method: body === undefined ? 'GET' : 'POST',
    headers: {
      ...(auth ? { Authorization: `Bearer ${auth}` } : {}),
      ...(body === undefined ? {} : { 'Content-Type': 'application/json' }),
    },
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
  return response.status;
}
const commit = (auth, writes) => request(':commit', auth, { writes });

test('videos follow project business access and reject unauthorized writes', async () => {
  const admin = token('video-admin');
  const a = token('video-client-a');
  const colleague = token('video-colleague');
  const b = token('video-client-b');
  const inactive = token('video-inactive');
  assert.equal(await commit('owner', [
    write('userProfiles/video-admin', { role: 'admin', active: true }),
    write('userProfiles/video-client-a', { role: 'customer', active: true, businessId: 'business-a' }),
    write('userProfiles/video-colleague', { role: 'customer', active: true, businessId: 'business-a' }),
    write('userProfiles/video-client-b', { role: 'customer', active: true, businessId: 'business-b' }),
    write('userProfiles/video-inactive', { role: 'customer', active: false, businessId: 'business-a' }),
    write('projects/video-project', { businessId: 'business-a' }),
    write('projects/unassigned-project', { businessId: '' }),
  ]), 200);
  const metadata = {
    projectId: 'video-project', projectTitle: 'Proyecto', driveFileId: 'file-id',
    name: 'video.mp4', size: 524288000, authorUid: 'video-admin',
  };
  assert.equal(await commit(a, [write('galleryVideos/client-write', metadata, true)]), 403);
  assert.equal(await commit(admin, [write('galleryVideos/no-business', {
    ...metadata, projectId: 'unassigned-project',
  }, true)]), 403);
  assert.equal(await commit(admin, [write('galleryVideos/too-large', {
    ...metadata, size: 524288001,
  }, true)]), 403);
  assert.equal(await commit(admin, [write('galleryVideos/video-one', metadata, true)]), 200);
  assert.equal(await request('/galleryVideos/video-one', a), 200);
  assert.equal(await request('/galleryVideos/video-one', colleague), 200);
  assert.equal(await request('/galleryVideos/video-one', admin), 200);
  assert.equal(await request('/galleryVideos/video-one', b), 403);
  assert.equal(await request('/galleryVideos/video-one', inactive), 403);
  assert.equal(await request('/galleryVideos/video-one', null), 403);
  const query = {
    structuredQuery: {
      from: [{ collectionId: 'galleryVideos' }],
      where: { fieldFilter: {
        field: { fieldPath: 'projectId' },
        op: 'EQUAL',
        value: { stringValue: 'video-project' },
      } },
      limit: 120,
    },
  };
  assert.equal(await request(':runQuery', a, query), 200);
  assert.equal(await request(':runQuery', b, query), 403);
  assert.equal(await commit(admin, [write('galleryVideos/video-one', {
    ...metadata, name: 'changed.mp4',
  }, true)]), 403);
  assert.equal(await commit('owner', [
    write('userProfiles/video-client-a', { role: 'customer', active: true, businessId: 'business-b' }),
  ]), 200);
  assert.equal(await request('/galleryVideos/video-one', a), 403);
});
