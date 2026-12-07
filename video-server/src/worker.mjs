const maxVideoBytes = 500 * 1024 * 1024;
const maxChunkBytes = 8 * 1024 * 1024;
const uploadLifetimeMs = 24 * 60 * 60 * 1000;

class RequestError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

function json(data, status = 200) {
  return Response.json(data, {
    status,
    headers: { 'Cache-Control': 'no-store' },
  });
}

function safeId(value) {
  return typeof value === 'string' && /^[A-Za-z0-9_-]{1,128}$/.test(value);
}

function toBase64(bytes) {
  let binary = '';
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
}

function fromBase64(value) {
  const binary = atob(value.replaceAll('-', '+').replaceAll('_', '/'));
  return Uint8Array.from(binary, (char) => char.charCodeAt(0));
}

async function encryptionKey(env) {
  const bytes = fromBase64(env.UPLOAD_KEY);
  if (bytes.length !== 32) throw new Error('Invalid upload encryption key');
  return crypto.subtle.importKey('raw', bytes, 'AES-GCM', false, ['encrypt', 'decrypt']);
}

async function sealUpload(env, payload) {
  const iv = crypto.getRandomValues(new Uint8Array(12));
  const encrypted = new Uint8Array(await crypto.subtle.encrypt(
    { name: 'AES-GCM', iv },
    await encryptionKey(env),
    new TextEncoder().encode(JSON.stringify(payload)),
  ));
  const result = new Uint8Array(iv.length + encrypted.length);
  result.set(iv);
  result.set(encrypted, iv.length);
  return toBase64(result);
}

async function openUpload(env, token) {
  const key = await encryptionKey(env);
  try {
    if (typeof token !== 'string' || token.length > 4096) throw new Error('Invalid token');
    const bytes = fromBase64(token);
    const decrypted = await crypto.subtle.decrypt(
      { name: 'AES-GCM', iv: bytes.slice(0, 12) },
      key,
      bytes.slice(12),
    );
    return JSON.parse(new TextDecoder().decode(decrypted));
  } catch {
    throw new RequestError(400, 'La sesión de subida no es válida.');
  }
}

function bearer(request) {
  const value = request.headers.get('Authorization') ?? '';
  if (!/^Bearer [A-Za-z0-9._-]+$/.test(value)) {
    throw new RequestError(401, 'Inicia sesión para continuar.');
  }
  return value;
}

function subject(authorization) {
  try {
    const parts = authorization.slice(7).split('.');
    if (parts.length !== 3) throw new Error('Invalid token');
    const claims = JSON.parse(new TextDecoder().decode(fromBase64(parts[1])));
    if (!safeId(claims.sub)) throw new Error('Invalid subject');
    return claims.sub;
  } catch {
    throw new RequestError(401, 'La sesión no es válida.');
  }
}

async function firestoreDocument(env, authorization, collection, id) {
  const url = `https://firestore.googleapis.com/v1/projects/${encodeURIComponent(env.FIREBASE_PROJECT_ID)}/databases/(default)/documents/${collection}/${encodeURIComponent(id)}`;
  const response = await fetch(url, {
    headers: { Authorization: authorization },
    redirect: 'manual',
  });
  if (response.status === 401 || response.status === 403 || response.status === 404) {
    throw new RequestError(403, 'No tienes acceso a este recurso.');
  }
  if (!response.ok) throw new Error(`Firestore returned ${response.status}`);
  return (await response.json()).fields ?? {};
}

async function requireAdministrator(env, authorization) {
  const uid = subject(authorization);
  const profile = await firestoreDocument(env, authorization, 'userProfiles', uid);
  const role = profile.role?.stringValue;
  if (profile.active?.booleanValue === false ||
      !['super_admin', 'admin', 'project_manager'].includes(role)) {
    throw new RequestError(403, 'No tienes permiso para subir videos.');
  }
  return uid;
}

async function driveToken(env) {
  const body = new URLSearchParams({
    client_id: env.GOOGLE_CLIENT_ID,
    client_secret: env.GOOGLE_CLIENT_SECRET,
    refresh_token: env.GOOGLE_REFRESH_TOKEN,
    grant_type: 'refresh_token',
  });
  const response = await fetch('https://oauth2.googleapis.com/token', {
    method: 'POST',
    headers: { 'Content-Type': 'application/x-www-form-urlencoded' },
    body,
    redirect: 'manual',
  });
  if (!response.ok) throw new Error(`Google token refresh returned ${response.status}`);
  const data = await response.json();
  if (typeof data.access_token !== 'string' || !data.access_token) {
    throw new Error('Google did not return an access token');
  }
  return data.access_token;
}

