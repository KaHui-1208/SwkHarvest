const express = require('express');
const { passwordProblem } = require('../utils/passwordPolicy');
const bcrypt = require('bcryptjs');

const User = require('../models/User');
const { readText } = require('../utils/ocr');

const { normalisePhone } = require('../utils/phone');
const crypto = require('crypto');
const { signToken, TOKEN_LIFETIME } = require('../utils/authToken');
const { sendMail } = require('../utils/mailer');
const { getAuth } = require('../config/firebase');
const { parseIc, digitsOf, formatIc } = require('../utils/mykad');
const { checkSsm, ssmKey } = require('../utils/ssm');
const { hashId, hashImage } = require('../utils/idHash');
const { notifyAdmins } = require('../utils/verification');
const { checkImageSize, ocrTextFrom, hasMykadWords, hasSsmWords, nameMatches } = require('../utils/documentCheck');
const requireAuth = require('../middleware/requireAuth');
const { queueFaceCheck } = require('../utils/faceJobs');
const { enabled: faceCheckEnabled } = require('../utils/faceMatch');

const RESET_CODE_MINUTES = 15;
const RESET_MAX_ATTEMPTS = 5;
const RESET_RESEND_SECONDS = 60;
const hashCode = (code) => crypto.createHash('sha256').update(String(code)).digest('hex');

// Finds a user by email or Malaysian phone number.
const findByIdentifier = (identifier, extraSelect = '') => {
  const login = String(identifier || '').trim();
  if (!login) return null;
  if (login.includes('@')) return User.findOne({ email: login.toLowerCase() }).select(extraSelect);
  const phone = normalisePhone(login);
  return phone ? User.findOne({ phoneNumber: phone }).select(extraSelect) : null;
};

// "zhiyu6880@gmail.com" -> "zh•••••@gmail.com", to say where the code went.
const maskEmail = (email) => {
  const [name, domain] = String(email).split('@');
  return `${name.slice(0, 2)}${'•'.repeat(Math.max(3, name.length - 2))}@${domain}`;
};

const router = express.Router();

// Matches a Malaysian IC number, e.g. 950212-13-5819
// Every 6-2-4 digit group (dashes / spaces optional), not just the first.
const IC_PATTERN_ALL = /(?<!\d)(\d{6})[-\s]?(\d{2})[-\s]?(\d{4})(?!\d)/g;

// Character sets Tesseract is allowed to emit, to cut noise on poor photos
const IC_WHITELIST = '0123456789- ';
const SSM_WHITELIST = '0123456789-() ABCDEFGHIJKLMNOPQRSTUVWXYZ';

// Could this be a real MyKad number? (a real date of birth and a valid
// place-of-birth code). Most OCR misreads - one digit wrong, or another
// number on the card such as the chip serial - fail this, so they are
// skipped and the next OCR pass is tried. Under-18 still counts as possible:
// registration explains that case itself.
const isPossibleIc = (digits) => {
  const ic = parseIc(digits);
  return ic.ok || /older/.test(ic.reason || '');
};

// Every possible IC number in an OCR text blob ('950212-13-5819', ...).
const extractIcNumbers = (text) => {
  const found = [];
  for (const m of String(text || '').matchAll(IC_PATTERN_ALL)) {
    const digits = `${m[1]}${m[2]}${m[3]}`;
    if (!isPossibleIc(digits)) continue;
    const formatted = `${m[1]}-${m[2]}-${m[3]}`;
    if (!found.includes(formatted)) found.push(formatted);
  }
  return found;
};

// How many of the 12 digits differ (both numbers 12 digits).
const digitDifference = (a, b) => {
  let n = 0;
  for (let i = 0; i < 12; i++) if (a[i] !== b[i]) n++;
  return n;
};

// Matches Malaysian SSM registration numbers on a certificate:
//  - new 12-digit format:   YYYY CC XXXXXX  (year 19xx/20xx), spaces optional
//  - old ROB / ROC format:  6-12 digits + optional dash + trailing letter
//                           e.g. 002567631-M, 1234567-A, 123456-X
//  - old business w/ prefix: AB1234567-X  (two letters + digits + letter)
const SSM_PATTERNS = [
  /\b((?:19|20)\d{2}\s?\d{2}\s?\d{6})\b/g,
  /\b(\d{6,12}\s?-?\s?[A-Z])\b/g,
  /\b([A-Z]{2}\s?\d{6,8}\s?-?\s?[A-Z])\b/g,
];

// Uppercase + strip everything except letters/digits, for a tolerant compare
const normaliseReg = (value) =>
  String(value || '')
    .toUpperCase()
    .replace(/[^A-Z0-9]/g, '');

// Same, but also drop leading zeros — people often type 2567631-M for 002567631-M
const regKey = (value) => normaliseReg(value).replace(/^0+/, '');

// True when two registration numbers are the same, ignoring spacing, dashes,
// case and leading zeros
const regsMatch = (a, b) =>
  normaliseReg(a) === normaliseReg(b) || regKey(a) === regKey(b);

// Pull every SSM-number-shaped token out of an OCR text blob
const extractSsmNumbers = (text) => {
  const found = [];
  for (const pattern of SSM_PATTERNS) {
    const matches = String(text || '').matchAll(pattern);
    for (const m of matches) {
      const cleaned = m[1].replace(/\s/g, '');
      if (!found.includes(cleaned)) found.push(cleaned);
    }
  }
  return found;
};

