// Checks that an uploaded MyKad / SSM certificate looks real (requirements
// Part D 5.4): picture size, the words printed on every card / certificate,
// and the name on it.
const crypto = require('crypto');
const sharp = require('sharp');
const { readText } = require('./ocr');

// Longest side of the photo, in pixels. The app sends up to 1600 px.
const MIN_IMAGE_SIDE = 800;

// Returns an error message, or null when the picture is fine.
const checkImageSize = async (buffer, label) => {
  let meta = null;
  try {
    meta = await sharp(buffer, { failOn: 'none' }).metadata();
  } catch (_) {
    meta = null;
  }
  if (!meta || !meta.width || !meta.height) {
    return `The ${label} is not a picture we can open. Please scan it again.`;
  }
  if (Math.max(meta.width, meta.height) < MIN_IMAGE_SIDE) {
    return `The ${label} photo is too small (${meta.width}x${meta.height}). Retake it closer so the card fills the frame.`;
  }
  return null;
};

// Letters only, upper case: "Kad Pengenalan" -> "KADPENGENALAN". OCR often
// drops or adds spaces, so words are compared without them.
const squash = (text) => String(text || '').toUpperCase().replace(/[^A-Z]/g, '');

// Printed on every MyKad. At least 2 must be found (OCR misses some).
const MYKAD_WORDS = ['MYKAD', 'KADPENGENALAN', 'MALAYSIA', 'IDENTITYCARD'];
const hasMykadWords = (text) => {
  const t = squash(text);
  return MYKAD_WORDS.filter((w) => t.includes(w)).length >= 2;
};

// Printed on SSM certificates / business registration forms.
const SSM_WORDS = ['SURUHANJAYASYARIKATMALAYSIA', 'COMPANIESCOMMISSIONOFMALAYSIA', 'SURUHANJAYASYARIKAT', 'COMPANIESCOMMISSION'];
const hasSsmWords = (text) => {
  const t = squash(text);
  return SSM_WORDS.some((w) => t.includes(w));
};

// Parts of a Malaysian name that are left out when comparing.
const NAME_FILLERS = new Set(['BIN', 'BINTI', 'BTE', 'BT', 'ANAK', 'AK', 'AL', 'AP', 'SO', 'DO',
  'SDN', 'BHD', 'ENTERPRISE', 'ENT', 'TRADING', 'PLT', 'AND']);

const nameTokens = (value) =>
  String(value || '')
    .toUpperCase()
    .replace(/\b([ASD])\s*\/\s*([LPO])\b/g, ' ') // A/L, A/P, S/O, D/O
    .replace(/[^A-Z]+/g, ' ')
    .split(' ')
    .filter((w) => w.length >= 2 && !NAME_FILLERS.has(w));

// Edit distance, for OCR mistakes like "TAN" read as "TAM".
const distance = (a, b) => {
  const row = Array.from({ length: b.length + 1 }, (_, i) => i);
  for (let i = 1; i <= a.length; i++) {
    let prev = row[0];
    row[0] = i;
    for (let j = 1; j <= b.length; j++) {
      const keep = row[j];
      row[j] = Math.min(row[j] + 1, row[j - 1] + 1, prev + (a[i - 1] === b[j - 1] ? 0 : 1));
      prev = keep;
    }
  }
  return row[b.length];
};

// True when at least 80% of the words of `name` appear in the OCR text
// (ignoring case, spaces, BIN / BINTI / ANAK / A/L / A/P; one wrong letter
// allowed in words of 4+ letters).
const NAME_MATCH = 0.8;
const nameMatches = (name, text) => {
  const wanted = nameTokens(name);
  if (wanted.length === 0) return false;
  const found = nameTokens(text);
  const hits = wanted.filter((w) =>
    found.some((f) => f === w || (w.length >= 4 && Math.abs(f.length - w.length) <= 1 && distance(f, w) <= 1))
  ).length;
  return hits / wanted.length >= NAME_MATCH;
};

// Full-text OCR (letters and digits), cached by the image's SHA-256 so the
// same photo isn't read twice. `good(text)` says when to stop trying more
// processed versions of the image.
const CACHE_MS = 30 * 60 * 1000;
const cache = new Map();
const ocrTextFrom = async (buffer, good) => {
  const key = crypto.createHash('sha256').update(buffer).digest('hex');
  const hit = cache.get(key);
  if (hit && Date.now() - hit.at < CACHE_MS) return hit.text;
  // If no single pass is good enough, keep the text of ALL passes (the
  // card words may be read in one pass and the name in another).
  const { text: best, hits, allText } = await readText(buffer, (t) => (good(t) ? [true] : []), { whitelist: '' });
  const text = hits.length ? best : allText;
  if (cache.size >= 100) cache.delete(cache.keys().next().value);
  cache.set(key, { text, at: Date.now() });
  return text;
};

module.exports = { checkImageSize, ocrTextFrom, hasMykadWords, hasSsmWords, nameMatches, nameTokens };
