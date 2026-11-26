const express = require('express');

const User = require('../models/User');
const { notify } = require('../utils/notify');

// Admin review of identity documents (requirements Part D 5.5).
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
  // Live selfie check (Personal accounts): distance <= 0.5 is a clear match.
  faceVerification: {
    status: (u.faceVerification && u.faceVerification.status) || 'none',
    note: (u.faceVerification && u.faceVerification.note) || '',
    distance: u.faceVerification ? u.faceVerification.distance : null,
    livenessPassed: Boolean(u.faceVerification && u.faceVerification.livenessPassed),
    checkedAt: u.faceVerification ? u.faceVerification.checkedAt : null,
  },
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

// Sets the status, records who did it, and tells the user.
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

    const note =
      status === 'verified'
        ? reason || 'Checked and approved by an admin.'
        : `Rejected by an admin: ${reason}`;
    user.verificationStatus = status;
    user.verified = status === 'verified';
    user.verificationNote = note;
    user.verifiedAt = status === 'verified' ? new Date() : null;
    user.verifiedBy = status === 'verified' ? req.user.email : '';
    // The admin's decision also settles the face check (a background check
    // still running won't override it), and the live photos are deleted.
    if (user.verificationType === 'ic' && user.faceVerification && user.faceVerification.status !== 'none') {
      user.faceVerification.status = status === 'verified' ? 'verified' : 'failed';
      user.faceVerification.note = note;
    }
    user.faceSelfie = '';
    user.faceSideA = '';
    user.faceSideB = '';
    await user.save();
    await User.updateOne(
      { _id: user._id },
      { $push: { verificationHistory: { status, note, by: req.user.email, at: new Date() } } }
    );

    notify(user.email, status === 'verified'
      ? {
          title: 'Your account is verified',
          message: 'You can now post listings and requests and make deals.',
          type: 'success',
        }
      : {
          title: 'Verification rejected',
          message: `${reason} Rescan your documents in Profile > Verification.`,
          type: 'alert',
        });

    return res.json({ success: true, message: status === 'verified' ? 'Approved' : 'Rejected', user: summary(user) });
  } catch (error) {
    console.error('Admin decision failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not save the decision, please try again' });
  }
};

// POST /api/admin/verifications/:id/approve  { reason? }
router.post('/verifications/:id/approve', (req, res) => decide(req, res, 'verified'));
// POST /api/admin/verifications/:id/reject   { reason }
router.post('/verifications/:id/reject', (req, res) => decide(req, res, 'rejected'));

module.exports = router;