// Strip sensitive / internal fields before returning a user to the client
const publicUser = (user) => ({
  id: user._id,
  name: user.name,
  email: user.email,
  phoneNumber: user.phoneNumber || '',
  accountType: user.accountType,
  role: user.role,
  verificationType: user.verificationType,
  idNumber: user.idNumber,
  entityName: user.entityName,
  division: user.division,
  verified: user.verified,
  verificationStatus: user.verificationStatus || (user.verified ? 'verified' : 'unverified'),
  verificationNote: user.verificationNote || '',
  faceVerificationStatus: (user.faceVerification && user.faceVerification.status) || 'none',
  faceVerificationNote: (user.faceVerification && user.faceVerification.note) || '',
  isAdmin: user.isAdmin === true,
  hasIdentityCardFront: Boolean(
    user.identityCardFront && user.identityCardFront.data
  ),
  hasIdentityCardBack: Boolean(
    user.identityCardBack && user.identityCardBack.data
  ),
  hasBusinessCertificate: Boolean(
    user.businessCertificate && user.businessCertificate.data
  ),
  createdAt: user.createdAt,
});

// Turn a "data:image/...;base64,xxxx" string (or a bare base64 string) into a Buffer
const dataUrlToBuffer = (value) => {
  if (!value || typeof value !== 'string') return null;
  const comma = value.indexOf(',');
  const base64 = value.startsWith('data:') && comma !== -1
    ? value.slice(comma + 1)
    : value;
  try {
    const buffer = Buffer.from(base64, 'base64');
    return buffer.length ? buffer : null;
  } catch (_) {
    return null;
  }
};

// ---------------------------------------------------------------------------
// OCR results cache. The app scans the card first (/scan-ic, /verify-ssm) and
// then registers with the same images; the server re-checks them at
// /register, and this cache stops it running Tesseract twice. Keyed by the
// image's SHA-256, so it only helps for the exact same bytes.
// ---------------------------------------------------------------------------
const OCR_CACHE_MS = 30 * 60 * 1000;
const OCR_CACHE_MAX = 200;
const ocrCache = new Map();
const cacheGet = (key) => {
  const hit = ocrCache.get(key);
  if (!hit) return undefined;
  if (Date.now() - hit.at > OCR_CACHE_MS) {
    ocrCache.delete(key);
    return undefined;
  }
  return hit.value;
};
const cacheSet = (key, value) => {
  if (ocrCache.size >= OCR_CACHE_MAX) ocrCache.delete(ocrCache.keys().next().value);
  ocrCache.set(key, { value, at: Date.now() });
};

// IC number OCR'd from one MyKad image ('950212-13-5819'), or null.
const ocrIcFrom = async (buffer) => {
  const key = `ic:${hashImage(buffer)}`;
  const cached = cacheGet(key);
  if (cached !== undefined) return cached;
  const { hits } = await readText(buffer, extractIcNumbers, { whitelist: IC_WHITELIST });
  const found = hits[0] || null;
  cacheSet(key, found);
  return found;
};

// Looks for one particular IC number ([wantedDigits], 12 digits) on a MyKad
// image, trying every OCR pass until it turns up. Returns
//   { found: true }  or  { found: false, candidates: ['950212-13-5819', ...] }
// with every possible IC number any pass read, so "the card shows another
// number" is only said when that is really what was read.
const ocrIcLookFor = async (buffer, wantedDigits) => {
  // Scan & Verify (/scan-ic) usually read this exact photo a moment ago:
  // if it found the wanted number, don't run OCR again (it is slow).
  const scanned = cacheGet(`ic:${hashImage(buffer)}`);
  if (scanned && digitsOf(scanned) === wantedDigits) return { found: true, candidates: [scanned] };
  const key = `icwant:${hashImage(buffer)}:${wantedDigits}`;
  const cached = cacheGet(key);
  if (cached !== undefined) return cached;
  const { hits, allText } = await readText(
    buffer,
    (t) => extractIcNumbers(t).filter((n) => digitsOf(n) === wantedDigits),
    { whitelist: IC_WHITELIST }
  );
  const result = hits.length ? { found: true, candidates: hits } : { found: false, candidates: extractIcNumbers(allText) };
  cacheSet(key, result);
  return result;
};

// SSM-number-shaped tokens OCR'd from a certificate. With `wanted`, keeps
// trying image variants until that number turns up.
const ocrSsmFrom = async (buffer, wanted) => {
  const key = `ssm:${hashImage(buffer)}:${wanted ? ssmKey(wanted) : ''}`;
  const cached = cacheGet(key);
  if (cached !== undefined) return cached;
  const { text, hits, allText } = await readText(
    buffer,
    (t) => {
      const nums = extractSsmNumbers(t);
      return wanted ? nums.filter((n) => regsMatch(n, wanted)) : nums;
    },
    { whitelist: SSM_WHITELIST }
  );
  // When the wanted number never turned up, look at what EVERY pass read
  // (not just the last, often a turned and garbled photo), so a certificate
  // showing a different number is reported as such, not as "unreadable".
  const candidates = extractSsmNumbers(hits.length ? text : allText);
  cacheSet(key, candidates);
  return candidates;
};

