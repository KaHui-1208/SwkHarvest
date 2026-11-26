// Password rules for new passwords (register and both password resets).
// The app checks the same rules (lib/widgets/password_strength.dart) and shows
// the same messages, so one set of translations covers both.
//
//   - 8 to 72 characters (bcrypt only uses the first 72 bytes)
//   - an uppercase letter, a lowercase letter, a number and a symbol
//   - no spaces
//   - not a common password, and not containing the user's email name or
//     phone number
// Existing accounts with older, weaker passwords can still log in.

const MIN_LENGTH = 8;
const MAX_BYTES = 72;

// Common passwords that still pass the character rules once people add
// "!" or "1" (compared without case and without trailing digits/symbols).
const COMMON = new Set([
  'password', 'passw0rd', 'p@ssword', 'p@ssw0rd', 'qwerty', 'qwertyuiop', 'asdfgh',
  'abc', 'abcd', 'abcdef', 'iloveyou', 'welcome', 'admin', 'letmein', 'monkey',
  'dragon', 'sunshine', 'princess', 'football', 'baseball', 'master', 'superman',
  'malaysia', 'sarawak', 'kuching', 'swkharvest', 'harvest', 'farmer', 'changeme',
]);

const stripEnd = (s) => s.toLowerCase().replace(/[^a-z@]+$/g, '').replace(/[0-9!@#$%^&*._-]+$/g, '');

const isCommon = (password) => {
  const p = password.toLowerCase();
  if (/^(.)\1+$/.test(p)) return true; // aaaaaaaa
  if ('0123456789'.includes(p) || '01234567890123456789'.includes(p)) return true;
  return COMMON.has(stripEnd(p)) || COMMON.has(p);
};

const containsPersonalInfo = (password, { email, phone, name } = {}) => {
  const p = password.toLowerCase();
  const emailName = String(email || '').toLowerCase().split('@')[0].replace(/[^a-z0-9]/g, '');
  if (emailName.length >= 4 && p.replace(/[^a-z0-9]/g, '').includes(emailName)) return true;
  // Phone: the last 7 digits (e.g. 1234567 from +60121234567).
  const digits = String(phone || '').replace(/\D/g, '');
  if (digits.length >= 7 && p.replace(/\D/g, '').includes(digits.slice(-7))) return true;
  const firstName = String(name || '').toLowerCase().trim().split(/\s+/)[0].replace(/[^a-z]/g, '');
  if (firstName.length >= 4 && p.includes(firstName)) return true;
  return false;
};

/// The first rule the password breaks, as a message for the user, or null
/// when it is fine. [who] (email / phone / name) enables the personal check.
const passwordProblem = (value, who) => {
  const password = String(value || '');
  if (password.length < MIN_LENGTH) return 'Password must be at least 8 characters.';
  if (Buffer.byteLength(password, 'utf8') > MAX_BYTES) return 'Password is too long (maximum 72 characters).';
  if (/\s/.test(password)) return 'Password must not contain spaces.';
  if (!/[A-Z]/.test(password) || !/[a-z]/.test(password) || !/[0-9]/.test(password) || !/[^A-Za-z0-9\s]/.test(password)) {
    return 'Password needs an uppercase letter, a lowercase letter, a number and a symbol.';
  }
  if (isCommon(password)) return 'This password is too common. Choose a less predictable one.';
  if (who && containsPersonalInfo(password, who)) return 'Password must not contain your name, email name or phone number.';
  return null;
};

module.exports = { passwordProblem };
