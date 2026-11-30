const express = require('express');
const mongoose = require('mongoose');

const Order = require('../models/Order');
const { getStripe } = require('../config/stripe');
const { publicOrder, sellerShareOf, isCompleted } = require('./orderRoutes');
const { resultPage } = require('../utils/resultPage');
const { notify, rm } = require('../utils/notify');
const { CANCELLED } = require('../utils/orderCancel');
const { requireVerified } = require('../utils/verification');
const { refundOrder, applyRefundUpdate } = require('../utils/refund');

const router = express.Router();

// Payments use Stripe Checkout (Stripe's hosted payment page):
//   1. The buyer's app asks for a Checkout Session for an order and opens its URL.
//   2. The buyer pays on Stripe's page; Stripe redirects to /api/payments/return.
//   3. The order is marked paid once Stripe confirms it - by the return page,
//      by the app calling /verify, or by the webhook (whichever comes first).
// Card details never touch this server or the app.

// Stripe's minimum charge in MYR is RM 2.00.
const MIN_AMOUNT_SEN = 200;
// Checkout Sessions must stay open at least 30 minutes.
const SESSION_LIFETIME_SECONDS = 30 * 60;

const notConfigured = (res) =>
  res.status(503).json({
    success: false,
    message: 'Payments are not set up yet. Add STRIPE_SECRET_KEY to backend/.env and restart the server.',
  });

const toSen = (ringgit) => Math.round(Number(ringgit || 0) * 100);

// The backend's own address as the caller reached it (e.g. the computer's LAN
// IP from a phone), so Stripe can send the buyer back here after paying.
const backendBaseUrl = (req) => process.env.PUBLIC_BACKEND_URL || `${req.protocol}://${req.get('host')}`;

// A readable label for how the buyer paid, e.g. "Visa •••• 4242" or "FPX".
const describePaymentMethod = (paymentIntent) => {
  const method = paymentIntent && paymentIntent.payment_method;
  if (!method || typeof method !== 'object') return '';
  if (method.type === 'card' && method.card) {
    const brand = method.card.brand ? method.card.brand[0].toUpperCase() + method.card.brand.slice(1) : 'Card';
    return `${brand} •••• ${method.card.last4}`;
  }
  return { fpx: 'FPX Online Banking', grabpay: 'GrabPay' }[method.type] || method.type;
};

// Marks the session's order as paid if Stripe says the session is paid.
// Safe to call many times (and from the webhook at the same moment).
const markPaidFromSession = async (session) => {
  const orderId = (session.metadata && session.metadata.orderId) || session.client_reference_id;
  if (!orderId || !mongoose.isValidObjectId(orderId)) return null;
  if (session.payment_status !== 'paid') return Order.findById(orderId);

  let paymentIntent = session.payment_intent;
  if (typeof paymentIntent === 'string') {
    paymentIntent = await getStripe().paymentIntents.retrieve(paymentIntent, { expand: ['payment_method'] });
  }

  const updated = await Order.findOneAndUpdate(
    { _id: orderId, paymentStatus: { $ne: 'paid' } },
    {
      $set: {
        paymentStatus: 'paid',
        paidAt: new Date(),
        amountPaid: (session.amount_total || 0) / 100,
        paymentMethod: describePaymentMethod(paymentIntent),
        stripeSessionId: session.id,
        stripePaymentIntentId: paymentIntent ? paymentIntent.id : '',
        stripeChargeId:
          paymentIntent && paymentIntent.latest_charge
            ? typeof paymentIntent.latest_charge === 'string'
              ? paymentIntent.latest_charge
              : paymentIntent.latest_charge.id
            : '',
      },
    },
    { new: true }
  );
  if (updated && updated.status === CANCELLED) {
    // Paid on a payment page that was still open when the buyer cancelled:
    // give the money straight back.
    return refundOrder(updated);
  }
  if (updated) {
    // Only the call that actually marked it paid gets here, so these are sent once.
    const ref = `${updated.item} (${updated.orderNumber})`;
    await notify(updated.sellerEmail, {
      type: 'success',
      target: 'orders',
      title: 'Payment Received',
      message: `${updated.buyerName || 'The buyer'} paid ${rm(updated.amountPaid)} for ${ref}. You can start preparing the order. The money is held until the buyer confirms receiving it.`,
    });
    await notify(updated.buyerEmail, {
      type: 'success',
      target: 'orders',
      title: 'Payment Successful',
      message: `Your payment of ${rm(updated.amountPaid)} for ${ref} was received. It is held safely until you confirm receiving the order.`,
    });

    // The seller's share is held until the goods arrive; an order that was
    // already completed when it got paid is released straight away.
    const completed = isCompleted(updated);
    return Order.findByIdAndUpdate(
      updated._id,
      {
        $set: {
          sellerAmount: sellerShareOf(updated),
          sellerPayment: completed ? 'released' : 'held',
          sellerPaymentReleasedAt: completed ? new Date() : null,
        },
      },
      { new: true }
    );
  }
  return Order.findById(orderId);
};