// Thrown by checkIdentity: `status` is the HTTP status to reply with.
class IdentityError extends Error {
  constructor(status, message) {
    super(message);
    this.status = status;
  }
}

const last4 = (digits) => String(digits).slice(-4);

// Checks the IC / SSM number's format and that no other account uses it.
// Returns { type, key, idHash, display } (no OCR).
// `excludeId`: the user's own account, when they rescan from their Profile.
const checkIdFormatAndDuplicate = async (type, idNumber, excludeId = null) => {
  const others = excludeId ? { _id: { $ne: excludeId } } : {};
  if (type === 'ic') {
    const ic = parseIc(idNumber);
    if (!ic.ok) throw new IdentityError(400, ic.reason);
    const idHash = hashId('ic', ic.digits);
    if (await User.exists({ idHash, ...others })) {
      throw new IdentityError(409, 'This MyKad is already linked to another account. Use "Forgot password" on the login screen to get into it.');
    }
    return { type, key: ic.digits, idHash, display: `XXXXXX-XX-${last4(ic.digits)}` };
  }
  const ssm = checkSsm(idNumber);
  if (!ssm.ok) throw new IdentityError(400, ssm.reason);
  const idHash = hashId('ssm', ssmKey(ssm.normalized));
  if (await User.exists({ idHash, ...others })) {
    throw new IdentityError(409, 'This SSM number is already linked to another account. Use "Forgot password" on the login screen to get into it.');
  }
  return { type, key: ssm.normalized, idHash, display: ssm.normalized };
};

// The server's own verification at registration (requirements Part D 5.1-5.3).
// The app's opinion is never used. Returns the fields to save on the user:
//   { idNumber, idHash, documentHashes, verificationStatus, verificationNote,
//     verified, verifiedAt, verifiedBy }
// Throws IdentityError for problems the user has to fix.
//
// 5.4: on top of the number, the card must look like a real MyKad / SSM
// certificate (its printed words) and show the registered name. If the
// number matches but one of these fails, the account is 'pending' (OCR is
// not perfect, so an admin decides) rather than refused.
// Personal accounts also send three live photos from the app's face check
// (selfie, sideA, sideB). They are checked in the background (utils/faceJobs):
// a MyKAD that passes OCR is saved as 'pending' with faceVerification
// 'checking' until the face check decides.
const MAX_LIVE_PHOTO_BYTES = 2 * 1024 * 1024;

