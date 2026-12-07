import test from 'node:test';
import assert from 'node:assert/strict';
import worker from '../src/worker.mjs';

const host = process.env.FIRESTORE_EMULATOR_HOST;
const project = process.env.GCLOUD_PROJECT || 'demo-reflexcam';
if (!host || !/^(localhost|127\.0\.0\.1):\d+$/.test(host) ||
    project !== 'demo-reflexcam') {
  throw new Error('Esta prueba requiere el emulador local demo-reflexcam.');
}
const root = `projects/${project}/databases/(default)/documents`;
const local = `http://${host}/v1/${root}`;
const environment = {
  FIREBASE_PROJECT_ID: project,
  GOOGLE_CLIENT_ID: 'test',
  GOOGLE_CLIENT_SECRET: 'test',
  GOOGLE_REFRESH_TOKEN: 'test',
  UPLOAD_KEY: btoa('a'.repeat(32)),
};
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
function write(path, fields) {
  return {
    update: {
      name: `${root}/${path}`,
      fields: Object.fromEntries(Object.entries(fields).map(([key, value]) => [
        key,
        typeof value === 'boolean' ? { booleanValue: value } : { stringValue: value },
      ])),
    },
  };
}
test('worker checks actual local rules before serving each video request', async () => {
  const originalFetch = globalThis.fetch;
  const seed = await originalFetch(`${local}:commit`, {
    method: 'POST',
    headers: { Authorization: 'Bearer owner', 'Content-Type': 'application/json' },
    body: JSON.stringify({ writes: [
      write('userProfiles/worker-client-a', { role: 'customer', active: true, businessId: 'worker-a' }),
      write('userProfiles/worker-client-b', { role: 'customer', active: true, businessId: 'worker-b' }),
      write('userProfiles/worker-inactive', { role: 'customer', active: false, businessId: 'worker-a' }),
      write('projects/worker-project', { businessId: 'worker-a' }),
      write('galleryVideos/worker-video', { projectId: 'worker-project', driveFileId: 'fake-file' }),
    ] }),
  });
  assert.equal(seed.status, 200);
  let driveRequests = 0;
  globalThis.fetch = async (url, options) => {
    const address = String(url);
    if (address.startsWith('https://firestore.googleapis.com/v1/')) {
      return originalFetch(address.replace(
        'https://firestore.googleapis.com/v1/',
        `http://${host}/v1/`,
      ), options);
    }
    if (address === 'https://oauth2.googleapis.com/token') {
      return Response.json({ access_token: 'fake-drive-token' });
    }
    if (address.startsWith('https://www.googleapis.com/drive/v3/files/')) {
      driveRequests++;
      return new Response(new Uint8Array([1, 2, 3]));
    }
    throw new Error('Unexpected mocked upstream');
  };
  try {
    const play = (uid) => worker.fetch(new Request('https://video.example/videos/worker-video', {
      headers: uid ? { Authorization: `Bearer ${token(uid)}` } : {},
    }), environment);
    assert.equal((await play(null)).status, 401);
    assert.equal((await play('worker-client-b')).status, 403);
    assert.equal((await play('worker-inactive')).status, 403);
    assert.equal(driveRequests, 0);
    assert.deepEqual(Array.from(new Uint8Array(await (await play('worker-client-a')).arrayBuffer())), [1, 2, 3]);
    assert.equal(driveRequests, 1);
    const update = await originalFetch(`${local}:commit`, {
      method: 'POST',
      headers: { Authorization: 'Bearer owner', 'Content-Type': 'application/json' },
      body: JSON.stringify({ writes: [
        write('userProfiles/worker-client-a', { role: 'customer', active: false, businessId: 'worker-a' }),
      ] }),
    });
    assert.equal(update.status, 200);
    assert.equal((await play('worker-client-a')).status, 403);
    assert.equal(driveRequests, 1);
  } finally {
    globalThis.fetch = originalFetch;
  }
});
