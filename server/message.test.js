const test = require('node:test');
const assert = require('node:assert/strict');
const { buildMessage, ValidationError } = require('./message');

test('builds a high-priority text data message', () => {
  const message = buildMessage({
    fid: 'demo-fid',
    title: 'Hello',
    body: 'Text only',
  });

  assert.equal(message.fid, 'demo-fid');
  assert.deepEqual(message.android, { priority: 'high' });
  assert.equal(message.notification, undefined);
  assert.equal(message.data.type, 'text');
  assert.equal(message.data.title, 'Hello');
  assert.equal(message.data.body, 'Text only');
  assert.ok(message.data.id);
  assert.ok(message.data.sentAt);
});

test('includes HTTPS image and allowlisted actions as FCM data strings', () => {
  const message = buildMessage({
    fid: 'demo-fid',
    title: 'Image',
    body: 'A picture with actions',
    type: 'image',
    imageUrl: 'https://example.com/demo.jpg',
    actions: [
      { id: 'open_inbox', label: 'Inbox', target: 'inbox' },
      { id: 'mark_read', label: 'Mark read', target: 'mark_read' },
    ],
  });

  assert.equal(message.data.imageUrl, 'https://example.com/demo.jpg');
  assert.deepEqual(JSON.parse(message.data.actions), [
    { id: 'open_inbox', label: 'Inbox', target: 'inbox' },
    { id: 'mark_read', label: 'Mark read', target: 'mark_read' },
  ]);
  assert.ok(Object.values(message.data).every((value) => typeof value === 'string'));
});

test('rejects invalid image URLs and mismatched image types', () => {
  const base = { fid: 'demo-fid', title: 'Hello', body: 'Body' };
  assert.throws(
    () => buildMessage({ ...base, type: 'image', imageUrl: 'http://example.com/a.jpg' }),
    ValidationError,
  );
  assert.throws(
    () => buildMessage({ ...base, type: 'image' }),
    /imageUrl is required/,
  );
  assert.throws(
    () => buildMessage({ ...base, imageUrl: 'https://example.com/a.jpg' }),
    /type must be "image"/,
  );
});

test('rejects unsupported, duplicate, or excessive actions', () => {
  const base = { fid: 'demo-fid', title: 'Hello', body: 'Body' };
  assert.throws(
    () => buildMessage({
      ...base,
      actions: [{ id: 'bad', label: 'Run', target: 'arbitrary_code' }],
    }),
    /Action target/,
  );
  assert.throws(
    () => buildMessage({
      ...base,
      actions: [
        { id: 'same', label: 'One', target: 'home' },
        { id: 'same', label: 'Two', target: 'inbox' },
      ],
    }),
    /unique/,
  );
  assert.throws(
    () => buildMessage({
      ...base,
      actions: [
        { id: 'a', label: 'A', target: 'home' },
        { id: 'b', label: 'B', target: 'inbox' },
        { id: 'c', label: 'C', target: 'details' },
        { id: 'd', label: 'D', target: 'mark_read' },
      ],
    }),
    /at most 3/,
  );
});

test('rejects malformed or oversized fields', () => {
  assert.throws(
    () => buildMessage({ fid: '', title: 'Hello', body: 'Body' }),
    /fid must/,
  );
  assert.throws(
    () => buildMessage({
      fid: 'demo-fid',
      title: 'Hello',
      body: 'x'.repeat(1001),
    }),
    /body must/,
  );
});