const checkIdentity = async ({ type, idNumber, front, back, certificate, name, entityName, selfie, sideA, sideB, faceConsent, faceConsentAt, excludeId = null }) => {
  const id = await checkIdFormatAndDuplicate(type, idNumber, excludeId);

  const images =
    type === 'ic'
      ? [dataUrlToBuffer(front), dataUrlToBuffer(back)]
      : [dataUrlToBuffer(certificate)];
  if (images.some((b) => !b)) {
    throw new IdentityError(
      400,
      type === 'ic'
        ? 'Please scan or upload both the front and the back of your MyKAD.'
        : 'Please scan or upload your SSM registration certificate.'
    );
  }

  const labels = type === 'ic' ? ['MyKAD front', 'MyKAD back'] : ['SSM certificate'];
  for (let i = 0; i < images.length; i++) {
    const problem = await checkImageSize(images[i], labels[i]);
    if (problem) throw new IdentityError(400, problem);
  }

  const documentHashes = images.map(hashImage);
  if (type === 'ic' && documentHashes[0] === documentHashes[1]) {
    throw new IdentityError(400, 'The front and back photos are the same picture. Please scan both sides of your MyKAD.');
  }
  if (await User.exists({ documentHashes: { $in: documentHashes }, ...(excludeId ? { _id: { $ne: excludeId } } : {}) })) {
    throw new IdentityError(
      409,
      'This photo was already used to register another account. Please scan your own card.'
    );
  }

  let status;
  let note;
  if (type === 'ic') {
    // Look for the number the user entered on the front, then the back
    // (the back prints it too), trying every OCR pass on each.
    let matched = false;
    const candidates = [];
    for (const buffer of images) {
      const look = await ocrIcLookFor(buffer, id.key);
      if (look.found) {
        matched = true;
        break;
      }
      for (const c of look.candidates) if (!candidates.includes(c)) candidates.push(c);
    }
    // The closest other number read, if any.
    const closest = candidates
      .map((c) => ({ c, diff: digitDifference(digitsOf(c), id.key) }))
      .sort((a, b) => a.diff - b.diff)[0];
    const read = matched ? id.key : closest ? closest.c : null;
    const readDigits = matched ? id.key : digitsOf(read);
    // MyKad is decided automatically, with no admin queue:
    //   verified   = the IC number read from the card matches the typed one
    //                AND the card shows the MyKad words or the user's name
    //                (OCR often misses one of them, rarely both)
    //   unverified = anything else; the user can rescan from Profile and
    //                meanwhile can browse / chat but not buy or sell.
    const RESCAN = 'Rescan your MyKAD in Profile > Identity: lay it flat in good light, fill the frame and avoid glare.';
    if (!read) {
      status = 'unverified';
      note = `We could not read the IC number on your MyKAD. ${RESCAN}`;
    } else if (readDigits === id.key) {
      const text = await ocrTextFrom(images[0], (t) => hasMykadWords(t) && nameMatches(name, t));
      const words = hasMykadWords(text);
      const nameOk = nameMatches(name, text);
      if (words && nameOk) {
        status = 'verified';
        note = 'Verified automatically: the IC number, the MyKAD and your name all matched.';
      } else if (words || nameOk) {
        status = 'verified';
        note = nameOk
          ? 'Verified automatically: the IC number and your name matched your MyKAD.'
          : 'Verified automatically: the IC number matched and the card is a MyKAD.';
      } else {
        status = 'unverified';
        note = `The IC number matched, but we could not confirm the card is a MyKAD showing your name. ${RESCAN}`;
      }
    } else if (closest && closest.diff === 1) {
      // One digit off is almost always the photo / OCR, not another card:
      // don't block registration, ask for a clearer rescan instead.
      status = 'unverified';
      note = `We read your MyKAD number as ${read}, one digit different from the number you entered. If your number is correct, ${RESCAN.charAt(0).toLowerCase()}${RESCAN.slice(1)}`;
    } else {
      throw new IdentityError(
        422,
        `The MyKAD shows a number ending in ${last4(readDigits)}, which does not match the number you entered. Check the number or rescan the card.`
      );
    }
  } else {
    // SSM is decided automatically too, with the same rule as MyKad:
    //   verified   = the SSM number on the certificate matches the typed one
    //                AND it shows the SSM words or the business name
    //   unverified = anything else (rescan from Profile)
    const RESCAN =
      'Rescan your SSM certificate in Profile > Business Registration: lay it flat in good light, fill the frame and avoid glare.';
    const candidates = await ocrSsmFrom(images[0], id.key);
    if (candidates.length === 0) {
      status = 'unverified';
      note = `We could not read the SSM number on your certificate. ${RESCAN}`;
    } else if (candidates.some((c) => regsMatch(c, id.key))) {
      const text = await ocrTextFrom(images[0], (t) => hasSsmWords(t) && nameMatches(entityName, t));
      const words = hasSsmWords(text);
      const nameOk = nameMatches(entityName, text);
      if (words && nameOk) {
        status = 'verified';
        note = 'Verified automatically: the SSM number, the certificate and your business name all matched.';
      } else if (words || nameOk) {
        status = 'verified';
        note = nameOk
          ? 'Verified automatically: the SSM number and your business name matched the certificate.'
          : 'Verified automatically: the SSM number matched and the document is an SSM certificate.';
      } else {
        status = 'unverified';
        note = `The SSM number matched, but we could not confirm the document is an SSM certificate showing your business name. ${RESCAN}`;
      }
    } else {
      throw new IdentityError(
        422,
        `The certificate shows "${candidates[0]}", which does not match the number you entered. Check the number or rescan the certificate.`
      );
    }
  }

  // Live face check (Personal / MyKAD only - SSM is unchanged).
  let face = {};
  if (type === 'ic') {
    const live = [selfie, sideA, sideB].map(dataUrlToBuffer);
    const hasLive = live.every(Boolean);
    // The app asks for consent before opening the camera; never take face
    // photos without it.
    const consented = faceConsent === true || faceConsent === 'true';
    if (hasLive && !consented) {
      throw new IdentityError(400, 'Please agree to the live selfie check before taking the face photos.');
    }
    const consentAt = hasLive ? (Number.isNaN(Date.parse(faceConsentAt)) ? new Date() : new Date(faceConsentAt)) : null;
    if (hasLive) {
      if (live.some((b) => b.length > MAX_LIVE_PHOTO_BYTES)) {
        throw new IdentityError(400, 'The face check photos are too large. Please do the face check again.');
      }
      const liveHashes = live.map(hashImage);
      if (new Set(liveHashes).size < live.length) {
        throw new IdentityError(400, 'The face check photos are all the same picture. Please do the live face check again.');
      }
      if (await User.exists({ documentHashes: { $in: liveHashes }, ...(excludeId ? { _id: { $ne: excludeId } } : {}) })) {
        throw new IdentityError(409, 'These face check photos were already used for another account. Please do the face check again.');
      }
      documentHashes.push(...liveHashes);
    }
    const ocrStatus = status;
    const ocrNote = note;
    const noPhotos = { faceSelfie: '', faceSideA: '', faceSideB: '' };
    if (status !== 'verified') {
      // The MyKAD itself has to be rescanned first; the selfie isn't kept.
      face = { faceVerification: { status: 'none', note: '', ocrStatus, ocrNote }, ...noPhotos };
    } else if (!faceCheckEnabled()) {
      // FACE_VERIFICATION=off (emergency switch): the MyKAD OCR result stands.
      face = { faceVerification: { status: 'none', note: 'Face check switched off', ocrStatus, ocrNote }, ...noPhotos };
    } else if (hasLive) {
      // Decided automatically in the background (utils/faceJobs.js).
      status = 'pending';
      note = 'Your MyKAD matched. We are now checking your face against your MyKAD photo - this takes a minute or two.';
      face = {
        faceVerification: { status: 'checking', note: '', ocrStatus, ocrNote, consentAt, attempts: 0 },
        faceSelfie: selfie,
        faceSideA: sideA,
        faceSideB: sideB,
      };
    } else {
      // e.g. an older app or the web version, which can't do the live check.
      status = 'unverified';
      note = 'Your MyKAD matched. To finish verifying, do the live face check in the SwkHarvest phone app (Profile > Verification).';
      face = { faceVerification: { status: 'none', note: 'No live face check was done.', ocrStatus, ocrNote }, ...noPhotos };
    }
  }

  return {
    ...face,
    idNumber: id.display,
    idHash: id.idHash,
    documentHashes,
    verificationStatus: status,
    verificationNote: note,
    verified: status === 'verified',
    verifiedAt: status === 'verified' ? new Date() : null,
    verifiedBy: status === 'verified' ? 'ocr' : '',
    verificationHistory: [{ status, note, by: 'ocr', at: new Date() }],
  };
};


