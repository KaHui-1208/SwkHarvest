const User = require('../models/User');
const { readToken } = require('../utils/authToken');

// Requests that are allowed without logging in (Stripe sends the buyer's
// browser back to /payments/return).
const PUBLIC = [{ method: 'GET', path: /^\/api\/payments\/return\/?$/ }];

// Requests a guest (not logged in) may make: browsing the Marketplace. With
// no token they go through with req.guest = true (the route hides private
// seller details); with a token they are checked as usual.
const GUEST_OK = [{ method: 'GET', path: /^\/api\/listings\/?$/ }];

// Lookups that take ANOTHER user's email (public profile, reviews and
// listings of whoever you are looking at). They still need a login, but the
// email in the query is left as it is.
const LOOKUPS = [
  { method: 'GET', path: /^\/api\/users\/(profile|reviews)\/?$/ },
  { method: 'GET', path: /^\/api\/listings\/mine\/?$/ },
];

const matches = (rules, req) =>
  rules.some((r) => r.method === req.method && r.path.test(req.originalUrl.split('?')[0]));

// Fields that always mean "the logged-in user" in this API.
const SELF_BODY = ['email', 'buyerEmail', 'farmerEmail'];
const SELF_NAME_BODY = ['buyerName', 'farmerName'];

// Checks the login token and makes the logged-in user's email the one every
// route sees. The routes were written to read the user's email from the body
// or query; this overwrites those fields with the token's email, so nobody can
// act as someone else by sending a different email.
const requireAuth = async (req, res, next) => {
  if (matches(PUBLIC, req)) return next();

  const header = String(req.headers.authorization || '');
  const token = header.startsWith('Bearer ') ? header.slice(7).trim() : '';
  if (!token && matches(GUEST_OK, req)) {
    req.guest = true;
    return next();
  }
  const payload = token ? readToken(token) : null;
  if (!payload) {
    return res.status(401).json({ success: false, code: 'AUTH_REQUIRED', message: 'Please log in again' });
  }

  try {
    const user = await User.findById(payload.sub).select('email name tokenVersion verified verificationStatus isAdmin suspension');
    if (!user || (user.tokenVersion || 0) !== (payload.tv || 0)) {
      return res
        .status(401)
        .json({ success: false, code: 'AUTH_EXPIRED', message: 'Your session has ended. Please log in again' });
    }
    // Suspending also bumps tokenVersion; this catches any token signed
    // after that (e.g. through a password reset).
    if (user.suspension && user.suspension.active) {
      return res.status(401).json({
        success: false,
        code: 'ACCOUNT_SUSPENDED',
        message: 'This account has been suspended. Contact SwkHarvest support for help.',
      });
    }
    req.user = user;

    if (!matches(LOOKUPS, req)) {
      // Express 5's req.query is read-only, so replace it as a whole.
      Object.defineProperty(req, 'query', {
        value: { ...req.query, email: user.email },
        writable: true,
        configurable: true,
        enumerable: true,
      });
      if (req.method !== 'GET') {
        req.body = req.body && typeof req.body === 'object' ? req.body : {};
        for (const key of SELF_BODY) req.body[key] = user.email;
        for (const key of SELF_NAME_BODY) req.body[key] = user.name;
      }
    }
    return next();
  } catch (error) {
    console.error('Auth check failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not check your login, please try again' });
  }
};

module.exports = requireAuth;
