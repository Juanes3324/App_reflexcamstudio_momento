import test from 'node:test';
import assert from 'node:assert/strict';
import worker from '../src/worker.mjs';

const env = {
  FIREBASE_PROJECT_ID: 'test-project',
  GOOGLE_CLIENT_ID: 'test',
  GOOGLE_CLIENT_SECRET: 'test',
  GOOGLE_REFRESH_TOKEN: 'test',
  UPLOAD_KEY: btoa('a'.repeat(32)),
};

function token(uid) {
  return `Bearer x.${btoa(JSON.stringify({ sub: uid }))}.x`;
}

function request(path, options = {}) {
  return new Request(`https://video.example${path}`, options);
}

test('rejects unauthorized users before contacting Drive', async () => {
  const originalFetch = globalThis.fetch;
  const calls = [];
  globalThis.fetch = async (url) => {
    calls.push(String(url));
    return Response.json({ fields: {
      role: { stringValue: 'customer' }, active: { booleanValue: true },
    } });
  };
  try {
    const response = await worker.fetch(request('/uploads', {
      method: 'POST',
      headers: { Authorization: token('customer') },
      body: JSON.stringify({ projectId: 'p', name: 'video.mp4', size: 2, mimeType: 'video/mp4' }),
    }), env);
    assert.equal(response.status, 403);
    assert.equal(calls.length, 1);
    assert.match(calls[0], /userProfiles/);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('rejects oversized videos before contacting Drive', async () => {
  const originalFetch = globalThis.fetch;
  const calls = [];
  globalThis.fetch = async (url) => {
    calls.push(String(url));
    return Response.json({ fields: {
      role: { stringValue: 'admin' }, active: { booleanValue: true },
    } });
  };
  try {
    const response = await worker.fetch(request('/uploads', {
      method: 'POST',
      headers: { Authorization: token('admin') },
      body: JSON.stringify({
        projectId: 'p', name: 'large.mp4', size: 524288001, mimeType: 'video/mp4',
      }),
    }), env);
    assert.equal(response.status, 400);
    assert.equal(calls.length, 1);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('denied gallery access never contacts Drive', async () => {
  const originalFetch = globalThis.fetch;
  const calls = [];
  globalThis.fetch = async (url) => {
    calls.push(String(url));
    return new Response('', { status: 403 });
  };
  try {
    const response = await worker.fetch(request('/videos/other-video', {
      headers: { Authorization: token('customer') },
    }), env);
    assert.equal(response.status, 403);
    assert.equal(calls.length, 1);
    assert.match(calls[0], /galleryVideos/);
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('uploads through a sealed session and verifies ownership', async () => {
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async (url) => {
    const address = String(url);
    if (address.includes('/userProfiles/')) {
      return Response.json({ fields: {
        role: { stringValue: 'admin' }, active: { booleanValue: true },
      } });
    }
    if (address.includes('/projects/p')) {
      return Response.json({ fields: { businessId: { stringValue: 'business' } } });
    }
    if (address.includes('oauth2.googleapis.com')) {
      return Response.json({ access_token: 'private-google-token' });
    }
    if (address.includes('uploadType=resumable')) {
      return new Response('', {
        status: 200,
        headers: { Location: 'https://www.googleapis.com/upload/drive/v3/files?upload_id=private' },
      });
    }
    if (address.includes('upload_id=private')) return Response.json({ id: 'drive-file' });
    throw new Error(`Unexpected request: ${address}`);
  };
  try {
    const start = await worker.fetch(request('/uploads', {
      method: 'POST',
      headers: { Authorization: token('admin') },
      body: JSON.stringify({ projectId: 'p', name: 'video.mp4', size: 2, mimeType: 'video/mp4' }),
    }), env);
    assert.equal(start.status, 200);
    const { session } = await start.json();
    assert.doesNotMatch(session, /private/);
    const chunk = (uid, uploadSession) => request('/uploads', {
      method: 'PUT',
      headers: {
        Authorization: token(uid),
        'X-Upload-Session': uploadSession,
        'Content-Range': 'bytes 0-1/2',
        'Content-Length': '2',
      },
      body: new Uint8Array([1, 2]),
    });
    assert.equal((await worker.fetch(chunk('other', session), env)).status, 403);
    assert.equal((await worker.fetch(chunk('admin', 'broken'), env)).status, 400);
    const invalidRange = request('/uploads', {
      method: 'PUT',
      headers: {
        Authorization: token('admin'),
        'X-Upload-Session': session,
        'Content-Range': 'bytes 0-2/3',
        'Content-Length': '3',
      },
      body: new Uint8Array([1, 2, 3]),
    });
    assert.equal((await worker.fetch(invalidRange, env)).status, 400);
    const complete = await worker.fetch(chunk('admin', session), env);
    assert.equal(complete.status, 200);
    assert.deepEqual(await complete.json(), { fileId: 'drive-file', projectId: 'p' });
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('confirms intermediate chunks before the final upload', async () => {
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async (url, options) => {
    const address = String(url);
    if (address.includes('/userProfiles/')) {
      return Response.json({ fields: { role: { stringValue: 'admin' } } });
    }
    if (address.includes('/projects/p')) {
      return Response.json({ fields: { businessId: { stringValue: 'business' } } });
    }
    if (address.includes('oauth2.googleapis.com')) {
      return Response.json({ access_token: 'fake-token' });
    }
    if (address.includes('uploadType=resumable')) {
      return new Response('', {
        headers: { Location: 'https://www.googleapis.com/upload/drive/v3/files?upload_id=test' },
      });
    }
    if (address.includes('upload_id=test')) {
      if (options.headers['Content-Range'] === 'bytes 0-262143/262145') {
        return new Response(null, { status: 308, headers: { Range: 'bytes=0-262143' } });
      }
      assert.equal(options.headers['Content-Range'], 'bytes 262144-262144/262145');
      return Response.json({ id: 'drive-file' });
    }
    throw new Error('Unexpected mocked upstream');
  };
  try {
    const start = await worker.fetch(request('/uploads', {
      method: 'POST',
      headers: { Authorization: token('admin') },
      body: JSON.stringify({ projectId: 'p', name: 'video.mp4', size: 262145, mimeType: 'video/mp4' }),
    }), env);
    const { session } = await start.json();
    const send = (startByte, endByte) => worker.fetch(request('/uploads', {
      method: 'PUT',
      headers: {
        Authorization: token('admin'),
        'X-Upload-Session': session,
        'Content-Range': `bytes ${startByte}-${endByte}/262145`,
        'Content-Length': String(endByte - startByte + 1),
      },
      body: new Uint8Array(endByte - startByte + 1),
    }), env);
    assert.deepEqual(await (await send(0, 262143)).json(), { nextOffset: 262144 });
    assert.deepEqual(await (await send(262144, 262144)).json(), {
      fileId: 'drive-file', projectId: 'p',
    });
  } finally {
    globalThis.fetch = originalFetch;
  }
});

test('streams authorized range requests without exposing the Drive token', async () => {
  const originalFetch = globalThis.fetch;
  globalThis.fetch = async (url, options) => {
    const address = String(url);
    if (address.includes('/galleryVideos/')) {
      return Response.json({ fields: { driveFileId: { stringValue: 'drive-file' } } });
    }
    if (address.includes('oauth2.googleapis.com')) {
      return Response.json({ access_token: 'private-google-token' });
    }
    assert.equal(options.headers.Range, 'bytes=1-2');
    return new Response(new Uint8Array([2, 3]), {
      status: 206,
      headers: { 'Content-Range': 'bytes 1-2/3', 'Content-Length': '2' },
    });
  };
  try {
    const response = await worker.fetch(request('/videos/video', {
      headers: { Authorization: token('customer'), Range: 'bytes=1-2' },
    }), env);
    assert.equal(response.status, 206);
    assert.equal(response.headers.get('Content-Range'), 'bytes 1-2/3');
    assert.equal(response.headers.get('Authorization'), null);
    assert.deepEqual(Array.from(new Uint8Array(await response.arrayBuffer())), [2, 3]);
  } finally {
    globalThis.fetch = originalFetch;
  }
});
