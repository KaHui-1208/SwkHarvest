const crypto = require('crypto');

// Keyed hashes for identity numbers and uploaded documents.
//
// The full MyKad number is never stored. Instead we keep
//   idHash = HMAC-SHA256(ID_HASH_SECRET, "ic:950212135819")
// with a unique index, so the same IC (or SSM number) can't register a
// second account, plus the last 4 digits for display.
//
// ID_HASH_SECRET lives in backend/.env. Changing it means existing hashes no
// longer match new ones, so duplicate detection would stop working for
// accounts made before the change.
let warned = false;
const secret = () => {
  const s = process.env.ID_HASH_SECRET || process.env.JWT_SECRET;
  if (!process.env.ID_HASH_SECRET && !warned) {
    console.warn('ID_HASH_SECRET is not set in backend/.env - using JWT_SECRET for ID hashes');
    warned = true;
  }
  if (!s) throw new Error('ID_HASH_SECRET (or JWT_SECRET) must be set in backend/.env');
  return s;
};

// type: 'ic' or 'ssm'; key: the normalised number (digits for IC, ssmKey for SSM)
const hashId = (type, key) =>
  crypto.createHmac('sha256', secret()).update(`${type}:${key}`).digest('hex');

// SHA-256 of an uploaded image's bytes, to spot the same photo being reused.
const hashImage = (buffer) => crypto.createHash('sha256').update(buffer).digest('hex');

module.exports = { hashId, hashImage };
