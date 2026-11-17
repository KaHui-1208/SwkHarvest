const Stripe = require('stripe');

// Stripe client, created on first use from STRIPE_SECRET_KEY in backend/.env.
// Returns null when the key isn't set, so the rest of the API still works and
// payment routes can explain what's missing.
let client = null;

const getStripe = () => {
  if (client) return client;
  const key = process.env.STRIPE_SECRET_KEY;
  if (!key) return null;
  client = Stripe(key);
  return client;
};

module.exports = { getStripe };