// POST /api/auth/register
router.post('/register', async (req, res) => {
  try {
    const {
      name,
      email,
      phoneNumber,
      password,
      accountType,
      role,
      idNumber,
      entityName,
      division,
      identityCardFront,
      identityCardBack,
      businessCertificate,
      faceSelfie,
      faceSideA,
      faceSideB,
      faceConsent,
      faceConsentAt,
      registrationKey,
    } = req.body;
    // Note: a 'verified' value sent by the app is ignored on purpose. The
    // server decides (checkIdentity).

    if (!name || !email || !password) {
      return res
        .status(400)
        .json({ success: false, message: 'Name, email and password are required' });
    }

    // Same registration form sent again (e.g. the app timed out while the
    // server was still creating the account): return that account instead
    // of "already exists".
    const formKey = typeof registrationKey === 'string' && /^[a-f0-9]{16,64}$/i.test(registrationKey) ? registrationKey : '';
    if (formKey) {
      const already = await User.findOne({ registrationKey: formKey, createdAt: { $gte: new Date(Date.now() - 24 * 60 * 60 * 1000) } });
      if (already) {
        return res.status(201).json({
          success: true,
          alreadyCreated: true,
          message: `Your account was already created. Sign in with ${already.email}.`,
          user: publicUser(already),
        });
      }
    }

    const weakPassword = passwordProblem(password, { email, phone: phoneNumber, name });
    if (weakPassword) {
      return res.status(400).json({ success: false, message: weakPassword });
    }

    if (!idNumber) {
      return res
        .status(400)
        .json({ success: false, message: 'IC / SSM number is required' });
    }

    const normalisedPhone = normalisePhone(phoneNumber);
    if (!normalisedPhone) {
      return res
        .status(400)
        .json({ success: false, message: 'A valid Malaysian phone number (+60) is required' });
    }

    const normalisedEmail = String(email).toLowerCase().trim();

    const existing = await User.findOne({ email: normalisedEmail });
    if (existing) {
      return res
        .status(409)
        .json({ success: false, message: 'An account with this email already exists' });
    }

    // Phone numbers double as a login identifier, so they must be unique.
    const phoneTaken = await User.findOne({ phoneNumber: normalisedPhone });
    if (phoneTaken) {
      return res
        .status(409)
        .json({ success: false, message: 'An account with this phone number already exists' });
    }

    const isBusiness = accountType === 'business';
    if (isBusiness && !String(entityName || '').trim()) {
      return res
        .status(400)
        .json({ success: false, message: 'Company / business name is required' });
    }
    const identity = await checkIdentity({
      type: isBusiness ? 'ssm' : 'ic',
      idNumber,
      front: identityCardFront && identityCardFront.data,
      back: identityCardBack && identityCardBack.data,
      certificate: businessCertificate && businessCertificate.data,
      name,
      entityName,
      selfie: faceSelfie,
      sideA: faceSideA,
      sideB: faceSideB,
      faceConsent,
      faceConsentAt,
    });

    const hashedPassword = await bcrypt.hash(String(password), 10);

    const user = await User.create({
      name: String(name).trim(),
      email: normalisedEmail,
      phoneNumber: normalisedPhone,
      password: hashedPassword,
      accountType: isBusiness ? 'business' : 'personal',
      role: role === 'partner' ? 'partner' : 'farmer',
      // Personal accounts verify with MyKad, business accounts with SSM.
      verificationType: isBusiness ? 'ssm' : 'ic',
      entityName: entityName ? String(entityName).trim() : '',
      division: division ? String(division).trim() : '',
      ...(formKey ? { registrationKey: formKey } : {}),
      identityCardFront: {
        data: identityCardFront && identityCardFront.data ? identityCardFront.data : '',
        fileName:
          identityCardFront && identityCardFront.fileName
            ? identityCardFront.fileName
            : '',
      },
      identityCardBack: {
        data: identityCardBack && identityCardBack.data ? identityCardBack.data : '',
        fileName:
          identityCardBack && identityCardBack.fileName
            ? identityCardBack.fileName
            : '',
      },
      businessCertificate: {
        data:
          businessCertificate && businessCertificate.data
            ? businessCertificate.data
            : '',
        fileName:
          businessCertificate && businessCertificate.fileName
            ? businessCertificate.fileName
            : '',
      },
      ...identity,
    });

    // MyKad and SSM are both decided automatically now, so this no longer
    // happens at registration; kept in case a manual 'pending' step returns.
    const faceChecking = identity.faceVerification && identity.faceVerification.status === 'checking';
    if (faceChecking) {
      queueFaceCheck(user._id);
    } else if (identity.verificationStatus === 'pending') {
      notifyAdmins('New account to verify', `${user.name} (${user.email}) registered: ${identity.verificationNote}`);
    }

    return res.status(201).json({
      success: true,
      message:
        identity.verificationStatus === 'verified'
          ? 'Registration successful. Your account is verified.'
          : faceChecking
            ? 'Registration successful. We are checking your face against your MyKAD - you will get a notification in a minute or two.'
            : identity.verificationStatus === 'pending'
            ? 'Registration successful. We are checking your documents - you will get a notification soon.'
            : `Registration successful, but your account is not verified yet. ${identity.verificationNote}`,
      user: publicUser(user),
    });
  } catch (error) {
    if (error instanceof IdentityError) {
      return res.status(error.status).json({ success: false, message: error.message });
    }
    if (error && error.code === 11000 && error.keyPattern && error.keyPattern.idHash) {
      return res.status(409).json({
        success: false,
        message: 'This IC / SSM number is already linked to another account.',
      });
    }
    if (error && error.code === 11000) {
      return res
        .status(409)
        .json({ success: false, message: 'An account with this email already exists' });
    }
    console.error('Registration failed:', error.message);
    return res
      .status(500)
      .json({ success: false, message: 'Registration failed, please try again' });
  }
});