// Loads an order for the buyer, or sends the error response and returns null.
const loadBuyerOrder = async (req, res) => {
  const email = req.body.email ? String(req.body.email).toLowerCase().trim() : '';
  const orderId = req.body.orderId ? String(req.body.orderId) : '';
  if (!email) {
    res.status(400).json({ success: false, message: 'email is required' });
    return null;
  }
  if (!mongoose.isValidObjectId(orderId)) {
    res.status(404).json({ success: false, message: 'Order not found' });
    return null;
  }
  const order = await Order.findById(orderId);
  if (!order) {
    res.status(404).json({ success: false, message: 'Order not found' });
    return null;
  }
  if (order.buyerEmail !== email) {
    res.status(403).json({ success: false, message: 'Only the buyer can pay for this order' });
    return null;
  }
  return order;
};

// POST /api/payments/checkout-session
// Body: { email, orderId }
// Returns { url } of a Stripe Checkout page for the order's total. Reuses the
// order's session while it is still open, so tapping "Pay" twice doesn't
// create two payments.
router.post('/checkout-session', async (req, res) => {
  try {
    if (!requireVerified(req, res, 'pay')) return;
    const stripe = getStripe();
    if (!stripe) return notConfigured(res);

    const order = await loadBuyerOrder(req, res);
    if (!order) return;
    if (order.status === CANCELLED) {
      return res.status(409).json({ success: false, message: 'This order was cancelled', order: publicOrder(order) });
    }
    if (order.paymentStatus === 'paid') {
      return res.status(409).json({ success: false, message: 'This order is already paid', order: publicOrder(order) });
    }
    if (order.checkoutStatus === 'pending') {
      return res.status(409).json({
        success: false,
        message: 'Choose how to pay and where to deliver in the chat with the seller first',
      });
    }
    if (order.paymentOption === 'cash') {
      return res.status(400).json({ success: false, message: 'This order is paid in cash on delivery / pickup' });
    }

    const totalSen = toSen(order.totalPrice);
    if (totalSen < MIN_AMOUNT_SEN) {
      return res.status(400).json({ success: false, message: 'Online payment needs an order total of at least RM 2.00' });
    }

    // Reuse a still-open session; if it was paid in the meantime, record it.
    if (order.stripeSessionId) {
      const existing = await stripe.checkout.sessions.retrieve(order.stripeSessionId);
      if (existing.payment_status === 'paid') {
        const paid = await markPaidFromSession(existing);
        return res.status(409).json({ success: false, message: 'This order is already paid', order: publicOrder(paid) });
      }
      if (existing.status === 'open' && existing.amount_total === totalSen) {
        return res.json({ success: true, url: existing.url, sessionId: existing.id });
      }
    }

    // Produce and service fee as separate lines, so the Stripe page and
    // receipt match the in-app invoice.
    const feeSen = toSen(order.serviceFee);
    const produceSen = totalSen - feeSen;
    const qty = Number.isInteger(order.quantity) ? order.quantity : Number(order.quantity.toFixed(2));
    const lineItems = [
      {
        quantity: 1,
        price_data: {
          currency: 'myr',
          unit_amount: produceSen,
          product_data: {
            name: `${order.item} (${qty} ${order.unit})`,
            description: `Order ${order.orderNumber} from ${order.sellerName || 'seller'} via SwkHarvest`,
          },
        },
      },
    ];
    if (feeSen > 0) {
      // e.g. "Van RM 40.00 · 12.4 km (+7 km) RM 7.00 · Loading help RM 10.00"
      const fare = order.deliveryFare;
      const rm = (n) => `RM ${Number(n || 0).toFixed(2)}`;
      const description = fare
        ? [
            `${fare.vehicleLabel} ${rm(fare.baseFare)}`,
            `${fare.distanceKm} km${fare.extraKm > 0 ? ` (+${fare.extraKm} km) ${rm(fare.mileageFee)}` : ''}`,
            ...(fare.services || []).map((s) => `${s.label} ${rm(s.price)}`),
          ].join(' · ')
        : undefined;
      lineItems.push({
        quantity: 1,
        price_data: {
          currency: 'myr',
          unit_amount: feeSen,
          product_data: { name: 'Logistics & Escrow Fee', ...(description ? { description } : {}) },
        },
      });
    }

    const base = backendBaseUrl(req);
    const session = await stripe.checkout.sessions.create({
      mode: 'payment',
      line_items: lineItems,
      customer_email: order.buyerEmail,
      client_reference_id: String(order._id),
      metadata: { orderId: String(order._id), orderNumber: order.orderNumber },
      payment_intent_data: {
        description: `SwkHarvest order ${order.orderNumber}`,
        metadata: { orderId: String(order._id), orderNumber: order.orderNumber },
      },
      expires_at: Math.floor(Date.now() / 1000) + SESSION_LIFETIME_SECONDS,
      success_url: `${base}/api/payments/return?session_id={CHECKOUT_SESSION_ID}`,
      cancel_url: `${base}/api/payments/return?order_id=${order._id}&cancelled=1`,
    });

    await Order.updateOne({ _id: order._id }, { $set: { stripeSessionId: session.id } });

    return res.json({ success: true, url: session.url, sessionId: session.id });
  } catch (error) {
    console.error('Create checkout session failed:', error.message);
    const message = error.type && error.type.startsWith('Stripe') ? `Stripe: ${error.message}` : 'Could not start the payment, please try again';
    return res.status(500).json({ success: false, message });
  }
});

