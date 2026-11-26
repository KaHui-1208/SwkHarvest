// Checks the Stripe webhook route of the real Express app (no database is
// needed): it is public, verifies signatures over the raw body with
// STRIPE_WEBHOOK_SECRET, and the other payment routes still need a login.
const test = require('node:test');
const assert = require('node:assert');

// Test keys, set before the app loads (dotenv never overrides these).
process.env.STRIPE_SECRET_KEY = 'sk_test_webhook_unit_test';
process.env.STRIPE_WEBHOOK_SECRET = 'whsec_unit_test_secret';

const Stripe = require('stripe');
const app = require('../src/server');

const stripe = Stripe(process.env.STRIPE_SECRET_KEY);
let server;
let base;

test.before(async () => {
  server = app.listen(0);
  await new Promise((resolve) => server.once('listening', resolve));
  base = `http://127.0.0.1:${server.address().port}`;
});

test.after(() => server.close());

// An event type the handler doesn't act on, so nothing touches the database.
// The odd spacing makes sure the exact raw bytes are verified: if the body
// were parsed and re-serialised first, the signature would no longer match.
const payload = '{"id": "evt_test_1",  "object": "event", "type": "payment_intent.created", "data": {"object": {}}}';

const sign = (body, secret = process.env.STRIPE_WEBHOOK_SECRET) =>
  stripe.webhooks.generateTestHeaderString({ payload: body, secret });

const postWebhook = (body, headers = {}) =>
  fetch(`${base}/api/payments/webhook`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json', ...headers },
    body,
  });

test('a correctly signed Stripe event is accepted without a login token', async () => {
  const res = await postWebhook(payload, { 'Stripe-Signature': sign(payload) });
  assert.strictEqual(res.status, 200);
  assert.deepStrictEqual(await res.json(), { received: true });
});

test('Stripe\'s "application/json; charset=utf-8" content type is accepted', async () => {
  const res = await postWebhook(payload, {
    'Content-Type': 'application/json; charset=utf-8',
    'Stripe-Signature': sign(payload),
  });
  assert.strictEqual(res.status, 200);
});

test('a request without a Stripe signature is rejected', async () => {
  const res = await postWebhook(payload);
  assert.strictEqual(res.status, 400);
  assert.match(await res.text(), /stripe-signature/i);
});

test('an event signed with a different secret is rejected', async () => {
  const res = await postWebhook(payload, { 'Stripe-Signature': sign(payload, 'whsec_someone_else') });
  assert.strictEqual(res.status, 400);
});

test('a body changed after signing is rejected', async () => {
  const header = sign(payload);
  const tampered = payload.replace('payment_intent.created', 'checkout.session.completed');
  const res = await postWebhook(tampered, { 'Stripe-Signature': header });
  assert.strictEqual(res.status, 400);
});

test('opening the webhook URL with GET explains it is POST-only (not a login error)', async () => {
  const res = await fetch(`${base}/api/payments/webhook`);
  assert.strictEqual(res.status, 405);
  assert.strictEqual(res.headers.get('allow'), 'POST');
});

test('the other payment routes still need a login token', async () => {
  for (const path of ['/api/payments/checkout-session', '/api/payments/verify']) {
    const res = await fetch(`${base}${path}`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ orderId: 'x' }),
    });
    assert.strictEqual(res.status, 401, path);
    assert.strictEqual((await res.json()).code, 'AUTH_REQUIRED');
  }
});

test('a mistyped webhook path is not public', async () => {
  const res = await fetch(`${base}/api/payments/webhooks`, { method: 'POST' });
  assert.strictEqual(res.status, 401);
});