// POST /api/auth/login
router.post('/login', async (req, res) => {
  try {
    // `identifier` may be an email or a phone number; `email` is still
    // accepted for older clients.
    const { identifier, email, password } = req.body;
    const login = String(identifier || email || '').trim();

    if (!login || !password) {
      return res
        .status(400)
        .json({ success: false, message: 'Email/phone number and password are required' });
    }

    let query;
    if (login.includes('@')) {
      query = { email: login.toLowerCase() };
    } else {
      const phone = normalisePhone(login);
      if (!phone) {
        return res
          .status(401)
          .json({ success: false, message: 'Invalid email/phone number or password' });
      }
      query = { phoneNumber: phone };
    }

    const user = await User.findOne(query).select('+password');
    if (!user) {
      return res
        .status(401)
        .json({ success: false, message: 'Invalid email/phone number or password' });
    }

    const match = await bcrypt.compare(String(password), user.password);
    if (!match) {
      return res
        .status(401)
        .json({ success: false, message: 'Invalid email/phone number or password' });
    }

    // Only after the password check, so this can't be used to find out
    // whether an account exists.
    if (user.suspension && user.suspension.active) {
      return res.status(403).json({
        success: false,
        code: 'ACCOUNT_SUSPENDED',
        message: `This account has been suspended${user.suspension.reason ? `: ${user.suspension.reason}` : ''}. Contact SwkHarvest support for help.`,
      });
    }

    return res.json({
      success: true,
      message: 'Login successful',
      user: publicUser(user),
      token: signToken(user),
      expiresIn: TOKEN_LIFETIME,
    });
  } catch (error) {
    console.error('Login failed:', error.message);
    return res
      .status(500)
      .json({ success: false, message: 'Login failed, please try again' });
  }
});

// GET /api/auth/me
// Checks a saved login token (used when the app opens with "keep me logged
// in") and returns the user, like the login response.
router.get('/me', requireAuth, async (req, res) => {
  const user = await User.findById(req.user._id);
  if (!user) return res.status(401).json({ success: false, code: 'AUTH_EXPIRED', message: 'Please log in again' });
  return res.json({ success: true, user: publicUser(user) });
});

// POST /api/auth/forgot-password  { identifier }   (email or phone number)
// Emails a 6-digit code that is valid for 15 minutes. The reply is the same
// whether or not the account exists, so it can't be used to find accounts.
router.post('/forgot-password', async (req, res) => {
  try {
    const generic = {
      success: true,
      message: `If an account matches, a 6-digit code has been sent to its email. It is valid for ${RESET_CODE_MINUTES} minutes.`,
    };
    const user = await findByIdentifier(req.body.identifier, '+passwordReset');
    if (!user) return res.json(generic);

    const last = user.passwordReset && user.passwordReset.requestedAt;
    if (last && Date.now() - new Date(last).getTime() < RESET_RESEND_SECONDS * 1000) {
      return res
        .status(429)
        .json({ success: false, message: `Please wait a minute before asking for another code.` });
    }

    const code = String(crypto.randomInt(0, 1000000)).padStart(6, '0');
    user.passwordReset = {
      codeHash: hashCode(code),
      expiresAt: new Date(Date.now() + RESET_CODE_MINUTES * 60 * 1000),
      attempts: 0,
      requestedAt: new Date(),
    };
    await user.save();

    await sendMail({
      to: user.email,
      subject: 'SwkHarvest password reset code',
      text:
        `Hi ${user.name},\n\nYour SwkHarvest password reset code is: ${code}\n\n` +
        `It is valid for ${RESET_CODE_MINUTES} minutes. If you didn't ask for this, ignore this email - ` +
        `your password stays the same.`,
      html:
        `<p>Hi ${user.name},</p><p>Your SwkHarvest password reset code is:</p>` +
        `<p style="font-size:28px;font-weight:bold;letter-spacing:6px">${code}</p>` +
        `<p>It is valid for ${RESET_CODE_MINUTES} minutes. If you didn't ask for this, ignore this email - ` +
        `your password stays the same.</p>`,
    });

    return res.json({ ...generic, sentTo: maskEmail(user.email) });
  } catch (error) {
    console.error('Forgot password failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not send the code, please try again' });
  }
});

