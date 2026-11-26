// Face verification for Personal (MyKad) accounts - free and self-hosted.
//
// The phone runs the live part (Google ML Kit): the user blinks and turns
// their head to each side, and the app sends three photos taken during it:
//   selfie  looking straight at the camera
//   sideA   head turned to one side
//   sideB   head turned to the other side
// This server then decides, so a tampered app can't just say "passed":
//   1. Liveness: exactly one face in each photo, the same person in all
//      three, and the head really turned both ways (a flat photo held up to
//      the camera can't show the face from two sides).
//   2. Face match: the selfie against the portrait on the MyKAD front.
//
// Engine: @vladmandic/face-api (open source, models bundled in the package)
// on TensorFlow.js, in a child process (utils/faceWorker.js) that exits after
// each check so its memory is freed. No third party, no API key.

const path = require('path');
const { fork } = require('child_process');

// Face "distance" between two photos: below about 0.5 is usually the same
// person. A MyKad portrait is small and printed under a hologram, so scores
// against it are worse than selfie-to-selfie; borderline results go to an
// admin instead of failing. Tune in backend/.env if needed.
const num = (value, fallback) => (value != null && value !== '' && Number.isFinite(Number(value)) ? Number(value) : fallback);
const MATCH_MAX = num(process.env.FACE_MATCH_MAX, 0.5); // <= verified
const REVIEW_MAX = num(process.env.FACE_REVIEW_MAX, 0.65); // <= pending admin review; above: failed
const SAME_PERSON_MAX = 0.55; // selfie vs the two head-turn photos
const TURN_MIN = 0.12; // how far the nose must move off-centre for a head turn
const FRONTAL_MAX = 0.15; // the straight-on selfie
const MIN_FACE_SHARE = 0.15; // the selfie face must be at least 15% of the photo's width
const WORKER_TIMEOUT_MS = num(process.env.FACE_TIMEOUT_MS, 5 * 60 * 1000);

const enabled = () => String(process.env.FACE_VERIFICATION || 'on').toLowerCase() !== 'off';

const base64Of = (value) => {
  if (!value || typeof value !== 'string') return '';
  const comma = value.indexOf(',');
  return value.startsWith('data:') && comma !== -1 ? value.slice(comma + 1) : value;
};

const distance = (a, b) => {
  let sum = 0;
  for (let i = 0; i < a.length; i++) sum += (a[i] - b[i]) ** 2;
  return Math.sqrt(sum);
};

const round = (n) => Math.round(n * 1000) / 1000;
const area = (f) => f.width * (f.height || f.width);
const largestFirst = (faces) => [...faces].sort((a, b) => area(b) - area(a));

// The one face in a live photo, or the reason it can't be used.
const singleFace = (faces, label) => {
  if (faces === 'unreadable' || faces == null) return { problem: `The ${label} could not be opened.` };
  if (faces.length === 0) return { problem: `No face was found in the ${label}.` };
  if (faces.length > 1) return { problem: `More than one face was found in the ${label}. Only you should be in the camera.` };
  return { face: faces[0] };
};