async function startUpload(request, env, authorization) {
  const uid = await requireAdministrator(env, authorization);
  const input = await request.json();
  if (!safeId(input.projectId) || typeof input.name !== 'string' ||
      input.name.trim().length === 0 || input.name.length > 180 ||
      !Number.isSafeInteger(input.size) || input.size < 1 || input.size > maxVideoBytes ||
      input.mimeType !== 'video/mp4') {
    throw new RequestError(400, 'Selecciona un video MP4 de hasta 500 MiB.');
  }
  const project = await firestoreDocument(env, authorization, 'projects', input.projectId);
  if (!project.businessId?.stringValue) {
    throw new RequestError(400, 'Asigna un negocio al proyecto antes de publicar videos.');
  }
  const accessToken = await driveToken(env);
  const response = await fetch(
    'https://www.googleapis.com/upload/drive/v3/files?uploadType=resumable&fields=id',
    {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${accessToken}`,
        'Content-Type': 'application/json; charset=UTF-8',
        'X-Upload-Content-Type': 'video/mp4',
        'X-Upload-Content-Length': String(input.size),
      },
      body: JSON.stringify({ name: input.name.trim(), mimeType: 'video/mp4' }),
      redirect: 'manual',
    },
  );
  if (!response.ok) throw new Error(`Google upload initiation returned ${response.status}`);
  const location = response.headers.get('Location');
  const url = location && new URL(location);
  if (!url || url.protocol !== 'https:' || url.hostname !== 'www.googleapis.com') {
    throw new Error('Google returned an invalid upload location');
  }
  return json({
    session: await sealUpload(env, {
      uid,
      projectId: input.projectId,
      size: input.size,
      location,
      expires: Date.now() + uploadLifetimeMs,
    }),
  });
}

async function uploadChunk(request, env, authorization) {
  const uid = await requireAdministrator(env, authorization);
  const upload = await openUpload(env, request.headers.get('X-Upload-Session'));
  if (upload.uid !== uid || upload.expires < Date.now() || !safeId(upload.projectId)) {
    throw new RequestError(403, 'La sesión de subida ha expirado o no te pertenece.');
  }
  const project = await firestoreDocument(env, authorization, 'projects', upload.projectId);
  if (!project.businessId?.stringValue) {
    throw new RequestError(403, 'El proyecto no tiene un negocio asignado.');
  }
  const match = /^bytes (\d+)-(\d+)\/(\d+)$/.exec(request.headers.get('Content-Range') ?? '');
  const contentLength = Number(request.headers.get('Content-Length'));
  if (!match) throw new RequestError(400, 'Rango de subida inválido.');
  const start = Number(match[1]);
  const end = Number(match[2]);
  const total = Number(match[3]);
  if (![start, end, total, contentLength].every(Number.isSafeInteger) ||
      total !== upload.size || end < start || end >= total ||
      contentLength !== end - start + 1 || contentLength > maxChunkBytes ||
      (end + 1 !== total && contentLength % (256 * 1024) !== 0)) {
    throw new RequestError(400, 'Tamaño o rango de subida inválido.');
  }
  const bytes = await request.arrayBuffer();
  if (bytes.byteLength !== contentLength) {
    throw new RequestError(400, 'El tamaño del fragmento no coincide.');
  }
  const accessToken = await driveToken(env);
  const response = await fetch(upload.location, {
    method: 'PUT',
    headers: {
      Authorization: `Bearer ${accessToken}`,
      'Content-Length': String(contentLength),
      'Content-Range': `bytes ${start}-${end}/${total}`,
      'Content-Type': 'video/mp4',
    },
    body: bytes,
    redirect: 'manual',
  });
  if (response.status === 308) {
    const range = response.headers.get('Range');
    const acknowledged = /^bytes=0-(\d+)$/.exec(range ?? '');
    if (!acknowledged) throw new Error('Google did not confirm the uploaded range');
    return json({ nextOffset: Number(acknowledged[1]) + 1 });
  }
  if (!response.ok) throw new Error(`Google upload returned ${response.status}`);
  const result = await response.json();
  if (!safeId(result.id)) throw new Error('Google did not return the file ID');
  return json({ fileId: result.id, projectId: upload.projectId });
}

async function streamVideo(request, env, authorization, videoId) {
  if (!safeId(videoId)) throw new RequestError(400, 'Video inválido.');
  const video = await firestoreDocument(env, authorization, 'galleryVideos', videoId);
  const fileId = video.driveFileId?.stringValue;
  if (!safeId(fileId)) throw new Error('Invalid video metadata');
  const range = request.headers.get('Range');
  if (range && !/^bytes=\d+-\d*$/.test(range)) {
    throw new RequestError(416, 'Rango de reproducción inválido.');
  }
  const accessToken = await driveToken(env);
  const headers = { Authorization: `Bearer ${accessToken}` };
  if (range) headers.Range = range;
  const response = await fetch(
    `https://www.googleapis.com/drive/v3/files/${encodeURIComponent(fileId)}?alt=media`,
    { headers, redirect: 'manual' },
  );
  if (response.status !== 200 && response.status !== 206) {
    throw new Error(`Google video download returned ${response.status}`);
  }
  if (range && (response.status !== 206 ||
      !/^bytes \d+-\d+\/\d+$/.test(response.headers.get('Content-Range') ?? ''))) {
    throw new Error('Google did not confirm the requested video range');
  }
  const resultHeaders = new Headers({
    'Content-Type': 'video/mp4',
    'Cache-Control': 'private, no-store',
    'Accept-Ranges': 'bytes',
    'X-Content-Type-Options': 'nosniff',
  });
  for (const header of ['Content-Length', 'Content-Range']) {
    if (response.headers.has(header)) resultHeaders.set(header, response.headers.get(header));
  }
  return new Response(response.body, { status: response.status, headers: resultHeaders });
}

export default {
  async fetch(request, env) {
    try {
      const url = new URL(request.url);
      const authorization = bearer(request);
      if (request.method === 'POST' && url.pathname === '/uploads') {
        return await startUpload(request, env, authorization);
      }
      if (request.method === 'PUT' && url.pathname === '/uploads') {
        return await uploadChunk(request, env, authorization);
      }
      const video = /^\/videos\/([A-Za-z0-9_-]{1,128})$/.exec(url.pathname);
      if (request.method === 'GET' && video) {
        return await streamVideo(request, env, authorization, video[1]);
      }
      return json({ error: 'Ruta no encontrada.' }, 404);
    } catch (error) {
      if (error instanceof RequestError) return json({ error: error.message }, error.status);
      console.error('Video service error:', error.name);
      return json({ error: 'No se pudo completar la operación de video.' }, 500);
    }
  },
};
