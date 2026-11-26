const test = require('node:test');
const assert = require('node:assert');
const { passwordProblem } = require('../src/utils/passwordPolicy');

test('accepts a strong password', () => {
  assert.strictEqual(passwordProblem('Durian#Sibu2026'), null);
  assert.strictEqual(passwordProblem('k7$Lq!mZ'), null);
});

test('rejects short, simple, spaced or too long passwords', () => {
  assert.match(passwordProblem('Ab1!'), /at least 8/);
  assert.match(passwordProblem('abcdefgh'), /uppercase/);
  assert.match(passwordProblem('ABCDEFG1!'), /uppercase/);
  assert.match(passwordProblem('Abcdefgh!'), /uppercase/);
  assert.match(passwordProblem('Abcdefg1'), /uppercase/);
  assert.match(passwordProblem('Abc def1!'), /spaces/);
  assert.match(passwordProblem('Aa1!' + 'x'.repeat(70)), /too long/);
  assert.strictEqual(passwordProblem(''), 'Password must be at least 8 characters.');
});

test('rejects common passwords', () => {
  assert.match(passwordProblem('Password1!'), /too common/);
  assert.match(passwordProblem('P@ssw0rd123'), /too common/);
  assert.match(passwordProblem('Sarawak2026!'), /too common/);
});

test('rejects personal info only when the user is known', () => {
  const who = { email: 'alice.tan@mail.com', phone: '+60121234567', name: 'Alice Tan' };
  assert.match(passwordProblem('Alicetan#99', who), /email name/);
  assert.match(passwordProblem('Xy!1234567q', who), /phone/);
  assert.match(passwordProblem('Alice#Farm9', who), /name/);
  assert.strictEqual(passwordProblem('Alicetan#99'), null);
  assert.strictEqual(passwordProblem('Durian#Sibu2026', who), null);
});
