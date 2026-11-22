const jwt = require('jsonwebtoken');

// Login tokens (JWT). The app gets one at login and sends it on every
// request as "Authorization: Bearer <token>"; the server then knows who is
// asking instead of trusting an email in the request.
//
// `tv` is the user's tokenVersion: resetting the password bumps it, which
// signs the user out on every device.
const TOKEN_LIFETIME = '30d';

const secret = () => {
  const s = process.env.JWT_SECRET;
  if (!s || s.length < 32) throw new Error('JWT_SECRET is missing or too short in backend/.env');
  return s;
};

const signToken = (user) =>
  jwt.sign({ sub: String(user._id), email: user.email, tv: user.tokenVersion || 0 }, secret(), {
    expiresIn: TOKEN_LIFETIME,
  });

// Returns the token's payload, or null if it is missing, expired or forged.
const readToken = (token) => {
  try {
    return jwt.verify(token, secret());
  } catch (_) {
    return null;
  }
};

module.exports = { signToken, readToken, TOKEN_LIFETIME };
