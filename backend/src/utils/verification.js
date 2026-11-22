// What unverified users may not do (requirements Part D 5.6).
//
// Unverified / pending / rejected accounts can browse, chat and buy, but
// can NOT post listings, post requests, send deal proposals or accept deals
// (so they can't sell or get paid). Routes call requireVerified(); the app
// gets code 'VERIFY_REQUIRED' and can send the user to Profile > Verification.

const STATUS_HINT = {
  pending: 'Your documents are waiting for an admin check.',
  rejected: 'Your documents were rejected. Rescan them in Profile > Verification.',
  unverified: 'Verify your MyKad / SSM in Profile > Verification.',
};

// `req.user` comes from requireAuth. Returns true when allowed; otherwise
// replies 403 and returns false.
const requireVerified = (req, res, action) => {
  const user = req.user;
  if (user && user.verified === true) return true;
  const status = (user && user.verificationStatus) || 'unverified';
  res.status(403).json({
    success: false,
    code: 'VERIFY_REQUIRED',
    verificationStatus: status,
    message: `Only verified accounts can ${action}. ${STATUS_HINT[status] || STATUS_HINT.unverified}`,
  });
  return false;
};

// Bell + push to every admin, e.g. when a new account needs checking.
// Never throws.
const notifyAdmins = async (title, message) => {
  try {
    const User = require('../models/User');
    const { notify } = require('./notify');
    const admins = await User.find({ isAdmin: true }).select('email');
    await Promise.all(admins.map((a) => notify(a.email, { title, message, type: 'alert', groupKey: 'verify-queue' })));
  } catch (error) {
    console.error('Admin notification failed:', error.message);
  }
};

const requireAdmin = (req, res, next) => {
  if (req.user && req.user.isAdmin === true) return next();
  return res.status(403).json({ success: false, message: 'Admins only' });
};

module.exports = { requireVerified, requireAdmin, notifyAdmins };
