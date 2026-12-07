const crypto = require('node:crypto');
const express = require('express');
const { cert, initializeApp, getApps } = require('firebase-admin/app');
const { getMessaging } = require('firebase-admin/messaging');

const serviceAccountJson = process.env.FIREBASE_SERVICE_ACCOUNT_JSON;
const apiKey = process.env.ADMIN_API_KEY;

if (!serviceAccountJson) {
  throw new Error('FIREBASE_SERVICE_ACCOUNT_JSON is required');
}
if (!apiKey) {
  throw new Error('ADMIN_API_KEY is required');
}

let serviceAccount;
try {
  serviceAccount = JSON.parse(serviceAccountJson);
} catch {
  throw new Error('FIREBASE_SERVICE_ACCOUNT_JSON must contain valid JSON');
}

if (!serviceAccount.project_id || !serviceAccount.client_email || !serviceAccount.private_key) {
  throw new Error('Firebase service-account JSON is missing required fields');
}

if (getApps().length === 0) {
  initializeApp({ credential: cert(serviceAccount) });
}

const app = express();
app.disable('x-powered-by');
app.use(express.json({ limit: '16kb' }));

app.get('/health', (_request, response) => {
  response.json({ status: 'ok' });
});

app.post('/send', async (request, response) => {
  const providedKey = request.get('x-api-key') || '';
  const providedKeyBuffer = Buffer.from(providedKey);
  const expectedKeyBuffer = Buffer.from(apiKey);

  if (
    providedKeyBuffer.length !== expectedKeyBuffer.length ||
    !crypto.timingSafeEqual(providedKeyBuffer, expectedKeyBuffer)
  ) {
    return response.status(401).json({ error: 'Unauthorized' });
  }

  const { token, title, body } = request.body || {};
  if (
    typeof token !== 'string' ||
    token.trim().length === 0 ||
    typeof title !== 'string' ||
    title.trim().length === 0 ||
    typeof body !== 'string' ||
    body.trim().length === 0
  ) {
    return response.status(400).json({
      error: 'token, title, and body must be non-empty strings',
    });
  }

  try {
    const messageId = await getMessaging().send({
      token: token.trim(),
      notification: {
        title: title.trim(),
        body: body.trim(),
      },
    });
    return response.json({ messageId });
  } catch (error) {
    const code = error.code || 'unknown';
    console.error('FCM send failed:', code);
    return response.status(502).json({ error: 'FCM send failed', code });
  }
});

app.use((error, _request, response, _next) => {
  if (error.type === 'entity.parse.failed') {
    return response.status(400).json({ error: 'Request body must be valid JSON' });
  }
  if (error.type === 'entity.too.large') {
    return response.status(413).json({ error: 'Request body is too large' });
  }
  console.error('Request failed:', error.message);
  return response.status(500).json({ error: 'Internal server error' });
});

const port = Number(process.env.PORT) || 10000;
app.listen(port, '0.0.0.0', () => {
  console.log(`FCM API listening on port ${port}`);
});
