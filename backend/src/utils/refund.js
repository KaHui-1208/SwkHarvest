const Order = require('../models/Order');
const { getStripe } = require('../config/stripe');
const { needsRefund, refundStatusOf } = require('./orderCancel');
const { notify, rm } = require('./notify');

// Gives a cancelled order's online payment back to the buyer through Stripe,
// in full (produce + fees), to the card / bank they paid with.
//
// Only one caller can start a refund: the order is atomically moved from
// refundStatus 'none' / 'failed' to 'processing' first. A refund Stripe
// already has for the payment is reused, so retrying never refunds twice.
// Returns the updated order, or the order unchanged when there is nothing to
// refund or another call is already refunding it.
const refundOrder = async (order) => {
  if (!needsRefund(order)) return order;

  const claimed = await Order.findOneAndUpdate(
    { _id: order._id, refundStatus: { $in: ['none', 'failed', null] } },
    { $set: { refundStatus: 'processing', refundRequestedAt: order.refundRequestedAt || new Date() } },
    { new: true }
  );
  if (!claimed) return Order.findById(order._id);

  const stripe = getStripe();
  let refund = null;
  let errorMessage = '';
  try {
    if (!stripe) throw new Error('Stripe is not configured');
    const existing = await stripe.refunds.list({ payment_intent: claimed.stripePaymentIntentId, limit: 10 });
    refund = existing.data.find((r) => r.status !== 'failed' && r.status !== 'canceled') || null;
    if (!refund) {
      refund = await stripe.refunds.create({
        payment_intent: claimed.stripePaymentIntentId,
        reason: 'requested_by_customer',
        metadata: { orderId: String(claimed._id), orderNumber: claimed.orderNumber || '' },
      });
    }
  } catch (error) {
    errorMessage = error.message;
    console.error(`Refund for order ${claimed.orderNumber} failed:`, error.message);
  }

  const status = refund ? refundStatusOf(refund.status) : 'failed';
  const updated = await Order.findByIdAndUpdate(
    claimed._id,
    {
      $set: {
        refundStatus: status,
        refundId: refund ? refund.id : claimed.refundId || '',
        refundAmount: refund ? (refund.amount || 0) / 100 : 0,
        refundedAt: status === 'succeeded' ? new Date() : null,
        refundError: status === 'failed' ? errorMessage || 'Stripe could not complete the refund' : '',
      },
    },
    { new: true }
  );

  const ref = `${updated.item} (${updated.orderNumber})`;
  if (status === 'failed') {
    await notify(updated.buyerEmail, {
      type: 'alert',
      target: 'orders',
      title: 'Refund Delayed',
      message: `We could not refund ${rm(updated.amountPaid)} for ${ref} automatically yet. Open the order and tap "Retry Refund", or contact SwkHarvest support.`,
    });
  } else {
    await notify(updated.buyerEmail, {
      type: 'success',
      target: 'orders',
      title: status === 'succeeded' ? 'Refund Issued' : 'Refund Processing',
      message: `${rm(updated.refundAmount)} for ${ref} is being returned to ${updated.paymentMethod || 'your original payment method'}. It usually appears within 5-10 business days.`,
    });
  }
  return updated;
};

// Applies a Stripe refund update (from the webhook) to its order.
const applyRefundUpdate = async (refund) => {
  if (!refund || !refund.id) return;
  const status = refundStatusOf(refund.status);
  await Order.updateOne(
    { refundId: refund.id },
    {
      $set: {
        refundStatus: status,
        refundAmount: (refund.amount || 0) / 100,
        ...(status === 'succeeded' ? { refundedAt: new Date(), refundError: '' } : {}),
        ...(status === 'failed' ? { refundError: refund.failure_reason || 'Refund failed' } : {}),
      },
    }
  );
};

module.exports = { refundOrder, applyRefundUpdate };
