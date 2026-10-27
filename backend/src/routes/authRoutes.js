const express = require('express');
const bcrypt = require('bcryptjs');

const User = require('../models/User');
const { readText } = require('../utils/ocr');

const router = express.Router();

// Matches a Malaysian IC number, e.g. 950212-13-5819
const IC_PATTERN = /(\d{6})[-\s]?(\d{2})[-\s]?(\d{4})/;

// Character sets Tesseract is allowed to emit, to cut noise on poor photos
const IC_WHITELIST = '0123456789- ';
const SSM_WHITELIST = '0123456789-() ABCDEFGHIJKLMNOPQRSTUVWXYZ';

// Pull an IC number out of an OCR text blob (as a 0/1-length array)
const extractIcNumbers = (text) => {
  const m = String(text || '').match(IC_PATTERN);
  return m ? [`${m[1]}-${m[2]}-${m[3]}`] : [];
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
    return Buffer.from(base64, 'base64');
  } catch (_) {
    return null;
  }
};

// Accept "+60 12-345 6789", "0123456789", etc. and return +60XXXXXXXXX,
// or null if it isn't a valid Malaysian number (8-10 digits after +60).
const normalisePhone = (value) => {
  const digits = String(value || '')
    .replace(/\D/g, '')
    .replace(/^60/, '')
    .replace(/^0+/, '');
  return /^[1-9]\d{7,9}$/.test(digits) ? `+60${digits}` : null;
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
      verificationType,
      idNumber,
      entityName,
      division,
      identityCardFront,
      identityCardBack,
      businessCertificate,
      verified,
    } = req.body;

    if (!name || !email || !password) {
      return res
        .status(400)
        .json({ success: false, message: 'Name, email and password are required' });
    }

    if (String(password).length < 6) {
      return res
        .status(400)
        .json({ success: false, message: 'Password must be at least 6 characters' });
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

    const hashedPassword = await bcrypt.hash(String(password), 10);

    const user = await User.create({
      name: String(name).trim(),
      email: normalisedEmail,
      phoneNumber: normalisedPhone,
      password: hashedPassword,
      accountType: accountType === 'business' ? 'business' : 'personal',
      role: role === 'partner' ? 'partner' : 'farmer',
      verificationType: verificationType === 'ssm' ? 'ssm' : 'ic',
      idNumber: String(idNumber).trim(),
      entityName: entityName ? String(entityName).trim() : '',
      division: division ? String(division).trim() : '',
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
      verified:
        Boolean(verified) ||
        Boolean(
          identityCardFront &&
            identityCardFront.data &&
            identityCardBack &&
            identityCardBack.data
        ),
    });

    return res.status(201).json({
      success: true,
      message: 'Registration successful',
      user: publicUser(user),
    });
  } catch (error) {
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

    return res.json({
      success: true,
      message: 'Login successful',
      user: publicUser(user),
    });
  } catch (error) {
    console.error('Login failed:', error.message);
    return res
      .status(500)
      .json({ success: false, message: 'Login failed, please try again' });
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
      const { hits } = await readText(buffer, extractIcNumbers, {
        whitelist: IC_WHITELIST,
      });
      if (hits.length > 0) {
        return res.json({
          success: true,
          icNumber: hits[0],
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
    const { text } = await readText(
      buffer,
      (t) => {
        const nums = extractSsmNumbers(t);
        return wanted ? nums.filter((n) => regsMatch(n, wanted)) : nums;
      },
      { whitelist: SSM_WHITELIST }
    );

    const candidates = extractSsmNumbers(text);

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
