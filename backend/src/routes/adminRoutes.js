const express = require('express');

const User = require('../models/User');
const Listing = require('../models/Listing');
const Request = require('../models/Request');
const Order = require('../models/Order');
const Notification = require('../models/Notification');
const AdminAuditLog = require('../models/AdminAuditLog');
const { notify } = require('../utils/notify');
const { recordAudit } = require('../utils/audit');
const { propagateName } = require('../utils/userName');
const { checkDecision, pendingFilter, checkAccountAction, buildEdit, attemptOf } = require('../utils/adminRules');
const { CANCELLED } = require('../utils/orderCancel');

// Admin review of identity documents (requirements Part D 5.5) and account
// management (view, edit, suspend, delete). Every change an admin makes is
// written to the audit log (models/AdminAuditLog.js).
// Mounted at /api/admin behind requireAuth + requireAdmin (server.js).
const router = express.Router();

const STATUSES = ['pending', 'rejected', 'verified', 'unverified'];

// Who made a verification decision, as shown in the app. Admin decisions are
// stored with the admin's email (kept on the server as a record), but the
// email itself is never sent to the app.
const byLabel = (by) => {
  const v = String(by || '');
  if (v === 'ocr') return 'Automatic (MyKAD scan)';
  if (v === 'face' || v === 'ocr+face') return 'Automatic (face check)';
  if (v === 'user') return 'User (rescan)';
  if (v === 'legacy') return 'Before automatic checks';
  return v ? 'Admin' : '';
};

const summary = (u) => ({
  id: u._id,
  name: u.name,
  email: u.email,
  phoneNumber: u.phoneNumber || '',
  accountType: u.accountType,
  verificationType: u.verificationType,
  idNumber: u.idNumber,
  entityName: u.entityName || '',
  division: u.division || '',
  verificationStatus: u.verificationStatus || (u.verified ? 'verified' : 'unverified'),
  verificationNote: u.verificationNote || '',
  verifiedBy: byLabel(u.verifiedBy),
  verifiedAt: u.verifiedAt,
  // The submission number an approve / reject must be sent with.
  verificationAttempt: attemptOf(u),
  // What the admin can still do with the verification (the app hides the
  // buttons otherwise; the server enforces it either way).
  canDecide: (u.verificationStatus || 'unverified') === 'pending' && !(u.faceVerification && u.faceVerification.status === 'checking'),
  verificationLocked: (u.verificationStatus || '') === 'verified',
  role: u.role,
  isAdmin: u.isAdmin === true,
  suspended: Boolean(u.suspension && u.suspension.active),
  suspension: u.suspension && u.suspension.active
    ? { reason: u.suspension.reason || '', at: u.suspension.at }
    : null,
  // Live selfie check (Personal accounts): distance <= 0.5 is a clear match.
  faceVerification: {
    status: (u.faceVerification && u.faceVerification.status) || 'none',
    note: (u.faceVerification && u.faceVerification.note) || '',
    distance: u.faceVerification ? u.faceVerification.distance : null,
    livenessPassed: Boolean(u.faceVerification && u.faceVerification.livenessPassed),
    checkedAt: u.faceVerification ? u.faceVerification.checkedAt : null,
  },
  // "Ask an admin for help": the user's note (camera problems etc.).
  helpRequest: u.adminHelp && u.adminHelp.at && Number(u.adminHelp.attempt) === attemptOf(u)
    ? { note: u.adminHelp.note || '', at: u.adminHelp.at }
    : null,
  createdAt: u.createdAt,
  updatedAt: u.updatedAt,
});

// GET /api/admin/verifications?status=pending
// Accounts with that status (default 'pending'), oldest first so the queue
// is worked through in order. No images here (they are large).
router.get('/verifications', async (req, res) => {
  try {
    const status = STATUSES.includes(req.query.status) ? req.query.status : 'pending';
    const users = await User.find({ verificationStatus: status })
      .select('-identityCardFront -identityCardBack -businessCertificate -profilePhoto -addresses')
      .sort({ updatedAt: 1 })
      .limit(200);
    const counts = {};
    for (const s of STATUSES) counts[s] = await User.countDocuments({ verificationStatus: s });
    return res.json({ success: true, status, counts, users: users.map(summary) });
  } catch (error) {
    console.error('Admin list failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not load the list, please try again' });
  }
});

