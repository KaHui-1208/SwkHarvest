const test = require('node:test');
const assert = require('node:assert');

const { checkCancel, needsRefund, refundStatusOf, CANCEL_REASONS } = require('../src/utils/orderCancel');

const buyer = 'buyer@example.com';
const order = (extra = {}) => ({
  buyerEmail: buyer,
  sellerEmail: 'seller@example.com',
  status: 'Preparing',
  paymentOption: 'online',
  paymentStatus: 'paid',
  amountPaid: 25,
  stripePaymentIntentId: 'pi_123',
  ...extra,
});

test('the buyer can cancel a Preparing order with a listed reason', () => {
  assert.strictEqual(checkCancel(order(), buyer, 'Changed my mind', ''), null);
});

test('only the buyer can cancel', () => {
  assert.strictEqual(checkCancel(order(), 'seller@example.com', 'Changed my mind', '').status, 403);
});

test('a missing order is not found', () => {
  assert.strictEqual(checkCancel(null, buyer, 'Changed my mind', '').status, 404);
});

test('an order the seller has packed can no longer be cancelled', () => {
  for (const status of ['Ready to Deliver', 'On the Way', 'Ready for Pickup', 'Received']) {
    assert.strictEqual(checkCancel(order({ status }), buyer, 'Changed my mind', '').status, 409);
  }
});

test('an order cannot be cancelled twice', () => {
  const problem = checkCancel(order({ status: 'Cancelled' }), buyer, 'Changed my mind', '');
  assert.strictEqual(problem.status, 409);
  assert.match(problem.message, /already cancelled/);
});

test('the reason must be one of the listed reasons', () => {
  assert.strictEqual(checkCancel(order(), buyer, '', '').status, 400);
  assert.strictEqual(checkCancel(order(), buyer, 'Because', '').status, 400);
  for (const reason of CANCEL_REASONS.filter((r) => r !== 'Other')) {
    assert.strictEqual(checkCancel(order(), buyer, reason, ''), null);
  }
});

test('"Other" needs a written reason, and notes have a length limit', () => {
  assert.strictEqual(checkCancel(order(), buyer, 'Other', '').status, 400);
  assert.strictEqual(checkCancel(order(), buyer, 'Other', 'Moving house'), null);
  assert.strictEqual(checkCancel(order(), buyer, 'Other', 'x'.repeat(301)).status, 400);
});

test('only paid online orders are refunded', () => {
  assert.strictEqual(needsRefund(order()), true);
  assert.strictEqual(needsRefund(order({ paymentStatus: 'unpaid' })), false);
  assert.strictEqual(needsRefund(order({ paymentOption: 'cash' })), false);
  assert.strictEqual(needsRefund(order({ amountPaid: 0 })), false); // free produce
  assert.strictEqual(needsRefund(order({ stripePaymentIntentId: '' })), false);
});

test('Stripe refund statuses map to ours', () => {
  assert.strictEqual(refundStatusOf('succeeded'), 'succeeded');
  assert.strictEqual(refundStatusOf('pending'), 'pending');
  assert.strictEqual(refundStatusOf('requires_action'), 'pending');
  assert.strictEqual(refundStatusOf('failed'), 'failed');
  assert.strictEqual(refundStatusOf('canceled'), 'failed');
});