// POST /api/auth/reset-password  { identifier, code, newPassword }
// Sets a new password and signs the user out everywhere (old tokens stop
// working). Returns a fresh login so the app can go straight in.
router.post('/reset-password', async (req, res) => {
  try {
    const code = String(req.body.code || '').trim();
    const newPassword = String(req.body.newPassword || '');
    if (!/^\d{6}$/.test(code)) {
      return res.status(400).json({ success: false, message: 'Enter the 6-digit code from the email' });
    }
    const weakPassword = passwordProblem(newPassword);
    if (weakPassword) {
      return res.status(400).json({ success: false, message: weakPassword });
    }

    const user = await findByIdentifier(req.body.identifier, '+passwordReset +password');
    const reset = user && user.passwordReset;
    const invalid = { success: false, message: 'The code is wrong or has expired. Ask for a new code.' };
    if (!reset || !reset.codeHash || !reset.expiresAt || new Date(reset.expiresAt).getTime() < Date.now()) {
      return res.status(400).json(invalid);
    }
    if (reset.attempts >= RESET_MAX_ATTEMPTS) {
      return res.status(429).json({ success: false, message: 'Too many wrong codes. Ask for a new code.' });
    }
    const ok = crypto.timingSafeEqual(Buffer.from(hashCode(code)), Buffer.from(reset.codeHash));
    if (!ok) {
      user.passwordReset.attempts = (reset.attempts || 0) + 1;
      await user.save();
      return res.status(400).json(invalid);
    }

    const personal = passwordProblem(newPassword, { email: user.email, phone: user.phoneNumber, name: user.name });
    if (personal) {
      return res.status(400).json({ success: false, message: personal });
    }

    user.password = await bcrypt.hash(newPassword, 10);
    user.tokenVersion = (user.tokenVersion || 0) + 1;
    user.passwordReset = { codeHash: '', expiresAt: null, attempts: 0, requestedAt: null };
    user.pushTokens = []; // old devices stop getting pushes too
    await user.save();

    return res.json({
      success: true,
      message: 'Password changed. You are now logged in.',
      user: publicUser(user),
      token: signToken(user),
      expiresIn: TOKEN_LIFETIME,
    });
  } catch (error) {
    console.error('Reset password failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not reset the password, please try again' });
  }
});

// POST /api/auth/phone-reset/check  { phone }
// Says whether a phone number belongs to an account, so the app only spends an
// SMS on numbers that can actually be reset. (Registration already reveals
// whether a number is taken, so this doesn't leak anything new.)
router.post('/phone-reset/check', async (req, res) => {
  try {
    const phone = normalisePhone(req.body.phone);
    if (!phone) {
      return res.status(400).json({ success: false, message: 'Enter a valid Malaysian phone number' });
    }
    if (!getAuth()) {
      return res.status(503).json({ success: false, message: 'SMS password reset is not set up on the server' });
    }
    const exists = await User.exists({ phoneNumber: phone });
    if (!exists) {
      return res.status(404).json({ success: false, message: 'No account uses this phone number' });
    }
    return res.json({ success: true, phone });
  } catch (error) {
    console.error('Phone reset check failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not check the phone number, please try again' });
  }
});

// POST /api/auth/phone-reset  { idToken, newPassword }
// The app verifies the SMS code with Firebase Auth and sends us the resulting
// Firebase ID token. We check it with Firebase Admin, take the verified phone
// number from it and set the new password on the account with that number.
const PHONE_RESET_MAX_AGE_SECONDS = 15 * 60;
router.post('/phone-reset', async (req, res) => {
  try {
    const idToken = String(req.body.idToken || '');
    const newPassword = String(req.body.newPassword || '');
    if (!idToken) {
      return res.status(400).json({ success: false, message: 'Verify your phone number first' });
    }
    const weakPassword = passwordProblem(newPassword);
    if (weakPassword) {
      return res.status(400).json({ success: false, message: weakPassword });
    }
    const auth = getAuth();
    if (!auth) {
      return res.status(503).json({ success: false, message: 'SMS password reset is not set up on the server' });
    }

    let decoded;
    try {
      decoded = await auth.verifyIdToken(idToken);
    } catch (e) {
      return res.status(401).json({ success: false, message: 'Phone verification expired. Ask for a new code.' });
    }
    const signedInAgo = Date.now() / 1000 - (decoded.auth_time || 0);
    const phone = normalisePhone(decoded.phone_number);
    if (!phone || signedInAgo > PHONE_RESET_MAX_AGE_SECONDS) {
      return res.status(401).json({ success: false, message: 'Phone verification expired. Ask for a new code.' });
    }

    const user = await User.findOne({ phoneNumber: phone }).select('+password');
    if (!user) {
      return res.status(404).json({ success: false, message: 'No account uses this phone number' });
    }

    const personal = passwordProblem(newPassword, { email: user.email, phone: user.phoneNumber, name: user.name });
    if (personal) {
      return res.status(400).json({ success: false, message: personal });
    }

    user.password = await bcrypt.hash(newPassword, 10);
    user.tokenVersion = (user.tokenVersion || 0) + 1;
    user.pushTokens = []; // old devices stop getting pushes too
    await user.save();

    return res.json({
      success: true,
      message: 'Password changed. You are now logged in.',
      user: publicUser(user),
      token: signToken(user),
      expiresIn: TOKEN_LIFETIME,
    });
  } catch (error) {
    console.error('Phone reset failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not reset the password, please try again' });
  }
});

