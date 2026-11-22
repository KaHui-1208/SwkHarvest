// Unit tests for MyKad / SSM number checks (requirements Part D 5.2).
// Run: npm test
const test = require('node:test');
const assert = require('node:assert');

const { parseIc } = require('../src/utils/mykad');
const { checkSsm, ssmKey } = require('../src/utils/ssm');

const NOW = new Date('2026-11-22T00:00:00Z');

test('valid MyKad, with or without dashes', () => {
  for (const v of ['950212-13-5819', '950212135819', ' 950212 13 5819 ']) {
    const r = parseIc(v, NOW);
    assert.ok(r.ok, v);
    assert.strictEqual(r.formatted, '950212-13-5819');
    assert.strictEqual(r.age, 31);
    assert.strictEqual(r.gender, 'male'); // last digit 9 = odd
    assert.ok(r.bornInSarawak); // place code 13
  }
});

test('even last digit = female; 28 is a Sarawak code', () => {
  const r = parseIc('950212-28-5818', NOW);
  assert.ok(r.ok);
  assert.strictEqual(r.gender, 'female');
  assert.ok(r.bornInSarawak);
});

test('impossible date of birth is rejected', () => {
  assert.match(parseIc('990230-13-1234', NOW).reason, /not a real date/); // 30 Feb
  assert.match(parseIc('991340-13-1234', NOW).reason, /not a real date/); // month 13
});

test('under 18 is rejected, 18th birthday today is accepted', () => {
  assert.match(parseIc('100101-13-1234', NOW).reason, /18 or older/);
  assert.match(parseIc('081123-13-1234', NOW).reason, /18 or older/); // 18 tomorrow
  assert.ok(parseIc('081122-13-1234', NOW).ok); // 18 today
});

test('invalid place-of-birth codes are rejected', () => {
  for (const code of ['00', '17', '20', '69', '70', '73', '80', '81', '94', '97']) {
    assert.match(parseIc(`950212-${code}-5819`, NOW).reason, /place-of-birth/, code);
  }
});

test('wrong length is rejected', () => {
  assert.strictEqual(parseIc('95021213581', NOW).ok, false);
  assert.strictEqual(parseIc('', NOW).ok, false);
});

test('valid SSM numbers, new and old format', () => {
  assert.deepStrictEqual(
    [checkSsm('202201048821', NOW).ok, checkSsm('202201048821', NOW).entityType],
    [true, 'Local company']
  );
  assert.strictEqual(checkSsm('2022 03 048821', NOW).entityType, 'Business');
  assert.strictEqual(checkSsm('002567631-M', NOW).normalized, '002567631-M');
  assert.strictEqual(checkSsm('SA0123456-X', NOW).normalized, 'SA0123456-X');
});

test('invalid SSM numbers are rejected', () => {
  assert.match(checkSsm('202207048821', NOW).reason, /entity type/); // type 07
  assert.match(checkSsm('203001048821', NOW).reason, /year/); // future year
  assert.strictEqual(checkSsm('12345', NOW).ok, false);
  assert.strictEqual(checkSsm('', NOW).ok, false);
});

test('SSM numbers with and without leading zeros are the same account', () => {
  assert.strictEqual(ssmKey('002567631-M'), ssmKey('2567631M'));
});

// ---- 5.4 document checks ------------------------------------------------
const { nameMatches, hasMykadWords, hasSsmWords } = require('../src/utils/documentCheck');

const MYKAD_OCR = `KAD PENGENALAN MALAYSIA
IDENTITY CARD
950212-13-5819
MUHAMMAD AIMAN BIN ABDULLAH
NO 12 JALAN SATOK
93400 KUCHING SARAWAK
WARGANEGARA  LELAKI  MyKad`;

test('MyKad words: real card text passes, random text fails', () => {
  assert.ok(hasMykadWords(MYKAD_OCR));
  assert.ok(hasMykadWords('KADPENGENALAN  MALAYS1A MyKad')); // spaces / one bad word
  assert.strictEqual(hasMykadWords('INVOICE TOTAL RM 25.00 THANK YOU'), false);
});

test('name match ignores case, BIN / BINTI / ANAK and one OCR typo', () => {
  assert.ok(nameMatches('Muhammad Aiman bin Abdullah', MYKAD_OCR));
  assert.ok(nameMatches('muhammad aiman abdullah', MYKAD_OCR));
  assert.ok(nameMatches('Muhamad Aiman Abdullah', MYKAD_OCR)); // one letter off
  assert.ok(nameMatches('Jimbun anak Tawai', 'JIMBUN AK TAWAI\nKUCHING'));
  assert.ok(nameMatches('Ravi a/l Kumar', 'RAVI A/L KUMAR'));
});

test('a different name does not match', () => {
  assert.strictEqual(nameMatches('Tan Mei Ling', MYKAD_OCR), false);
  assert.strictEqual(nameMatches('Muhammad Hafiz bin Osman', MYKAD_OCR), false);
  assert.strictEqual(nameMatches('', MYKAD_OCR), false);
});

test('SSM certificate words and business name', () => {
  const cert = 'SURUHANJAYA SYARIKAT MALAYSIA\nCOMPANIES COMMISSION OF MALAYSIA\nSERIAN HIGHLANDS PEPPER FARM SDN. BHD.\n202201048821 (1458821-X)';
  assert.ok(hasSsmWords(cert));
  assert.ok(nameMatches('Serian Highlands Pepper Farm Sdn Bhd', cert));
  assert.ok(nameMatches('Serian Highlands Pepper Farm', cert));
  assert.strictEqual(hasSsmWords('KAD PENGENALAN MALAYSIA'), false);
  assert.strictEqual(nameMatches('Kuching Grocers', cert), false);
});