// GET /api/admin/verifications/:id  -> the account with its card images and history
router.get('/verifications/:id', async (req, res) => {
  try {
    const user = await User.findById(req.params.id).select('+verificationHistory +faceSelfie +faceSideA +faceSideB');
    if (!user) return res.status(404).json({ success: false, message: 'Account not found' });
    return res.json({
      success: true,
      user: {
        ...summary(user),
        identityCardFront: user.identityCardFront?.data || '',
        identityCardBack: user.identityCardBack?.data || '',
        businessCertificate: user.businessCertificate?.data || '',
        // Kept only until a decision is made (then deleted).
        faceSelfie: user.faceSelfie || '',
        faceSideA: user.faceSideA || '',
        faceSideB: user.faceSideB || '',
        history: (user.verificationHistory || []).map((h) => ({ status: h.status, note: h.note, at: h.at, by: byLabel(h.by) })),
      },
    });
  } catch (error) {
    console.error('Admin detail failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not load the account, please try again' });
  }
});

// Approves / rejects one pending submission. Refused (409) when the
// verification is already approved (locked), already rejected (the user has
// to resubmit first), or the user resubmitted after the admin opened it.
// The update only matches while that same submission is still pending, so a
// double tap or two admins at once can't decide it twice.
const decide = async (req, res, status) => {
  try {
    const reason = String(req.body.reason || '').trim().slice(0, 300);
    if (status === 'rejected' && !reason) {
      return res.status(400).json({ success: false, message: 'Give a reason so the user knows what to fix' });
    }
    const user = await User.findById(req.params.id);
    if (!user) return res.status(404).json({ success: false, message: 'Account not found' });
    if (String(user._id) === String(req.user._id)) {
      return res.status(403).json({ success: false, message: 'You cannot review your own account' });
    }
    const allowed = checkDecision(user, req.body.attempt);
    if (!allowed.ok) {
      return res.status(allowed.status).json({ success: false, code: allowed.code, message: allowed.message, user: summary(user) });
    }

    const now = new Date();
    const note =
      status === 'verified'
        ? reason || 'Checked and approved by an admin.'
        : `Rejected by an admin: ${reason}`;
    const set = {
      verificationStatus: status,
      verified: status === 'verified',
      verificationNote: note,
      verifiedAt: status === 'verified' ? now : null,
      verifiedBy: status === 'verified' ? req.user.email : '',
      // The live photos are deleted once decided.
      faceSelfie: '',
      faceSideA: '',
      faceSideB: '',
    };
    // The admin's decision also settles the face check (a background check
    // still running won't override it).
    if (user.verificationType === 'ic' && user.faceVerification && user.faceVerification.status !== 'none') {
      set['faceVerification.status'] = status === 'verified' ? 'verified' : 'failed';
      set['faceVerification.note'] = note;
    }
    const updated = await User.findOneAndUpdate(
      pendingFilter(user),
      { $set: set, $push: { verificationHistory: { status, note, by: req.user.email, at: now } } },
      { new: true }
    );
    if (!updated) {
      const fresh = await User.findById(user._id);
      const again = fresh ? checkDecision(fresh, attemptOf(user)) : { status: 404, message: 'Account not found' };
      return res.status(again.status || 409).json({
        success: false,
        code: again.code || 'ALREADY_DECIDED',
        message: again.message || 'This submission was decided by someone else just now. Reload to see the result.',
        user: fresh ? summary(fresh) : undefined,
      });
    }

    await recordAudit(req, status === 'verified' ? 'verification.approve' : 'verification.reject', updated, {
      reason,
      details: {
        fromStatus: 'pending',
        toStatus: status,
        attempt: attemptOf(user),
        verificationType: user.verificationType,
      },
    });

    notify(updated.email, status === 'verified'
      ? {
          title: 'Your account is verified',
          message: 'You can now buy, chat, post listings and requests and make deals.',
          type: 'success',
        }
      : {
          title: 'Verification rejected',
          message: `${reason} Rescan your documents in Profile > Verification.`,
          type: 'alert',
        });

    return res.json({ success: true, message: status === 'verified' ? 'Approved' : 'Rejected', user: summary(updated) });
  } catch (error) {
    console.error('Admin decision failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not save the decision, please try again' });
  }
};