// POST /api/auth/check-account  { email, phoneNumber }
// Step 1 of registration: says straight away if the email or phone number
// already has an account, instead of only at the very end.
router.post('/check-account', async (req, res) => {
  try {
    const email = String(req.body.email || '').toLowerCase().trim();
    const phone = normalisePhone(req.body.phoneNumber);
    if (!email || !email.includes('@')) {
      return res.status(400).json({ success: false, message: 'Please enter a valid email address' });
    }
    if (!phone) {
      return res.status(400).json({ success: false, message: 'A valid Malaysian phone number (+60) is required' });
    }
    if (await User.exists({ email })) {
      return res.status(409).json({ success: false, field: 'email', message: 'An account with this email already exists. Sign in instead, or use "Forgot password".' });
    }
    if (await User.exists({ phoneNumber: phone })) {
      return res.status(409).json({ success: false, field: 'phone', message: 'An account with this phone number already exists. Sign in instead, or use "Forgot password".' });
    }
    return res.json({ success: true });
  } catch (error) {
    console.error('Account check failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not check your details, please try again' });
  }
});

// POST /api/auth/check-id  { type: 'ic' | 'ssm', idNumber }
// Checks the number is possible (MyKad date / age / place code, SSM format)
// and not used by another account, so the app can say so before the last
// registration step. /register runs the same checks again.
router.post('/check-id', async (req, res) => {
  try {
    const type = req.body.type === 'ssm' ? 'ssm' : 'ic';
    const id = await checkIdFormatAndDuplicate(type, req.body.idNumber);
    return res.json({ success: true, idNumber: type === 'ic' ? formatIc(id.key) : id.key });
  } catch (error) {
    if (error instanceof IdentityError) {
      return res.status(error.status).json({ success: false, message: error.message });
    }
    console.error('ID check failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not check the number, please try again' });
  }
});

// POST /api/auth/scan-ic
// Runs OCR over the uploaded MyKAD image(s) and returns the detected IC number.
router.post('/scan-ic', async (req, res) => {
  try {
    const { front, back } = req.body;

    const buffers = [dataUrlToBuffer(front), dataUrlToBuffer(back)].filter(
      Boolean
    );

    if (buffers.length === 0) {
      return res
        .status(400)
        .json({ success: false, message: 'No identity card image provided' });
    }

    for (const buffer of buffers) {
      const icNumber = await ocrIcFrom(buffer);
      if (icNumber) {
        return res.json({
          success: true,
          icNumber,
          message: 'IC number detected',
        });
      }
    }

    return res.status(422).json({
      success: false,
      message:
        'Could not read the IC number from the image. Please retake a clearer photo or enter it manually.',
    });
  } catch (error) {
    console.error('IC scan failed:', error.message);
    return res
      .status(500)
      .json({ success: false, message: 'IC scan failed, please try again' });
  }
});

// POST /api/auth/verify-ssm
// OCRs an uploaded SSM registration certificate, pulls the registration
// number(s) off it, and (if `expected` is given) checks they match what the
// user typed. This confirms the user holds a certificate bearing that number;
// it is not a live lookup against the SSM registry.
router.post('/verify-ssm', async (req, res) => {
  try {
    const { certificate, expected } = req.body;

    const buffer = dataUrlToBuffer(certificate);
    if (!buffer) {
      return res
        .status(400)
        .json({ success: false, message: 'No certificate image provided' });
    }

    const wanted = expected ? String(expected).trim() : null;

    // When we know the number to look for, keep trying processed variants of
    // the image until that number turns up (not just any SSM-shaped token).
    const candidates = await ocrSsmFrom(buffer, wanted);

    if (wanted) {
      const match = candidates.some((c) => regsMatch(c, wanted));
      if (!match && candidates.length === 0) {
        return res.status(422).json({
          success: false,
          message:
            'Could not read a registration number from the certificate. Please upload a clearer scan.',
        });
      }
      return res.json({
        success: true,
        match,
        detected: match ? expected : candidates[0] || null,
        candidates,
        message: match
          ? 'The number on the certificate matches.'
          : 'The certificate does not contain the number you entered.',
      });
    }

    if (candidates.length === 0) {
      return res.status(422).json({
        success: false,
        message:
          'Could not read a registration number from the certificate. Please upload a clearer scan.',
      });
    }

    return res.json({
      success: true,
      match: null,
      detected: candidates[0],
      candidates,
      message: 'Registration number detected on the certificate.',
    });
  } catch (error) {
    console.error('SSM verify failed:', error.message);
    return res
      .status(500)
      .json({ success: false, message: 'Certificate check failed, please try again' });
  }
});

module.exports = router;
// Used by the Profile rescan (userRoutes) and admin review (adminRoutes).
module.exports.checkIdentity = checkIdentity;
module.exports.extractIcNumbers = extractIcNumbers;
module.exports.digitDifference = digitDifference;
module.exports.IdentityError = IdentityError;
