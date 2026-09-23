const { createWorker } = require('tesseract.js');
const sharp = require('sharp');

// ---------------------------------------------------------------------------
// One reusable Tesseract worker, with calls serialised (a worker handles one
// job at a time, and we change parameters per call).
// ---------------------------------------------------------------------------
let _worker = null;
let _chain = Promise.resolve();

async function getWorker() {
  if (!_worker) {
    _worker = await createWorker('eng');
  }
  return _worker;
}

function queue(fn) {
  const run = _chain.then(fn, fn);
  _chain = run.catch(() => {});
  return run;
}

// ---------------------------------------------------------------------------
// Image clean-up for phones with weak cameras: fix rotation, go greyscale,
// upscale small images, stretch contrast, sharpen. Any failure falls back to
// the original bytes so OCR still runs.
// ---------------------------------------------------------------------------
async function enhance(buffer, { targetMinSide = 1600 } = {}) {
  try {
    const meta = await sharp(buffer, { failOn: 'none' }).metadata();
    let pipeline = sharp(buffer, { failOn: 'none' })
      .rotate() // honour EXIF orientation
      .grayscale()
      .normalise(); // contrast stretch

    const minSide = Math.min(meta.width || 0, meta.height || 0);
    if (minSide && meta.width && minSide < targetMinSide) {
      const factor = Math.min(3, targetMinSide / minSide);
      pipeline = pipeline.resize(Math.round(meta.width * factor));
    }

    return await pipeline
      .linear(1.2, -12) // a little extra contrast
      .sharpen()
      .png()
      .toBuffer();
  } catch (_) {
    return buffer;
  }
}

// High-contrast black/white version — helps when lighting is uneven or faded.
async function binarise(buffer) {
  try {
    return await sharp(buffer, { failOn: 'none' })
      .rotate()
      .grayscale()
      .normalise()
      .median(1) // knock out speckle noise
      .threshold(145)
      .png()
      .toBuffer();
  } catch (_) {
    return buffer;
  }
}

// ---------------------------------------------------------------------------
// Run OCR over progressively-processed versions of the image and stop at the
// first that yields a match. `extract(text)` returns an array of hits ([] if
// none). `whitelist` restricts the characters Tesseract will output.
// ---------------------------------------------------------------------------
async function readText(buffer, extract, { whitelist = '' } = {}) {
  const variants = [
    () => enhance(buffer),
    () => binarise(buffer),
    async () => buffer,
  ];

  let lastText = '';
  let lastHits = [];

  for (const makeImage of variants) {
    const image = await makeImage();
    const text = await queue(async () => {
      const worker = await getWorker();
      await worker.setParameters({ tessedit_char_whitelist: whitelist });
      const { data } = await worker.recognize(image);
      return data.text || '';
    });

    lastText = text;
    lastHits = extract(text) || [];
    if (lastHits.length > 0) {
      return { text, hits: lastHits };
    }
  }

  return { text: lastText, hits: lastHits };
}

module.exports = { readText };