// The decision, from the measured faces (pure, so it can be unit tested).
//   { selfieFaces, sideAFaces, sideBFaces, icFaces }: arrays of
//     { width, imageWidth, yaw, descriptor }
//   -> { status: 'verified' | 'pending' | 'failed', note, distance, liveness }
const decide = ({ selfieFaces, sideAFaces, sideBFaces, icFaces }) => {
  const RETRY = 'Do the face check again in good light, with only your face in the camera.';
  const liveness = { passed: false, yawSelfie: null, yawA: null, yawB: null, sameA: null, sameB: null };
  const fail = (note) => ({ status: 'failed', note, distance: null, liveness });

  // 1. Liveness
  const selfie = singleFace(selfieFaces, 'selfie');
  if (selfie.problem) return fail(`${selfie.problem} ${RETRY}`);
  const a = singleFace(sideAFaces, 'first head-turn photo');
  if (a.problem) return fail(`${a.problem} ${RETRY}`);
  const b = singleFace(sideBFaces, 'second head-turn photo');
  if (b.problem) return fail(`${b.problem} ${RETRY}`);

  Object.assign(liveness, {
    yawSelfie: round(selfie.face.yaw),
    yawA: round(a.face.yaw),
    yawB: round(b.face.yaw),
    sameA: round(distance(selfie.face.descriptor, a.face.descriptor)),
    sameB: round(distance(selfie.face.descriptor, b.face.descriptor)),
  });

  if (selfie.face.width < selfie.face.imageWidth * MIN_FACE_SHARE) {
    return fail(`Your face is too small in the selfie. Hold the phone closer. ${RETRY}`);
  }
  if (liveness.sameA > SAME_PERSON_MAX || liveness.sameB > SAME_PERSON_MAX) {
    return fail(`The face changed during the live check. ${RETRY}`);
  }
  const turnedBothWays =
    Math.abs(a.face.yaw) >= TURN_MIN && Math.abs(b.face.yaw) >= TURN_MIN && Math.sign(a.face.yaw) !== Math.sign(b.face.yaw);
  if (!turnedBothWays || Math.abs(selfie.face.yaw) > FRONTAL_MAX) {
    return fail(`The live check could not see your head turn to both sides. ${RETRY}`);
  }
  liveness.passed = true;

  // 2. Selfie vs the MyKAD portrait: the largest face on the card (newer
  //    cards also print a small "ghost" photo).
  const ic = Array.isArray(icFaces) ? largestFirst(icFaces) : [];
  if (ic.length === 0) {
    return {
      status: 'pending',
      note: 'The live check passed, but we could not find the photo on your MyKAD. An admin will compare them.',
      distance: null,
      liveness,
    };
  }
  const d = round(distance(selfie.face.descriptor, ic[0].descriptor));
  if (d <= MATCH_MAX) {
    return { status: 'verified', note: 'Your face matched the photo on your MyKAD.', distance: d, liveness };
  }
  if (d <= REVIEW_MAX) {
    return {
      status: 'pending',
      note: 'Your face is a close but not certain match to your MyKAD photo. An admin will review it.',
      distance: d,
      liveness,
    };
  }
  return {
    status: 'failed',
    note: 'Your face does not match the photo on your MyKAD. Do the face check again, or contact SwkHarvest support if this is wrong.',
    distance: d,
    liveness,
  };
};

// Measures the faces in the given images in a child process.
// images: [{ data: dataUrl | '', maxSide, inputSize }] -> [faces[] | null | 'unreadable']
const measureFaces = (images) =>
  new Promise((resolve, reject) => {
    const child = fork(path.join(__dirname, 'faceWorker.js'), [], { stdio: ['ignore', 'ignore', 'pipe', 'ipc'] });
    let stderr = '';
    let settled = false;
    const finish = (fn, value) => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      fn(value);
    };
    const timer = setTimeout(() => {
      child.kill('SIGKILL');
      finish(reject, new Error('face check timed out'));
    }, WORKER_TIMEOUT_MS);
    child.stderr.on('data', (chunk) => {
      stderr = (stderr + chunk).slice(-2000);
    });
    child.on('message', (msg) => (msg && msg.ok ? finish(resolve, msg.results) : finish(reject, new Error((msg && msg.error) || 'face worker failed'))));
    child.on('error', (error) => finish(reject, error));
    child.on('exit', (code) => finish(reject, new Error(`face worker exited (${code}) ${stderr.trim().split('\n').pop() || ''}`)));
    child.send({ images: images.map((i) => ({ ...i, data: base64Of(i.data) })) });
  });

// Runs the whole check. Never throws: if the engine fails, the result is
// 'pending' so an admin decides.
// -> { status, note, distance, liveness, engine, checkedAt }
const verifyFace = async ({ icFront, selfie, sideA, sideB }) => {
  const meta = { engine: 'face-api', checkedAt: new Date() };
  if (!enabled()) {
    return { ...meta, status: 'pending', note: 'The automatic face check is switched off. An admin will compare your selfie with your MyKAD.', distance: null, liveness: { passed: false } };
  }
  if (![selfie, sideA, sideB].every((v) => base64Of(v))) {
    return { ...meta, status: 'failed', note: 'The live face check photos are missing. Please do the face check again.', distance: null, liveness: { passed: false } };
  }
  try {
    const [icFaces, selfieFaces, sideAFaces, sideBFaces] = await measureFaces([
      // The MyKAD portrait is small: give the detector more pixels.
      { data: icFront || '', maxSide: 1400, inputSize: 608 },
      { data: selfie, maxSide: 640, inputSize: 416 },
      { data: sideA, maxSide: 640, inputSize: 416 },
      { data: sideB, maxSide: 640, inputSize: 416 },
    ]);
    return { ...meta, ...decide({ selfieFaces, sideAFaces, sideBFaces, icFaces: icFaces === 'unreadable' ? [] : icFaces }) };
  } catch (error) {
    console.error('Face verification failed:', error.message);
    return { ...meta, status: 'pending', note: 'The automatic face check is unavailable right now. An admin will compare your selfie with your MyKAD.', distance: null, liveness: { passed: false } };
  }
};

module.exports = { verifyFace, decide, measureFaces, MATCH_MAX, REVIEW_MAX, TURN_MIN };
