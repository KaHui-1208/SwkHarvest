// Child process for utils/faceMatch.js: loads the face models, measures the
// faces in the photos it is sent, replies once and exits, so all its memory
// goes back to the system (Render's free plan only has 512 MB).
//
// Message in:  { images: [{ data: base64 | '', maxSide, inputSize }] }
// Message out: { ok: true, results: [[face, ...] | null, ...] }  or  { ok: false, error }
//   face = { width, height, imageWidth, yaw, descriptor: number[128] }

const path = require('path');
const sharp = require('sharp');

// 'cpu' (default) uses little memory but is slower; 'wasm' is about 3x faster
// but keeps ~150 MB more. Set FACE_BACKEND=wasm in .env to switch.
const BACKEND = String(process.env.FACE_BACKEND || 'cpu').toLowerCase() === 'wasm' ? 'wasm' : 'cpu';

// Detector confidence above which a photo is taken to be the right way up.
const CONFIDENT = 0.8;

const loadEngine = async () => {
  const tf = require('@tensorflow/tfjs');
  if (BACKEND === 'wasm') {
    const wasm = require('@tensorflow/tfjs-backend-wasm');
    wasm.setWasmPaths(`${path.dirname(require.resolve('@tensorflow/tfjs-backend-wasm/dist/tfjs-backend-wasm.wasm'))}${path.sep}`);
  }
  const faceapi = require('@vladmandic/face-api/dist/face-api.node-wasm.js');
  await tf.setBackend(BACKEND);
  await tf.ready();
  const modelDir = path.join(path.dirname(require.resolve('@vladmandic/face-api/package.json')), 'model');
  await faceapi.nets.tinyFaceDetector.loadFromDisk(modelDir);
  await faceapi.nets.faceLandmark68Net.loadFromDisk(modelDir);
  await faceapi.nets.faceRecognitionNet.loadFromDisk(modelDir);
  return { tf, faceapi };
};

const facesIn = async ({ tf, faceapi }, buffer, maxSide, inputSize, turn = 0) => {
  const raw = await sharp(buffer)
    .rotate() // honour the phone's EXIF orientation
    .rotate(turn) // extra turn when no face was found upright (see below)
    .resize({ width: maxSide, height: maxSide, fit: 'inside' })
    .removeAlpha()
    .raw()
    .toBuffer({ resolveWithObject: true });
  const tensor = tf.tensor3d(new Uint8Array(raw.data), [raw.info.height, raw.info.width, 3], 'int32');
  try {
    const found = await faceapi
      .detectAllFaces(tensor, new faceapi.TinyFaceDetectorOptions({ inputSize, scoreThreshold: 0.45 }))
      .withFaceLandmarks()
      .withFaceDescriptors();
    return found.map((r) => {
      const p = r.landmarks.positions;
      // Nose tip (30) against the outer eye corners (36, 45): about 0 when
      // looking straight ahead, clearly + or - when the head is turned.
      const eyeWidth = p[45].x - p[36].x || 1;
      return {
        score: r.detection.score,
        width: r.detection.box.width,
        height: r.detection.box.height,
        imageWidth: raw.info.width,
        yaw: (p[30].x - (p[36].x + p[45].x) / 2) / eyeWidth,
        descriptor: Array.from(r.descriptor),
      };
    });
  } finally {
    tf.dispose(tensor);
  }
};

process.once('message', async ({ images }) => {
  try {
    const engine = await loadEngine();
    const results = [];
    for (const image of images) {
      if (!image.data) {
        results.push(null);
        continue;
      }
      try {
        const buffer = Buffer.from(image.data, 'base64');
        // Tablet cameras / photos can arrive sideways or upside down. The
        // detector is most confident when the face is upright (tested on all
        // 4 turns of several faces), so: keep the photo as it is when it is
        // confident, otherwise try every turn and keep the most confident.
        const bestScore = (faces) => (faces.length ? Math.max(...faces.map((f) => f.score)) : 0);
        let best = await facesIn(engine, buffer, image.maxSide, image.inputSize, 0);
        if (bestScore(best) < CONFIDENT) {
          for (const turn of [90, 270, 180]) {
            const faces = await facesIn(engine, buffer, image.maxSide, image.inputSize, turn);
            if (bestScore(faces) > bestScore(best)) best = faces;
          }
        }
        results.push(best);
      } catch (_) {
        results.push('unreadable');
      }
    }
    process.send({ ok: true, results }, () => process.exit(0));
  } catch (error) {
    process.send({ ok: false, error: error.message }, () => process.exit(1));
  }
});
