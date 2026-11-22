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

// Turns the photo (after fixing EXIF orientation), for cards photographed
// sideways or upside down.
async function turn(buffer, degrees) {
  try {
    const upright = await sharp(buffer, { failOn: 'none' }).rotate().toBuffer();
    return await enhance(await sharp(upright, { failOn: 'none' }).rotate(degrees).toBuffer());
  } catch (_) {
    return buffer;
  }
}

// ---------------------------------------------------------------------------
// Run OCR over progressively-processed versions of the image and stop at the
// first that yields a match. `extract(text)` returns an array of hits ([] if
// none). `whitelist` restricts the characters Tesseract will output.
//
// Passes, cheapest / most likely first:
//   1. cleaned-up photo, normal page layout
//   2. cleaned-up photo, "sparse text" layout (PSM 11) - better for ID
//      cards, where text is scattered around a photo
//   3. black / white version   4. original photo
//   5-7. turned 180 / 90 / 270 degrees (sideways or upside-down photos)
// ---------------------------------------------------------------------------
async function readText(buffer, extract, { whitelist = '' } = {}) {
  const variants = [
    { image: () => enhance(buffer), psm: '3' },
    { image: () => enhance(buffer), psm: '11' },
    { image: () => binarise(buffer), psm: '3' },
    { image: async () => buffer, psm: '3' },
    { image: () => turn(buffer, 180), psm: '11' },
    { image: () => turn(buffer, 90), psm: '11' },
    { image: () => turn(buffer, 270), psm: '11' },
  ];

  let lastText = '';
  let lastHits = [];
  const allTexts = []; // every pass, for checks that look at all of them

  for (const { image: makeImage, psm } of variants) {
    const image = await makeImage();
    const text = await queue(async () => {
      const worker = await getWorker();
      await worker.setParameters({ tessedit_char_whitelist: whitelist, tessedit_pageseg_mode: psm });
      const { data } = await worker.recognize(image);
      return data.text || '';
    });

    lastText = text;
    allTexts.push(text);
    lastHits = extract(text) || [];
    if (lastHits.length > 0) {
      return { text, hits: lastHits, allText: allTexts.join(' \n ') };
    }
  }

  return { text: lastText, hits: lastHits, allText: allTexts.join(' \n ') };
}

module.exports = { readText };
