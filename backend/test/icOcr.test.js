const test = require('node:test');
const assert = require('node:assert');

const { extractIcNumbers, digitDifference } = require('../src/routes/authRoutes');

test('reads a normal MyKad number, with or without dashes', () => {
  assert.deepStrictEqual(extractIcNumbers('KAD PENGENALAN 950212-13-5819 ALI BIN ABU'), ['950212-13-5819']);
  assert.deepStrictEqual(extractIcNumbers('950212 13 5819'), ['950212-13-5819']);
  assert.deepStrictEqual(extractIcNumbers('950212135819'), ['950212-13-5819']);
});

test('skips OCR misreads that cannot be a real MyKad number', () => {
  // month 13 (951312...) and place code 00 are impossible
  assert.deepStrictEqual(extractIcNumbers('951312-13-5819'), []);
  assert.deepStrictEqual(extractIcNumbers('950212-00-5819'), []);
  // A misread first, the real number later in the same text: the real one is kept
  assert.deepStrictEqual(extractIcNumbers('951312-13-5819 ... 950212-13-5819'), ['950212-13-5819']);
});

test('ignores longer digit runs such as the chip / serial number on the back', () => {
  assert.deepStrictEqual(extractIcNumbers('S/N 0123950212135819 77'), []);
});

test('returns every possible number, once', () => {
  assert.deepStrictEqual(extractIcNumbers('950212-13-5819 950212-13-5819 880101-13-1234'), ['950212-13-5819', '880101-13-1234']);
});

test('counts how many digits differ (one digit = probably an OCR misread)', () => {
  assert.strictEqual(digitDifference('950212135819', '950212135819'), 0);
  assert.strictEqual(digitDifference('950212135819', '950212135810'), 1);
  assert.strictEqual(digitDifference('950212135819', '880101131234'), 9);
});