// POST /api/admin/verifications/:id/approve  { reason?, attempt? }
router.post('/verifications/:id/approve', (req, res) => decide(req, res, 'verified'));
// POST /api/admin/verifications/:id/reject   { reason, attempt? }
router.post('/verifications/:id/reject', (req, res) => decide(req, res, 'rejected'));

// ---------------------------------------------------------------------------
// Account management
// ---------------------------------------------------------------------------

const LIST_FIELDS = '-identityCardFront -identityCardBack -businessCertificate -profilePhoto -addresses';
const escapeRegex = (v) => v.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const PAGE_SIZE = 50;

const badId = (res) => res.status(400).json({ success: false, message: 'Invalid account id' });
const isId = (id) => /^[0-9a-f]{24}$/i.test(String(id || ''));

// GET /api/admin/users?q=&status=&suspended=true|false&role=&page=1
// Every account, newest first. `q` searches name, email, phone and business
// name.
router.get('/users', async (req, res) => {
  try {
    const filter = {};
    const q = String(req.query.q || '').trim().slice(0, 80);
    if (q) {
      const rx = new RegExp(escapeRegex(q), 'i');
      filter.$or = [{ name: rx }, { email: rx }, { phoneNumber: rx }, { entityName: rx }];
    }
    if (STATUSES.includes(req.query.status)) filter.verificationStatus = req.query.status;
    if (req.query.suspended === 'true') filter['suspension.active'] = true;
    if (req.query.suspended === 'false') filter['suspension.active'] = { $ne: true };
    if (['farmer', 'partner'].includes(req.query.role)) filter.role = req.query.role;
    const page = Math.max(1, Math.min(1000, parseInt(req.query.page, 10) || 1));

    const [users, total] = await Promise.all([
      User.find(filter).select(LIST_FIELDS).sort({ createdAt: -1 }).skip((page - 1) * PAGE_SIZE).limit(PAGE_SIZE),
      User.countDocuments(filter),
    ]);
    return res.json({ success: true, page, pageSize: PAGE_SIZE, total, users: users.map(summary) });
  } catch (error) {
    console.error('Admin user list failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not load the accounts, please try again' });
  }
});

const auditEntry = (a) => ({
  id: a._id,
  action: a.action,
  adminEmail: a.adminEmail,
  targetUserId: a.targetUserId,
  targetEmail: a.targetEmail,
  targetName: a.targetName,
  reason: a.reason,
  changes: a.changes || [],
  details: a.details || {},
  at: a.at,
});

// Orders that are still running (not finished or cancelled). An account with
// any of these can't be deleted.
const FINAL_ORDER_STATUSES = ['Received', 'Picked Up', 'Cash Collected', CANCELLED];
const openOrderFilter = (email) => ({
  $or: [{ buyerEmail: email }, { sellerEmail: email }],
  status: { $nin: FINAL_ORDER_STATUSES },
});

// GET /api/admin/users/:id -> account, activity counts and its audit history
router.get('/users/:id', async (req, res) => {
  try {
    if (!isId(req.params.id)) return badId(res);
    const user = await User.findById(req.params.id).select(LIST_FIELDS);
    if (!user) return res.status(404).json({ success: false, message: 'Account not found' });
    const [listings, requests, orders, openOrders, audit] = await Promise.all([
      Listing.countDocuments({ farmerEmail: user.email }),
      Request.countDocuments({ buyerEmail: user.email }),
      Order.countDocuments({ $or: [{ buyerEmail: user.email }, { sellerEmail: user.email }] }),
      Order.countDocuments(openOrderFilter(user.email)),
      AdminAuditLog.find({ targetUserId: user._id }).sort({ at: -1 }).limit(100),
    ]);
    return res.json({
      success: true,
      user: {
        ...summary(user),
        activity: { listings, requests, orders, openOrders },
        audit: audit.map(auditEntry),
      },
    });
  } catch (error) {
    console.error('Admin user detail failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not load the account, please try again' });
  }
});

