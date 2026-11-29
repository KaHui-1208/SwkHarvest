// Admin account management rules (routes/adminRoutes.js). Run: npm test
const test = require('node:test');
const assert = require('node:assert');

const { checkDecision, pendingFilter, checkAccountAction, buildEdit } = require('../src/utils/adminRules');

const user = (extra = {}) => ({ _id: 'u1', verificationStatus: 'pending', verificationAttempt: 2, accountType: 'personal', name: 'Ali', ...extra });

test('a pending submission can be decided', () => {
  assert.strictEqual(checkDecision(user()).ok, true);
  assert.strictEqual(checkDecision(user(), 2).ok, true);
  assert.strictEqual(checkDecision(user(), '2').ok, true);
});

test('an approved verification is locked', () => {
  const r = checkDecision(user({ verificationStatus: 'verified' }));
  assert.strictEqual(r.ok, false);
  assert.strictEqual(r.code, 'VERIFICATION_LOCKED');
  assert.strictEqual(r.status, 409);
});

test('a rejected submission cannot be rejected or approved again until the user resubmits', () => {
  const r = checkDecision(user({ verificationStatus: 'rejected' }));
  assert.strictEqual(r.code, 'ALREADY_DECIDED');
  // After a resubmission it is pending again with a new number: allowed.
  assert.strictEqual(checkDecision(user({ verificationStatus: 'pending', verificationAttempt: 3 }), 3).ok, true);
});

test('nothing to review on an unverified account', () => {
  assert.strictEqual(checkDecision(user({ verificationStatus: 'unverified' })).code, 'NOTHING_TO_REVIEW');
  assert.strictEqual(checkDecision(user({ verificationStatus: undefined })).code, 'NOTHING_TO_REVIEW');
});

test('a decision for an older submission is refused', () => {
  assert.strictEqual(checkDecision(user(), 1).code, 'STALE_SUBMISSION');
});

test('the update only matches the same pending submission', () => {
  assert.deepStrictEqual(pendingFilter(user()), { _id: 'u1', verificationStatus: 'pending', verificationAttempt: 2 });
  // Older accounts have no counter stored yet.
  assert.deepStrictEqual(pendingFilter(user({ verificationAttempt: undefined })).verificationAttempt, { $in: [0, null] });
});

test('admins cannot edit, suspend or delete themselves or other admins', () => {
  const admin = { _id: 'a1', isAdmin: true };
  assert.strictEqual(checkAccountAction(admin, { _id: 'a1', isAdmin: true }, 'delete').code, 'SELF_ACTION');
  assert.strictEqual(checkAccountAction(admin, { _id: 'a2', isAdmin: true }, 'suspend').code, 'TARGET_IS_ADMIN');
  assert.strictEqual(checkAccountAction(admin, null, 'edit').status, 404);
  assert.strictEqual(checkAccountAction(admin, { _id: 'u1' }, 'edit').ok, true);
});

test('edits: only profile fields; verification fields are refused', () => {
  for (const field of ['verificationStatus', 'verified', 'idNumber', 'isAdmin', 'password', 'rating']) {
    const r = buildEdit(user(), { [field]: 'x' });
    assert.strictEqual(r.code, 'NOT_EDITABLE', field);
  }
  // Keys requireAuth fills in with the admin's own email are ignored.
  const r = buildEdit(user(), { name: 'Ali Bin Abu', email: 'admin@x.my', buyerName: 'Admin', reason: 'typo' });
  assert.strictEqual(r.ok, true);
  assert.deepStrictEqual(r.changes, [{ field: 'name', from: 'Ali', to: 'Ali Bin Abu' }]);
});

test('edits are validated', () => {
  assert.strictEqual(buildEdit(user(), { name: 'A' }).ok, false);
  assert.strictEqual(buildEdit(user(), { phoneNumber: '12' }).ok, false);
  assert.strictEqual(buildEdit(user(), { phoneNumber: '012-345 6789' }).set.phoneNumber, '+60123456789');
  assert.strictEqual(buildEdit(user(), { role: 'admin' }).ok, false);
  assert.strictEqual(buildEdit(user(), { entityName: 'Kebun Sdn Bhd' }).ok, false); // personal account
  assert.strictEqual(buildEdit(user({ accountType: 'business', entityName: '' }), { entityName: 'Kebun Sdn Bhd' }).ok, true);
  assert.strictEqual(buildEdit(user(), { name: 'Ali' }).code, 'NO_CHANGES');
});
