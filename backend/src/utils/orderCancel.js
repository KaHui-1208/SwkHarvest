// Rules for a buyer cancelling their own order. Kept free of database and
// Stripe calls so they can be unit tested.

// The reasons the buyer picks from in the app. 'Other' needs a written note.
const CANCEL_REASONS = [
  'Changed my mind',
  'Ordered by mistake',
  'Found a better price elsewhere',
  'Delivery or pickup time does not suit me',
  'Seller is taking too long',
  'Other',
];

// An order can be cancelled until the seller has packed it. After that the
// produce is ready or on its way, so the buyer has to talk to the seller.
const CANCELLABLE_STATUSES = ['Preparing'];

const MAX_NOTE_LENGTH = 300;

const CANCELLED = 'Cancelled';

// Returns { status, message } describing why the cancel is refused, or null
// when [email] may cancel [order] for [reason] / [note].
const checkCancel = (order, email, reason, note) => {
  if (!order) return { status: 404, message: 'Order not found' };
  if (order.buyerEmail !== email) return { status: 403, message: 'Only the buyer can cancel this order' };
  if (order.status === CANCELLED) return { status: 409, message: 'This order is already cancelled' };
  if (!CANCELLABLE_STATUSES.includes(order.status)) {
    return {
      status: 409,
      message: `This order is already ${order.status} and can no longer be cancelled. Please chat with the seller.`,
    };
  }
  if (!CANCEL_REASONS.includes(reason)) return { status: 400, message: 'Please choose why you are cancelling' };
  if (reason === 'Other' && !note) return { status: 400, message: 'Please tell us why you are cancelling' };
  if (note.length > MAX_NOTE_LENGTH) {
    return { status: 400, message: `Please keep the reason under ${MAX_NOTE_LENGTH} characters` };
  }
  return null;
};

// True when the buyer paid money online that has to go back to them.
const needsRefund = (order) =>
  order.paymentOption !== 'cash' &&
  order.paymentStatus === 'paid' &&
  Number(order.amountPaid || 0) > 0 &&
  Boolean(order.stripePaymentIntentId);

// Our refund state for a Stripe Refund's status.
const refundStatusOf = (stripeStatus) => {
  if (stripeStatus === 'succeeded') return 'succeeded';
  if (stripeStatus === 'failed' || stripeStatus === 'canceled') return 'failed';
  return 'pending'; // 'pending' or 'requires_action'
};

module.exports = {
  CANCEL_REASONS,
  CANCELLABLE_STATUSES,
  CANCELLED,
  MAX_NOTE_LENGTH,
  checkCancel,
  needsRefund,
  refundStatusOf,
};