// PATCH /api/admin/users/:id  { name?, phoneNumber?, division?, role?, entityName?, reason? }
// Profile fields only: verification (status, IC / SSM number, documents),
// admin rights and passwords can't be changed here.
router.patch('/users/:id', async (req, res) => {
  try {
    if (!isId(req.params.id)) return badId(res);
    const user = await User.findById(req.params.id);
    const allowed = checkAccountAction(req.user, user, 'edit');
    if (!allowed.ok) return res.status(allowed.status).json({ success: false, code: allowed.code, message: allowed.message });

    const edit = buildEdit(user, req.body);
    if (!edit.ok) return res.status(edit.status).json({ success: false, code: edit.code, message: edit.message });
    if (edit.set.phoneNumber && (await User.exists({ phoneNumber: edit.set.phoneNumber, _id: { $ne: user._id } }))) {
      return res.status(409).json({ success: false, message: 'Another account already uses this phone number' });
    }

    const oldName = user.name;
    Object.assign(user, edit.set);
    await user.save();
    if (user.name !== oldName) await propagateName(user.email, user.name);

    await recordAudit(req, 'user.edit', user, { reason: req.body.reason, changes: edit.changes });
    notify(user.email, {
      title: 'Your account details were updated',
      message: `An admin updated your ${edit.changes.map((c) => c.field).join(', ')}.`,
      type: 'info',
      target: 'profile',
    });
    return res.json({ success: true, message: 'Account updated', user: summary(user) });
  } catch (error) {
    if (error && error.code === 11000) {
      return res.status(409).json({ success: false, message: 'Another account already uses this phone number' });
    }
    console.error('Admin edit failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not update the account, please try again' });
  }
});

// POST /api/admin/users/:id/suspend  { reason }
// Blocks logins and signs the account out on every device.
router.post('/users/:id/suspend', async (req, res) => {
  try {
    if (!isId(req.params.id)) return badId(res);
    const reason = String(req.body.reason || '').trim().slice(0, 300);
    if (!reason) return res.status(400).json({ success: false, message: 'Give a reason for the suspension' });
    const user = await User.findById(req.params.id);
    const allowed = checkAccountAction(req.user, user, 'suspend');
    if (!allowed.ok) return res.status(allowed.status).json({ success: false, code: allowed.code, message: allowed.message });

    const now = new Date();
    const updated = await User.findOneAndUpdate(
      { _id: user._id, 'suspension.active': { $ne: true } },
      {
        $set: { suspension: { active: true, reason, at: now, by: req.user.email }, pushTokens: [] },
        $inc: { tokenVersion: 1 },
      },
      { new: true }
    );
    if (!updated) return res.status(409).json({ success: false, code: 'ALREADY_SUSPENDED', message: 'This account is already suspended' });

    await recordAudit(req, 'user.suspend', updated, { reason });
    return res.json({ success: true, message: 'Account suspended', user: summary(updated) });
  } catch (error) {
    console.error('Admin suspend failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not suspend the account, please try again' });
  }
});

// POST /api/admin/users/:id/unsuspend  { reason? }
router.post('/users/:id/unsuspend', async (req, res) => {
  try {
    if (!isId(req.params.id)) return badId(res);
    const reason = String(req.body.reason || '').trim().slice(0, 300);
    const user = await User.findById(req.params.id);
    const allowed = checkAccountAction(req.user, user, 'unsuspend');
    if (!allowed.ok) return res.status(allowed.status).json({ success: false, code: allowed.code, message: allowed.message });

    const updated = await User.findOneAndUpdate(
      { _id: user._id, 'suspension.active': true },
      { $set: { suspension: { active: false, reason: '', at: null, by: '' } } },
      { new: true }
    );
    if (!updated) return res.status(409).json({ success: false, code: 'NOT_SUSPENDED', message: 'This account is not suspended' });

    await recordAudit(req, 'user.unsuspend', updated, {
      reason,
      details: { previousReason: user.suspension.reason, suspendedAt: user.suspension.at, suspendedBy: user.suspension.by },
    });
    notify(updated.email, { title: 'Your account is active again', message: 'You can log in to SwkHarvest again.', type: 'success' });
    return res.json({ success: true, message: 'Account reactivated', user: summary(updated) });
  } catch (error) {
    console.error('Admin unsuspend failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not reactivate the account, please try again' });
  }
});

