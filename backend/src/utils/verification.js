// What unverified users may not do (requirements Part D 5.6).
//
// Unverified / pending / rejected accounts (MyKad + face check, or SSM, not
// passed yet) can only VIEW: browse listings and requests, read their old
// chats and orders. They can NOT chat (except with SwkHarvest support, to
// get help verifying), buy, pay, sell, post or edit listings / requests,
// send or accept deals, update orders or leave reviews. Cancelling an order
// and deleting their own posts stay allowed (backing out). Routes call requireVerified(); the app
// gets code 'VERIFY_REQUIRED' and can send the user to Profile > Verification.

const STATUS_HINT = {
  pending: 'Your verification is still being checked. You will get a notification when it is done.',
  rejected: 'Your face check did not match your MyKAD. Do the check again in Profile > Verification.',
  unverified: 'Verify your MyKad / SSM in Profile > Verification.',
};

// `req.user` comes from requireAuth. Returns true when allowed; otherwise
// replies 403 and returns false.
// Admins (SwkHarvest support) are always allowed.
const isVerified = (user) => Boolean(user && (user.verified === true || user.isAdmin === true));

const requireVerified = (req, res, action) => {
  const user = req.user;
  if (isVerified(user)) return true;
  const status = (user && user.verificationStatus) || 'unverified';
  res.status(403).json({
    success: false,
    code: 'VERIFY_REQUIRED',
    verificationStatus: status,
    message: `Only verified accounts can ${action}. ${STATUS_HINT[status] || STATUS_HINT.unverified}`,
  });
  return false;
};

// Chatting: verified accounts, or anyone talking to SwkHarvest support (an
// admin), so an unverified user can still ask for help with verifying.
const requireVerifiedToChat = async (req, res, otherEmails) => {
  if (isVerified(req.user)) return true;
  const User = require('../models/User');
  const others = otherEmails.filter(Boolean);
  if (others.length && (await User.exists({ email: { $in: others }, isAdmin: true }))) return true;
  return requireVerified(req, res, 'chat with other users');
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

module.exports = { isVerified, requireVerified, requireVerifiedToChat, requireAdmin, notifyAdmins };
