const { randomUUID } = require('node:crypto');

const ACTION_TARGETS = new Set(['home', 'inbox', 'details', 'mark_read']);
const MAX_DATA_BYTES = 3500;

class ValidationError extends Error {}

function requireText(value, field, maxLength) {
  if (
    typeof value !== 'string' ||
    value.trim().length === 0 ||
    value.trim().length > maxLength
  ) {
    throw new ValidationError(`${field} must be a non-empty string of at most ${maxLength} characters`);
  }
  return value.trim();
}

function validateImageUrl(value) {
  if (typeof value !== 'string' || value.length > 2048) {
    throw new ValidationError('imageUrl must be a valid HTTPS URL');
  }

  let url;
  try {
    url = new URL(value);
  } catch {
    throw new ValidationError('imageUrl must be a valid HTTPS URL');
  }
  if (url.protocol !== 'https:' || url.username || url.password) {
    throw new ValidationError('imageUrl must be a valid HTTPS URL');
  }
  return url.toString();
}

function validateActions(value) {
  if (value === undefined) return [];
  if (!Array.isArray(value) || value.length > 3) {
    throw new ValidationError('actions must be a list of at most 3 buttons');
  }

  const ids = new Set();
  return value.map((action) => {
    if (!action || typeof action !== 'object' || Array.isArray(action)) {
      throw new ValidationError('Each action must contain id, label, and target');
    }
    const id = requireText(action.id, 'action id', 40);
    if (!/^[A-Za-z0-9_-]+$/.test(id) || ids.has(id)) {
      throw new ValidationError('Action ids must be unique letters, numbers, "_" or "-"');
    }
    ids.add(id);

    const label = requireText(action.label, 'action label', 32);
    if (typeof action.target !== 'string' || !ACTION_TARGETS.has(action.target)) {
      throw new ValidationError('Action target must be home, inbox, details, or mark_read');
    }
    return { id, label, target: action.target };
  });
}

function buildMessage(input) {
  const fid = requireText(input?.fid, 'fid', 4096);
  const title = requireText(input?.title, 'title', 120);
  const body = requireText(input?.body, 'body', 1000);
  const type = input?.type === undefined ? 'text' : input.type;
  if (type !== 'text' && type !== 'image') {
    throw new ValidationError('type must be "text" or "image"');
  }

  const imageUrl = input?.imageUrl === undefined
    ? undefined
    : validateImageUrl(input.imageUrl);
  if (type === 'image' && !imageUrl) {
    throw new ValidationError('imageUrl is required when type is "image"');
  }
  if (type === 'text' && imageUrl) {
    throw new ValidationError('type must be "image" when imageUrl is provided');
  }

  const actions = validateActions(input?.actions);
  const data = {
    id: randomUUID(),
    type,
    title,
    body,
    sentAt: new Date().toISOString(),
    ...(imageUrl ? { imageUrl } : {}),
    ...(actions.length > 0 ? { actions: JSON.stringify(actions) } : {}),
  };
  if (Buffer.byteLength(JSON.stringify(data), 'utf8') > MAX_DATA_BYTES) {
    throw new ValidationError('Notification payload is too large');
  }

  return {
    fid,
    data,
    android: { priority: 'high' },
  };
}

module.exports = { buildMessage, ValidationError };
