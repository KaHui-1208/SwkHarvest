const test = require('node:test');
const assert = require('node:assert');
const fs = require('fs');
const path = require('path');

const { decide, verifyFace, MATCH_MAX } = require('../src/utils/faceMatch');
const { combine } = require('../src/utils/faceJobs');

// A fake 128-number face descriptor; `shift` moves it by exactly that distance.
const vec = (shift = 0) => {
  const v = new Array(128).fill(0);
  v[0] = shift;
  return v;
};
const face = (yaw, shift = 0, width = 200) => ({ width, imageWidth: 640, yaw, descriptor: vec(shift) });
const live = (extra = {}) => ({
  selfieFaces: [face(0.02)],
  sideAFaces: [face(0.3, 0.2)],
  sideBFaces: [face(-0.3, 0.2)],
  icFaces: [face(0, 0.3)],
  ...extra,
});

test('a live person whose face matches the MyKAD photo is verified', () => {
  const r = decide(live());
  assert.strictEqual(r.status, 'verified');
  assert.strictEqual(r.liveness.passed, true);
  assert.ok(r.distance <= MATCH_MAX);
});

test('decided automatically with one cut-off: at it verified, just above it failed', () => {
  assert.strictEqual(decide(live({ icFaces: [face(0, MATCH_MAX)] })).status, 'verified');
  const r = decide(live({ icFaces: [face(0, MATCH_MAX + 0.01)] }));
  assert.strictEqual(r.status, 'failed');
  assert.match(r.note, /does not match/);
});

test('no result ever waits for an admin', () => {
  const cases = [live(), live({ icFaces: [] }), live({ icFaces: [face(0, 0.6)] }), live({ selfieFaces: [] }), live({ sideBFaces: [face(0.3, 0.2)] })];
  for (const c of cases) assert.ok(['verified', 'failed'].includes(decide(c).status));
});

test('the largest face on the MyKAD (the main portrait) is used, not the small ghost photo', () => {
  const r = decide(live({ icFaces: [face(0, 0.9, 40), face(0, 0.3, 160)] }));
  assert.strictEqual(r.status, 'verified');
});

test('no face found on the MyKAD fails and asks to rescan the front', () => {
  const r = decide(live({ icFaces: [] }));
  assert.strictEqual(r.status, 'failed');
  assert.match(r.note, /Rescan the FRONT/);
});

test('liveness: the head must turn to both sides', () => {
  // Same direction twice (or a photo tilted one way)
  assert.strictEqual(decide(live({ sideBFaces: [face(0.3, 0.2)] })).status, 'failed');
  // Barely turned
  assert.strictEqual(decide(live({ sideAFaces: [face(0.05, 0.2)], sideBFaces: [face(-0.05, 0.2)] })).status, 'failed');
  // Selfie not looking straight ahead
  assert.strictEqual(decide(live({ selfieFaces: [face(0.4)] })).status, 'failed');
});

test('liveness: the same person must be in all three photos', () => {
  const r = decide(live({ sideAFaces: [face(0.3, 0.9)] }));
  assert.strictEqual(r.status, 'failed');
  assert.match(r.note, /face changed/);
});

test('liveness: exactly one face, big enough, in each live photo', () => {
  assert.strictEqual(decide(live({ selfieFaces: [] })).status, 'failed');
  assert.strictEqual(decide(live({ selfieFaces: [face(0), face(0, 1)] })).status, 'failed');
  assert.strictEqual(decide(live({ sideBFaces: 'unreadable' })).status, 'failed');
  assert.strictEqual(decide(live({ selfieFaces: [face(0.02, 0, 50)] })).status, 'failed'); // tiny face
});

test('final status combines the MyKAD OCR result and the face result', () => {
  const ok = { status: 'verified', note: 'Your face matched the photo on your MyKAD.' };
  assert.strictEqual(combine('verified', '', ok).status, 'verified');
  assert.strictEqual(combine('verified', '', { status: 'failed', note: 'x' }).status, 'rejected');
  // MyKAD itself not verified: that result stands, whatever the face says
  assert.strictEqual(combine('unverified', 'rescan', ok).status, 'unverified');
});

test('a static photo sent as all three "live" photos fails liveness (real engine)', { timeout: 180000 }, async () => {
  const sample = path.join(__dirname, '../node_modules/@vladmandic/face-api/demo/sample2.jpg');
  const photo = `data:image/jpeg;base64,${fs.readFileSync(sample).toString('base64')}`;
  const r = await verifyFace({ icFront: photo, selfie: photo, sideA: photo, sideB: photo });
  assert.strictEqual(r.status, 'failed');
  assert.strictEqual(r.liveness.passed, false);
  assert.strictEqual(r.engine, 'face-api');
});

test('missing live photos fail without running the engine', async () => {
  const r = await verifyFace({ icFront: 'x', selfie: '', sideA: '', sideB: '' });
  assert.strictEqual(r.status, 'failed');
});