// POST /api/payments/verify
// Body: { email, orderId }
// Asks Stripe whether the order's Checkout Session has been paid and records
// it. The app calls this while the buyer is on the Stripe page.
router.post('/verify', async (req, res) => {
  try {
    const stripe = getStripe();
    if (!stripe) return notConfigured(res);

    const order = await loadBuyerOrder(req, res);
    if (!order) return;
    if (order.paymentStatus === 'paid' || !order.stripeSessionId) {
      return res.json({ success: true, order: publicOrder(order) });
    }

    const session = await stripe.checkout.sessions.retrieve(order.stripeSessionId);
    const updated = await markPaidFromSession(session);
    return res.json({ success: true, order: publicOrder(updated || order), sessionStatus: session.status });
  } catch (error) {
    console.error('Verify payment failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not check the payment, please try again' });
  }
});

// Simple page shown in the browser after Stripe Checkout.
const returnPage = resultPage;

// GET /api/payments/return?session_id=... | ?order_id=...&cancelled=1
// Where Stripe sends the buyer after paying or cancelling.
router.get('/return', async (req, res) => {
  if (req.query.cancelled) {
    return res.send(
      returnPage('Payment cancelled', 'No money was taken. You can go back to the SwkHarvest app and tap Pay Now to try again.', false)
    );
  }
  try {
    const stripe = getStripe();
    const sessionId = req.query.session_id ? String(req.query.session_id) : '';
    if (!stripe || !sessionId) throw new Error('missing session');

    const session = await stripe.checkout.sessions.retrieve(sessionId);
    const order = await markPaidFromSession(session);
    if (session.payment_status === 'paid') {
      return res.send(
        returnPage(
          'Payment successful',
          `Thank you! RM ${((session.amount_total || 0) / 100).toFixed(2)} for order ${order ? order.orderNumber : ''} has been received. You can close this page and return to the SwkHarvest app.`,
          true
        )
      );
    }
    return res.send(
      returnPage('Payment processing', 'Your payment is still being confirmed. The order will update in the app once it is complete.', false)
    );
  } catch (error) {
    console.error('Payment return page failed:', error.message);
    return res.send(returnPage('Payment status unknown', 'Please return to the SwkHarvest app to check your order.', false));
  }
});

// POST /api/payments/webhook  (mounted in server.js, public, with the raw body)
// Optional: set STRIPE_WEBHOOK_SECRET so Stripe can confirm payments even if
// the buyer closes the page before returning. For local testing:
//   stripe listen --forward-to localhost:5000/api/payments/webhook
const webhookHandler = async (req, res) => {
  const stripe = getStripe();
  const secret = process.env.STRIPE_WEBHOOK_SECRET;
  if (!stripe || !secret) return res.status(503).send('Webhook not configured');

  let event;
  try {
    event = stripe.webhooks.constructEvent(req.body, req.headers['stripe-signature'], secret);
  } catch (error) {
    console.error('Stripe webhook signature check failed:', error.message);
    return res.status(400).send(`Webhook Error: ${error.message}`);
  }

  try {
    if (event.type === 'checkout.session.completed' || event.type === 'checkout.session.async_payment_succeeded') {
      await markPaidFromSession(event.data.object);
    }
    // A refund that was still pending (e.g. FPX) finished or failed.
    if (event.type === 'refund.updated' || event.type === 'charge.refund.updated') {
      await applyRefundUpdate(event.data.object);
    }
    return res.json({ received: true });
  } catch (error) {
    console.error('Stripe webhook handling failed:', error.message);
    return res.status(500).send('Webhook handling failed');
  }
};

module.exports = router;
module.exports.webhookHandler = webhookHandler;
