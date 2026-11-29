// What an admin may do to an account. Pure functions (no database), so the
// rules can be unit tested; routes/adminRoutes.js applies them.
const { normalisePhone } = require('./phone');

const fail = (status, code, message) => ({ ok: false, status, code, message });
const OK = { ok: true };

const attemptOf = (user) => Number(user && user.verificationAttempt) || 0;

// An approve / reject is only allowed on a submission that is still waiting
// ('pending'), and only once:
//   verified    locked - an approved verification can't be changed again
//   rejected    already decided - the user has to resubmit first
//   unverified  nothing submitted to review
// `attempt` (optional) is the submission the admin was looking at; if the
// user has resubmitted since, the decision is refused so it can't land on
// documents the admin never saw.
const checkDecision = (user, attempt) => {
  const status = (user && user.verificationStatus) || 'unverified';
  if (status === 'verified') {
    return fail(409, 'VERIFICATION_LOCKED', 'This account is already verified. An approved verification is locked and cannot be changed.');
  }
  if (status === 'rejected') {
    return fail(409, 'ALREADY_DECIDED', 'This submission was already rejected. The user has to resubmit corrected documents before it can be reviewed again.');
  }
  if (status !== 'pending') {
    return fail(409, 'NOTHING_TO_REVIEW', 'This account has no documents waiting for review.');
  }
  if (attempt !== undefined && attempt !== null && attempt !== '' && Number(attempt) !== attemptOf(user)) {
    return fail(409, 'STALE_SUBMISSION', 'The user has resubmitted their documents since you opened this. Reload and review the new submission.');
  }
  return OK;
};

// Mongo filter that only matches while the same submission is still pending,
// so two admins (or a double tap) can't both decide it.
const pendingFilter = (user) => {
  const attempt = attemptOf(user);
  return {
    _id: user._id,
    verificationStatus: 'pending',
    verificationAttempt: attempt === 0 ? { $in: [0, null] } : attempt,
  };
};

// Edit / suspend / delete: never your own account (no locking yourself out)
// and never another admin (admins are managed with scripts/make-admin.js).
const checkAccountAction = (admin, target, what) => {
  if (!target) return fail(404, 'NOT_FOUND', 'Account not found');
  if (String(target._id) === String(admin._id)) {
    return fail(403, 'SELF_ACTION', `You cannot ${what} your own account`);
  }
  if (target.isAdmin === true) {
    return fail(403, 'TARGET_IS_ADMIN', `You cannot ${what} another admin's account`);
  }
  return OK;
};

// Fields an admin may edit. Verification fields (status, IC / SSM number,
// documents), admin rights, passwords and ratings are never editable here.
const EDITABLE = ['name', 'phoneNumber', 'division', 'role', 'entityName'];
// Not fields of the target: the reason for the audit log, and the keys
// requireAuth fills in with the logged-in admin's own email / name.
const IGNORED = ['reason', 'email', 'buyerEmail', 'farmerEmail', 'buyerName', 'farmerName'];

// Works out the changes for an edit. Returns { ok, set, changes } or a
// failure. Phone uniqueness is checked by the route (needs the database).
const buildEdit = (target, body) => {
  const input = body && typeof body === 'object' ? body : {};
  const unknown = Object.keys(input).filter((k) => !EDITABLE.includes(k) && !IGNORED.includes(k));
  if (unknown.length) {
    return fail(400, 'NOT_EDITABLE', `These fields cannot be edited by an admin: ${unknown.join(', ')}`);
  }
  const set = {};
  if (input.name !== undefined) {
    const name = String(input.name).replace(/\s+/g, ' ').trim();
    if (name.length < 2 || name.length > 60) return fail(400, 'INVALID', 'Name must be 2 to 60 characters');
    set.name = name;
  }
  if (input.phoneNumber !== undefined) {
    const raw = String(input.phoneNumber).trim();
    const phone = raw === '' ? '' : normalisePhone(raw);
    if (phone === null) {
      return fail(400, 'INVALID', 'Enter a valid Malaysian phone number, e.g. +60123456789');
    }
    set.phoneNumber = phone;
  }
  if (input.division !== undefined) {
    set.division = String(input.division).replace(/ Division$/i, '').trim().slice(0, 60);
  }
  if (input.role !== undefined) {
    if (!['farmer', 'partner'].includes(input.role)) return fail(400, 'INVALID', "Role must be 'farmer' or 'partner'");
    set.role = input.role;
  }
  if (input.entityName !== undefined) {
    if (target.accountType !== 'business') return fail(400, 'INVALID', 'Only business accounts have a business name');
    const entityName = String(input.entityName).replace(/\s+/g, ' ').trim();
    if (entityName.length < 2 || entityName.length > 120) return fail(400, 'INVALID', 'Business name must be 2 to 120 characters');
    set.entityName = entityName;
  }
  const changes = Object.entries(set)
    .filter(([field, to]) => (target[field] ?? '') !== to)
    .map(([field, to]) => ({ field, from: target[field] ?? '', to }));
  if (!changes.length) return fail(400, 'NO_CHANGES', 'Nothing was changed');
  return { ok: true, set: Object.fromEntries(changes.map((c) => [c.field, c.to])), changes };
};

module.exports = { checkDecision, pendingFilter, checkAccountAction, buildEdit, attemptOf, EDITABLE };
