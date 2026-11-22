// MyKad (Malaysian IC) number checks: YYMMDD-PB-###G
//
// MyKad has no check digit, so we check what CAN be checked:
//   - YYMMDD is a real date of birth, not in the future
//   - the holder is at least MIN_AGE years old
//   - PB (place of birth, digits 7-8) is a code JPN actually issues
//   - G (last digit): odd = male, even = female

const MIN_AGE = 18;

const range = (from, to) => Array.from({ length: to - from + 1 }, (_, i) => from + i);

// Place-of-birth codes issued by JPN (Jabatan Pendaftaran Negara):
//   01-16  Malaysian states / federal territories (13 = Sarawak)
//   21-59  also states, numbers added later (Sarawak: 28, 29)
//   60-68, 71-72, 74-79, 83-93  born outside Malaysia (by country / region)
//   82     state unknown
//   98-99  stateless / nationality not stated
const VALID_PLACE_CODES = new Set([
  ...range(1, 16),
  ...range(21, 59),
  ...range(60, 68),
  71,
  72,
  ...range(74, 79),
  ...range(82, 93),
  98,
  99,
]);

const SARAWAK_CODES = new Set([13, 28, 29]);

const digitsOf = (value) => String(value || '').replace(/\D/g, '');

const formatIc = (digits) => `${digits.slice(0, 6)}-${digits.slice(6, 8)}-${digits.slice(8)}`;

// Returns { ok: true, digits, formatted, birthDate, age, gender, placeCode,
// bornInSarawak } or { ok: false, reason }.
const parseIc = (value, now = new Date()) => {
  const digits = digitsOf(value);
  if (digits.length !== 12) {
    return { ok: false, reason: 'A MyKad number has 12 digits, e.g. 950212-13-5819.' };
  }

  const yy = Number(digits.slice(0, 2));
  const mm = Number(digits.slice(2, 4));
  const dd = Number(digits.slice(4, 6));
  const placeCode = Number(digits.slice(6, 8));

  // Born in 20YY unless that would be in the future, then 19YY.
  const makeDate = (year) => new Date(Date.UTC(year, mm - 1, dd));
  let birthDate = makeDate(2000 + yy);
  if (birthDate > now) birthDate = makeDate(1900 + yy);

  const realDate =
    mm >= 1 &&
    mm <= 12 &&
    birthDate.getUTCMonth() === mm - 1 &&
    birthDate.getUTCDate() === dd;
  if (!realDate) {
    return {
      ok: false,
      reason: `The first 6 digits of a MyKad are the date of birth (YYMMDD). "${digits.slice(0, 6)}" is not a real date.`,
    };
  }

  let age = now.getUTCFullYear() - birthDate.getUTCFullYear();
  const hadBirthday =
    now.getUTCMonth() > birthDate.getUTCMonth() ||
    (now.getUTCMonth() === birthDate.getUTCMonth() && now.getUTCDate() >= birthDate.getUTCDate());
  if (!hadBirthday) age -= 1;
  if (age < MIN_AGE) {
    return { ok: false, reason: `You must be ${MIN_AGE} or older to register.` };
  }

  if (!VALID_PLACE_CODES.has(placeCode)) {
    return {
      ok: false,
      reason: `Digits 7-8 of a MyKad are the place-of-birth code. "${digits.slice(6, 8)}" is not a valid code.`,
    };
  }

  return {
    ok: true,
    digits,
    formatted: formatIc(digits),
    birthDate,
    age,
    gender: Number(digits[11]) % 2 === 1 ? 'male' : 'female',
    placeCode,
    bornInSarawak: SARAWAK_CODES.has(placeCode),
  };
};

module.exports = { parseIc, formatIc, digitsOf, MIN_AGE };