// DELETE /api/admin/users/:id  { reason, confirmEmail }
// Permanently deletes the account with its documents, listings, open
// requests and notifications. Orders are kept (the other side still needs
// them). Refused while the account has orders in progress. `confirmEmail`
// must be the account's email, so it can't be deleted by mistake.
router.delete('/users/:id', async (req, res) => {
  try {
    if (!isId(req.params.id)) return badId(res);
    const body = req.body || {};
    const reason = String(body.reason || '').trim().slice(0, 300);
    if (!reason) return res.status(400).json({ success: false, message: 'Give a reason for deleting the account' });
    const user = await User.findById(req.params.id);
    const allowed = checkAccountAction(req.user, user, 'delete');
    if (!allowed.ok) return res.status(allowed.status).json({ success: false, code: allowed.code, message: allowed.message });
    if (String(body.confirmEmail || '').toLowerCase().trim() !== user.email) {
      return res.status(400).json({ success: false, code: 'CONFIRM_MISMATCH', message: "Type the account's email to confirm the deletion" });
    }
    const openOrders = await Order.countDocuments(openOrderFilter(user.email));
    if (openOrders > 0) {
      return res.status(409).json({
        success: false,
        code: 'OPEN_ORDERS',
        message: `This account has ${openOrders} order(s) in progress. Wait until they are finished or cancelled, or suspend the account instead.`,
      });
    }

    const snapshot = {
      email: user.email,
      name: user.name,
      phoneNumber: user.phoneNumber || '',
      accountType: user.accountType,
      role: user.role,
      verificationType: user.verificationType,
      idNumber: user.idNumber, // already masked for MyKad
      entityName: user.entityName || '',
      verificationStatus: user.verificationStatus,
      createdAt: user.createdAt,
    };
    const [listings, requests] = await Promise.all([
      Listing.deleteMany({ farmerEmail: user.email }),
      Request.deleteMany({ buyerEmail: user.email }),
      Notification.deleteMany({ userEmail: user.email }).catch(() => ({ deletedCount: 0 })),
    ]);
    await User.deleteOne({ _id: user._id });

    await recordAudit(req, 'user.delete', user, {
      reason,
      details: { snapshot, deletedListings: listings.deletedCount, deletedRequests: requests.deletedCount },
    });
    return res.json({ success: true, message: 'Account deleted' });
  } catch (error) {
    console.error('Admin delete failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not delete the account, please try again' });
  }
});

// GET /api/admin/audit?action=&admin=&target=&page=1
// The audit history, newest first. Read-only: there is no route to change or
// remove entries.
router.get('/audit', async (req, res) => {
  try {
    const filter = {};
    if (AdminAuditLog.ACTIONS.includes(req.query.action)) filter.action = req.query.action;
    if (req.query.admin) filter.adminEmail = String(req.query.admin).toLowerCase().trim();
    if (req.query.target) {
      const t = String(req.query.target).trim();
      if (isId(t)) filter.targetUserId = t;
      else filter.targetEmail = t.toLowerCase();
    }
    const page = Math.max(1, Math.min(1000, parseInt(req.query.page, 10) || 1));
    const [entries, total] = await Promise.all([
      AdminAuditLog.find(filter).sort({ at: -1 }).skip((page - 1) * PAGE_SIZE).limit(PAGE_SIZE),
      AdminAuditLog.countDocuments(filter),
    ]);
    return res.json({ success: true, page, pageSize: PAGE_SIZE, total, entries: entries.map(auditEntry) });
  } catch (error) {
    console.error('Admin audit list failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not load the audit history, please try again' });
  }
});

module.exports = router;
