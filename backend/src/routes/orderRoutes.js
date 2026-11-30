const express = require('express');

const mongoose = require('mongoose');

const Order = require('../models/Order');
const Listing = require('../models/Listing');
const User = require('../models/User');
const { quoteDelivery, deliveryOptions, FareError, ESCROW_FEE } = require('../utils/deliveryFare');
const { notify, rm } = require('../utils/notify');
const { isListingExpired } = require('../utils/listingExpiry');
const { requireVerified } = require('../utils/verification');
const { normalisePhone } = require('../utils/phone');
const { CANCEL_REASONS, CANCELLED, checkCancel, needsRefund } = require('../utils/orderCancel');
const { refundOrder } = require('../utils/refund');
const { getStripe } = require('../config/stripe');

// Account phone numbers by email, for orders placed before phones were saved
// on the order.
const phonesByEmail = async (emails) => {
  const users = await User.find({ email: { $in: [...new Set(emails.filter(Boolean))] } }).select('email phoneNumber');
  return new Map(users.map((u) => [u.email, u.phoneNumber || '']));
};

const router = express.Router();

// SwkHarvest's cut of an order. Older orders have no platformFee: there the
// whole service fee was the platform's.
const platformFeeOf = (order) => (order.platformFee == null ? Number(order.serviceFee || 0) : order.platformFee);

// Shape a Mongo order document the way the app's UI expects.
const publicOrder = (order) => ({
  id: order._id,
  orderNumber: order.orderNumber,
  item: order.item,
  quantity: order.quantity,
  unit: order.unit,
  pricePerUnit: order.pricePerUnit,
  totalPrice: order.totalPrice,
  method: order.method,
  date: order.date,
  deliveryAddress: order.deliveryAddress,
  deliveryLat: order.deliveryLat,
  deliveryLng: order.deliveryLng,
  pickupLocation: order.pickupLocation,
  pickupLat: order.pickupLat,
  pickupLng: order.pickupLng,
  serviceFee: order.serviceFee,
  platformFee: platformFeeOf(order),
  deliveryFare: order.deliveryFare || null,
  source: order.source,
  listingId: order.listing,
  status: order.status,
  // Older orders have no history yet: they started as Preparing when created.
  statusHistory:
    order.statusHistory && order.statusHistory.length
      ? order.statusHistory
      : [{ status: 'Preparing', at: order.createdAt, by: '' }],
  proofImage: order.proofImage || null,
  proofAt: order.proofAt,
  paymentStatus: order.paymentStatus || 'unpaid',
  paymentOption: order.paymentOption || 'online',
  checkoutStatus: order.checkoutStatus || 'confirmed',
  checkoutConfirmedAt: order.checkoutConfirmedAt || null,
  paidAt: order.paidAt,
  amountPaid: order.amountPaid,
  paymentMethod: order.paymentMethod || '',
  sellerPayment: order.sellerPayment || 'none',
  sellerAmount: order.sellerAmount || 0,
  sellerPaymentReleasedAt: order.sellerPaymentReleasedAt,
  cancelReason: order.cancelReason || '',
  cancelNote: order.cancelNote || '',
  cancelledAt: order.cancelledAt || null,
  cancelledBy: order.cancelledBy || '',
  refundStatus: order.refundStatus || 'none',
  refundAmount: order.refundAmount || 0,
  refundRequestedAt: order.refundRequestedAt || null,
  refundedAt: order.refundedAt || null,
  sellerRating: order.sellerRating,
  sellerFeedback: order.sellerFeedback || '',
  sellerReviewedAt: order.sellerReviewedAt,
  buyerRating: order.buyerRating,
  buyerFeedback: order.buyerFeedback || '',
  buyerReviewedAt: order.buyerReviewedAt,
  sellerEmail: order.sellerEmail,
  sellerName: order.sellerName,
  buyerEmail: order.buyerEmail,
  buyerName: order.buyerName,
  buyerPhone: order.buyerPhone || '',
  sellerPhone: order.sellerPhone || '',
  createdAt: order.createdAt,
});

// Who sells and who buys in a chat deal: the proposer is the seller unless
// they said they are buying (deal.proposerRole 'buyer').
const dealSides = (message, responderEmail) =>
  message.deal && message.deal.proposerRole === 'buyer'
    ? { sellerEmail: responderEmail, buyerEmail: message.senderEmail }
    : { sellerEmail: message.senderEmail, buyerEmail: responderEmail };

// Creates the order for an accepted deal message. Safe to call twice for the
// same deal: the existing order is returned instead of a duplicate.
// [responderEmail] is the person who accepted the deal.
const createOrderFromDeal = async ({ message, conversationId, responderEmail, names }) => {
  const existing = await Order.findOne({ dealMessage: message._id });
  if (existing) return existing;

  const { deal } = message;
  const { sellerEmail, buyerEmail } = dealSides(message, responderEmail);
  const phones = await phonesByEmail([sellerEmail, buyerEmail]);
  try {
    return await Order.create({
      orderNumber: `ORD-${String(message._id).slice(-6).toUpperCase()}`,
      item: deal.item || 'Produce',
      quantity: deal.quantity,
      unit: deal.unit,
      pricePerUnit: deal.pricePerUnit,
      totalPrice: deal.totalPrice,
      method: deal.method,
      date: deal.date,
      sellerEmail,
      sellerName: names.get(sellerEmail) || sellerEmail,
      buyerEmail,
      buyerName: names.get(buyerEmail) || buyerEmail,
      sellerPhone: phones.get(sellerEmail) || '',
      buyerPhone: phones.get(buyerEmail) || '',
      conversation: conversationId,
      dealMessage: message._id,
      // The buyer chooses payment and delivery address in the chat next.
      checkoutStatus: 'pending',
    });
  } catch (error) {
    // Lost a race with another request for the same deal.
    if (error.code === 11000) return Order.findOne({ dealMessage: message._id });
    throw error;
  }
};

// GET /api/orders?email=me@example.com
// Every order the user is part of, newest first. The app splits them into
// sales (sellerEmail === me) and purchases (buyerEmail === me).
router.get('/', async (req, res) => {
  try {
    const email = req.query.email ? String(req.query.email).toLowerCase().trim() : '';
    if (!email) {
      return res.status(400).json({ success: false, message: 'email is required' });
    }

    const orders = await Order.find({ $or: [{ sellerEmail: email }, { buyerEmail: email }] }).sort({
      createdAt: -1,
    });

    // Older orders have no phone numbers saved: use the account numbers.
    const missing = orders.filter((o) => !o.buyerPhone || !o.sellerPhone);
    const phones = missing.length
      ? await phonesByEmail(missing.flatMap((o) => [o.buyerEmail, o.sellerEmail]))
      : new Map();
    return res.json({
      success: true,
      orders: orders.map((o) => ({
        ...publicOrder(o),
        buyerPhone: o.buyerPhone || phones.get(o.buyerEmail) || '',
        sellerPhone: o.sellerPhone || phones.get(o.sellerEmail) || '',
      })),
    });
  } catch (error) {
    console.error('Fetch orders failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to load orders, please try again' });
  }
});

// GET /api/orders/delivery-options
// Vehicle sizes, additional services and mileage rule for the checkout screen.
router.get('/delivery-options', (req, res) => res.json({ success: true, ...deliveryOptions() }));

// The seller's farm pin, the start point of a delivery.
const farmPinOf = (listing) => ({ lat: listing.pickupLat, lng: listing.pickupLng });

// POST /api/orders/delivery-quote
// Body: { listingId, deliveryLat, deliveryLng, services: [id] }
// The vehicle is the seller's own, set on the listing.
// Returns { quote } with the fee breakdown, so the buyer sees the price before
// ordering. The order itself is priced again on the server when placed.
router.post('/delivery-quote', async (req, res) => {
  try {
    const listingId = req.body.listingId ? String(req.body.listingId) : '';
    if (!mongoose.isValidObjectId(listingId)) {
      return res.status(400).json({ success: false, message: 'A valid listingId is required' });
    }
    const listing = await Listing.findById(listingId).select('pickupLat pickupLng deliveryVehicle');
    if (!listing) {
      return res.status(404).json({ success: false, message: 'This listing is no longer available' });
    }
    const quote = await quoteDelivery({
      from: farmPinOf(listing),
      to: { lat: req.body.deliveryLat, lng: req.body.deliveryLng },
      vehicle: listing.deliveryVehicle,
      services: req.body.services,
    });
    return res.json({ success: true, quote });
  } catch (error) {
    if (error instanceof FareError) return res.status(400).json({ success: false, message: error.message });
    console.error('Delivery quote failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not work out the delivery fee, please try again' });
  }
});

// POST /api/orders
// Body: { buyerEmail, buyerName?, listingId, quantity,
//         method: 'delivery' | 'collection', deliveryAddress?,
//         deliveryLat?, deliveryLng?, services?,
//         paymentOption?: 'online' | 'cash' }
// The method must be one the listing offers. Delivery needs an address, a map
// pin; its Logistics & Escrow Fee is worked out here from the seller's
// vehicle (see utils/deliveryFare.js). Self-pickup has no fee.
// Places an order on a marketplace listing. Price and seller come from the
// listing in the database (not from the app), and the listing's stock is
// reduced so it can't be oversold.
router.post('/', async (req, res) => {
  try {
    // Only verified accounts (MyKad + face, or SSM) can buy.
    if (!requireVerified(req, res, 'buy')) return;
    const buyerEmail = req.body.buyerEmail ? String(req.body.buyerEmail).toLowerCase().trim() : '';
    const listingId = req.body.listingId ? String(req.body.listingId) : '';
    const quantity = Number(req.body.quantity);
    const deliveryAddress = req.body.deliveryAddress ? String(req.body.deliveryAddress).trim() : '';
    // Optional map pin for the delivery address; kept only when both are valid.
    const pinLat = Number(req.body.deliveryLat);
    const pinLng = Number(req.body.deliveryLng);
    const hasDeliveryPin =
      req.body.deliveryLat != null && req.body.deliveryLat !== '' &&
      req.body.deliveryLng != null && req.body.deliveryLng !== '' &&
      Number.isFinite(pinLat) && Number.isFinite(pinLng) &&
      Math.abs(pinLat) <= 90 && Math.abs(pinLng) <= 180;
    const method = req.body.method ? String(req.body.method) : 'delivery';
    const paymentOption = req.body.paymentOption ? String(req.body.paymentOption) : 'online';

    if (!buyerEmail) {
      return res.status(400).json({ success: false, message: 'buyerEmail is required' });
    }
    if (!mongoose.isValidObjectId(listingId)) {
      return res.status(400).json({ success: false, message: 'A valid listingId is required' });
    }
    if (!Number.isFinite(quantity) || quantity <= 0) {
      return res.status(400).json({ success: false, message: 'Quantity must be more than 0' });
    }
    if (method !== 'delivery' && method !== 'collection') {
      return res.status(400).json({ success: false, message: "method must be 'delivery' or 'collection'" });
    }
    if (paymentOption !== 'online' && paymentOption !== 'cash') {
      return res.status(400).json({ success: false, message: "paymentOption must be 'online' or 'cash'" });
    }
    if (method === 'delivery' && !deliveryAddress) {
      return res.status(400).json({ success: false, message: 'Please enter a delivery address' });
    }
    // The number the seller calls on arrival / when the order is ready.
    const contactPhone = req.body.contactPhone ? normalisePhone(req.body.contactPhone) : null;
    if (req.body.contactPhone && !contactPhone) {
      return res.status(400).json({ success: false, message: 'Enter a valid Malaysian phone number (+60) so the seller can call you' });
    }

    const listing = await Listing.findById(listingId);
    if (!listing) {
      return res.status(404).json({ success: false, message: 'This listing is no longer available' });
    }
    if (isListingExpired(listing)) {
      return res.status(410).json({ success: false, message: 'This limited-time listing has ended' });
    }
    if (listing.farmerEmail === buyerEmail) {
      return res.status(403).json({ success: false, message: 'You cannot order your own listing' });
    }
    // Same defaults as the listing API: pickup on unless turned off, delivery off unless turned on.
    if (method === 'delivery' && listing.offersDelivery !== true) {
      return res.status(400).json({ success: false, message: 'This seller does not offer delivery' });
    }
    if (method === 'collection' && listing.offersSelfPickup === false) {
      return res.status(400).json({ success: false, message: 'This seller does not offer self-pickup' });
    }

    // Price the delivery before reserving stock (it may call the routing service).
    let fare = null;
    if (method === 'delivery') {
      try {
        fare = await quoteDelivery({
          from: farmPinOf(listing),
          to: hasDeliveryPin ? { lat: pinLat, lng: pinLng } : null,
          vehicle: listing.deliveryVehicle,
          services: req.body.services,
        });
      } catch (error) {
        if (error instanceof FareError) return res.status(400).json({ success: false, message: error.message });
        throw error;
      }
    }
    const serviceFee = fare ? fare.total : 0;
    // The seller delivers, so the fee is theirs minus SwkHarvest's escrow fee
    // (online payments only; cash goes straight to the seller).
    const platformFee = fare && paymentOption === 'online' ? Math.min(ESCROW_FEE, serviceFee) : 0;

    // Reserve the stock atomically so two buyers can't take the same produce.
    const reserved = await Listing.findOneAndUpdate(
      { _id: listing._id, stock: { $gte: quantity } },
      { $inc: { stock: -quantity } },
      { new: true }
    );
    if (!reserved) {
      return res.status(409).json({
        success: false,
        message: `Only ${listing.stock} kg of ${listing.name} is left in stock`,
      });
    }

    const buyer = await User.findOne({ email: buyerEmail }).select('name phoneNumber');
    const seller = await User.findOne({ email: listing.farmerEmail }).select('phoneNumber');
    const pricePerUnit = listing.price || 0;
    const subtotal = Math.round(quantity * pricePerUnit * 100) / 100;
    const _id = new mongoose.Types.ObjectId();

    let order;
    try {
      order = await Order.create({
        _id,
        orderNumber: `ORD-${String(_id).slice(-6).toUpperCase()}`,
        item: listing.name,
        quantity,
        unit: 'kg',
        pricePerUnit,
        serviceFee,
        platformFee,
        deliveryFare: fare,
        paymentOption,
        totalPrice: Math.round((subtotal + serviceFee) * 100) / 100,
        method,
        deliveryAddress: method === 'delivery' ? deliveryAddress : '',
        deliveryLat: method === 'delivery' && hasDeliveryPin ? pinLat : null,
        deliveryLng: method === 'delivery' && hasDeliveryPin ? pinLng : null,
        // Snapshot the pickup point so later listing edits don't change it.
        pickupLocation: method === 'collection' ? listing.pickupAddress || listing.location || '' : '',
        pickupLat: method === 'collection' ? listing.pickupLat : null,
        pickupLng: method === 'collection' ? listing.pickupLng : null,
        sellerEmail: listing.farmerEmail,
        sellerName: listing.farmerName,
        buyerEmail,
        buyerName: (buyer && buyer.name) || req.body.buyerName || buyerEmail,
        buyerPhone: contactPhone || (buyer && buyer.phoneNumber) || '',
        sellerPhone: (seller && seller.phoneNumber) || '',
        source: 'marketplace',
        listing: listing._id,
        // Free / donated produce with self-pickup costs nothing, so there is
        // no payment step: the seller can start straight away.
        ...(paymentOption === 'online' && subtotal + serviceFee <= 0
          ? {
              paymentStatus: 'paid',
              paidAt: new Date(),
              amountPaid: 0,
              paymentMethod: 'Free - no payment needed',
              sellerPayment: 'held',
            }
          : {}),
      });
    } catch (error) {
      // Give the stock back if the order couldn't be saved.
      await Listing.updateOne({ _id: listing._id }, { $inc: { stock: quantity } });
      throw error;
    }

    const qtyText = `${Number.isInteger(quantity) ? quantity : quantity.toFixed(2)} kg ${order.item}`;
    await notify(order.sellerEmail, {
      type: 'order',
      target: 'orders',
      title: paymentOption === 'cash' ? 'New Cash Order' : 'New Order',
      message:
        paymentOption === 'cash'
          ? `${order.buyerName} ordered ${qtyText} (${order.orderNumber}), paying ${rm(order.totalPrice)} in cash ${method === 'delivery' ? 'on delivery' : 'at pickup'}. You can start preparing it.`
          : `${order.buyerName} ordered ${qtyText} (${order.orderNumber}) for ${rm(order.totalPrice)}. Waiting for their online payment before you start.`,
    });

    return res.status(201).json({ success: true, order: publicOrder(order) });
  } catch (error) {
    console.error('Create order failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to place the order, please try again' });
  }
});

// What the seller receives for an order, in RM: the total minus SwkHarvest's
// escrow fee (the seller keeps the delivery fee, since they deliver).
const sellerShareOf = (order) =>
  Math.round(Math.max(0, Number(order.totalPrice || 0) - platformFeeOf(order)) * 100) / 100;

// The order of fulfilment steps for each method.
//   delivery:   ... -> Arrived (seller, photo) -> Received (buyer confirms)
//   collection: ... -> Picked Up (buyer, photo)
// The seller's payment stays held until the buyer confirms with the last step,
// so for delivery both sides confirm: the seller with "Arrived", the buyer with
// "Received".
const STATUS_FLOW = {
  delivery: ['Preparing', 'Ready to Deliver', 'On the Way', 'Arrived', 'Received'],
  collection: ['Preparing', 'Ready for Pickup', 'Picked Up'],
};
// Cash orders end with the seller confirming the cash was collected, so both
// sides confirm the hand-over of goods and money.
const CASH_STEP = 'Cash Collected';
const isCash = (order) => order.paymentOption === 'cash';
const flowOf = (order) => {
  const flow = STATUS_FLOW[order.method] || STATUS_FLOW.delivery;
  return isCash(order) ? [...flow, CASH_STEP] : flow;
};
// True once the order has finished its last step.
const isCompleted = (order) => order.status === 'Delivered' || flowOf(order).slice(-1)[0] === order.status;
// Steps that need a camera photo as proof.
const PHOTO_STEPS = ['Arrived', 'Picked Up'];
// Steps the buyer does; the seller does every other step.
const BUYER_STEPS = ['Received', 'Picked Up'];

// Tells the other side of an order that it moved to [status].
const notifyStatusChange = async (order, status) => {
  const ref = `${order.item} (${order.orderNumber})`;
  const cash = isCash(order);
  const rateNote = isCompleted(order) ? ' Please rate your trade partner in Orders > History.' : '';
  const toBuyer = (title, message, type = 'order') => notify(order.buyerEmail, { title, message, type, target: 'orders' });
  const toSeller = (title, message, type = 'order') => notify(order.sellerEmail, { title, message, type, target: 'orders' });

  switch (status) {
    case 'Ready to Deliver':
      return toBuyer('Order Packed', `${order.sellerName || 'The seller'} has packed ${ref} and will send it out soon.`, 'info');
    case 'On the Way':
      return toBuyer('Order On the Way', `${order.sellerName || 'The seller'} is delivering ${ref} to you.`);
    case 'Arrived':
      return toBuyer(
        'Order Arrived - Please Confirm',
        cash
          ? `${ref} has arrived. Check it, pay ${rm(order.totalPrice)} in cash, then tap "Confirm Received & Cash Paid".`
          : `${ref} has arrived. Check it, then tap "Confirm Order Received" to release the payment to the seller.`,
        'alert'
      );
    case 'Ready for Pickup':
      return toBuyer(
        'Ready for Pickup',
        `${ref} is ready to collect at ${order.pickupLocation || 'the farm'}.${cash ? ` Bring ${rm(order.totalPrice)} in cash.` : ''}`
      );
    case 'Received':
    case 'Picked Up': {
      const what = status === 'Received' ? 'received' : 'picked up';
      if (cash) {
        return toSeller(
          'Confirm Cash Collected',
          `${order.buyerName || 'The buyer'} ${what} ${ref} and says they paid ${rm(order.totalPrice)} in cash. Tap "Confirm Cash Collected" once you have it.`,
          'alert'
        );
      }
      return toSeller(
        'Payment Released',
        `${order.buyerName || 'The buyer'} ${what} ${ref}. ${rm(order.sellerAmount)} has been released to you.${rateNote}`,
        'success'
      );
    }
    case 'Cash Collected':
      return toBuyer('Order Completed', `${order.sellerName || 'The seller'} confirmed your cash payment for ${ref}.${rateNote}`, 'success');
    default:
      return undefined;
  }
};

// PATCH /api/orders/:id/status
// Body: { email, status, proofImage? }
// Moves an order to its next step. Steps can't be skipped or undone.
// "Arrived" and "Picked Up" need a camera photo as proof, sent as a base64
// image data URL. The buyer confirms "Received" (delivery) and "Picked Up"
// (self-pickup); that last step releases the seller's held payment.
router.patch('/:id/status', async (req, res) => {
  try {
    if (!requireVerified(req, res, 'update orders')) return;
    const email = req.body.email ? String(req.body.email).toLowerCase().trim() : '';
    const nextStatus = req.body.status ? String(req.body.status) : '';
    const proofImage = req.body.proofImage ? String(req.body.proofImage) : '';

    if (!email) {
      return res.status(400).json({ success: false, message: 'email is required' });
    }
    if (!mongoose.isValidObjectId(req.params.id)) {
      return res.status(404).json({ success: false, message: 'Order not found' });
    }

    const order = await Order.findById(req.params.id);
    if (!order) {
      return res.status(404).json({ success: false, message: 'Order not found' });
    }
    if (order.sellerEmail !== email && order.buyerEmail !== email) {
      return res.status(403).json({ success: false, message: 'You are not part of this order' });
    }
    if (order.status === CANCELLED) {
      return res.status(409).json({ success: false, message: 'This order was cancelled by the buyer' });
    }

    const flow = flowOf(order);
    const current = flow.indexOf(order.status);
    const expected = flow[current + 1];
    if (!expected) {
      return res.status(409).json({ success: false, message: `This order is already ${order.status}` });
    }
    if (nextStatus !== expected) {
      return res.status(400).json({ success: false, message: `The next step for this order is "${expected}"` });
    }

    const isFinal = current + 1 === flow.length - 1;
    const needsPhoto = PHOTO_STEPS.includes(expected);

    // A deal order waits for the buyer to choose payment and address first.
    if (order.checkoutStatus === 'pending') {
      return res.status(409).json({
        success: false,
        message: 'Waiting for the buyer to choose a payment method and delivery address in the chat',
      });
    }

    // Nothing is prepared, sent out or handed over before the buyer has paid
    // online. Cash orders are paid at the hand-over instead.
    if (!isCash(order) && order.paymentStatus !== 'paid') {
      return res.status(409).json({ success: false, message: "Waiting for the buyer's payment before this order can continue" });
    }

    const actor = BUYER_STEPS.includes(expected) ? 'buyer' : 'seller';
    if ((actor === 'buyer' ? order.buyerEmail : order.sellerEmail) !== email) {
      return res.status(403).json({
        success: false,
        message:
          actor === 'buyer'
            ? expected === 'Received'
              ? 'Only the buyer can confirm the order was received'
              : 'Only the buyer can confirm the pickup'
            : `Only the seller can mark this order as ${expected}`,
      });
    }
    if (needsPhoto && !/^data:image\/[a-z+.-]+;base64,/i.test(proofImage)) {
      return res.status(400).json({ success: false, message: 'A photo is required as proof for this step' });
    }

    const now = new Date();
    const update = {
      $set: { status: nextStatus },
      $push: { statusHistory: { status: nextStatus, at: now, by: email } },
    };
    if (needsPhoto) {
      update.$set.proofImage = proofImage;
      update.$set.proofAt = now;
    }
    if (isFinal && isCash(order)) {
      // Seller confirmed the buyer's cash: the whole amount went to the seller.
      Object.assign(update.$set, {
        paymentStatus: 'paid',
        paidAt: now,
        amountPaid: order.totalPrice,
        paymentMethod: 'Cash',
        sellerPayment: 'released',
        sellerPaymentReleasedAt: now,
        sellerAmount: order.totalPrice,
      });
    } else if (isFinal) {
      // The buyer confirmed they have the goods: release the seller's held payment.
      update.$set.sellerPayment = 'released';
      update.$set.sellerPaymentReleasedAt = now;
      update.$set.sellerAmount = sellerShareOf(order);
    }

    // Older orders may have no history; record the Preparing step first.
    if (!order.statusHistory || order.statusHistory.length === 0) {
      update.$push.statusHistory = {
        $each: [
          { status: 'Preparing', at: order.createdAt, by: '' },
          { status: nextStatus, at: now, by: email },
        ],
      };
    }

    // Only apply if nobody changed the status in the meantime.
    const updated = await Order.findOneAndUpdate({ _id: order._id, status: order.status }, update, { new: true });
    if (!updated) {
      return res.status(409).json({ success: false, message: 'This order was just updated, please refresh' });
    }

    await notifyStatusChange(updated, nextStatus);

    return res.json({ success: true, order: publicOrder(updated) });
  } catch (error) {
    console.error('Update order status failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to update the order, please try again' });
  }
});


// GET /api/orders/cancel-reasons
// The reasons a buyer can choose from when cancelling.
router.get('/cancel-reasons', (req, res) => res.json({ success: true, reasons: CANCEL_REASONS }));

// A cancelled order may still have an open Stripe payment page. Close it so it
// can't be paid any more. If the buyer paid on it just before cancelling (and
// the payment wasn't recorded yet), record that payment so it gets refunded.
const closeCheckoutSession = async (order) => {
  const stripe = getStripe();
  if (!stripe || !order.stripeSessionId || order.paymentStatus === 'paid') return order;
  try {
    const session = await stripe.checkout.sessions.retrieve(order.stripeSessionId);
    if (session.status === 'open') {
      await stripe.checkout.sessions.expire(session.id);
      return order;
    }
    if (session.payment_status === 'paid' && session.payment_intent) {
      const paymentIntentId = typeof session.payment_intent === 'string' ? session.payment_intent : session.payment_intent.id;
      const paid = await Order.findOneAndUpdate(
        { _id: order._id, paymentStatus: { $ne: 'paid' } },
        {
          $set: {
            paymentStatus: 'paid',
            paidAt: new Date(),
            amountPaid: (session.amount_total || 0) / 100,
            stripePaymentIntentId: paymentIntentId,
          },
        },
        { new: true }
      );
      return paid || Order.findById(order._id);
    }
  } catch (error) {
    // The payment page expires by itself within 30 minutes anyway.
    console.error(`Closing checkout for order ${order.orderNumber} failed:`, error.message);
  }
  return order;
};

// POST /api/orders/:id/cancel
// Body: { email, reason, note? }
// The buyer cancels their order while it is still 'Preparing'. The reason is
// one of CANCEL_REASONS ('Other' needs a note) and is shown to the seller.
// Reserved marketplace stock goes back on the listing, and an online payment
// is refunded in full through Stripe.
// Calling it again on a cancelled order whose refund failed retries the refund.
router.post('/:id/cancel', async (req, res) => {
  try {
    const email = req.body.email ? String(req.body.email).toLowerCase().trim() : '';
    const reason = req.body.reason ? String(req.body.reason).trim() : '';
    const note = req.body.note ? String(req.body.note).trim() : '';

    if (!email) {
      return res.status(400).json({ success: false, message: 'email is required' });
    }
    if (!mongoose.isValidObjectId(req.params.id)) {
      return res.status(404).json({ success: false, message: 'Order not found' });
    }
    const order = await Order.findById(req.params.id);

    // Retry a refund that didn't go through the first time.
    if (order && order.status === CANCELLED && order.buyerEmail === email && order.refundStatus === 'failed') {
      const retried = await refundOrder(order);
      return res.json({ success: true, order: publicOrder(retried) });
    }

    const problem = checkCancel(order, email, reason, note);
    if (problem) {
      return res.status(problem.status).json({ success: false, message: problem.message });
    }

    const now = new Date();
    // Only cancel if the seller hasn't moved the order on in the meantime.
    let cancelled = await Order.findOneAndUpdate(
      { _id: order._id, status: order.status },
      {
        $set: {
          status: CANCELLED,
          cancelReason: reason,
          cancelNote: note,
          cancelledAt: now,
          cancelledBy: email,
          sellerPayment: 'none',
          sellerAmount: 0,
        },
        $push: { statusHistory: { status: CANCELLED, at: now, by: email } },
      },
      { new: true }
    );
    if (!cancelled) {
      return res.status(409).json({ success: false, message: 'The seller just updated this order, please refresh' });
    }

    // Put the reserved produce back on sale.
    if (cancelled.listing) {
      await Listing.updateOne({ _id: cancelled.listing }, { $inc: { stock: cancelled.quantity } });
    }

    cancelled = await closeCheckoutSession(cancelled);
    const refunding = needsRefund(cancelled);

    const ref = `${cancelled.item} (${cancelled.orderNumber})`;
    const why = note ? `${reason} - "${note}"` : reason;
    await notify(cancelled.sellerEmail, {
      type: 'alert',
      target: 'orders',
      title: 'Order Cancelled',
      message: `${cancelled.buyerName || 'The buyer'} cancelled ${ref}. Reason: ${why}. ${
        refunding ? 'Their payment is being refunded. ' : ''
      }You don't need to prepare it${cancelled.listing ? ', and the stock is back on your listing' : ''}.`,
    });
    if (!refunding) {
      await notify(cancelled.buyerEmail, {
        type: 'info',
        target: 'orders',
        title: 'Order Cancelled',
        message: `You cancelled ${ref}. No payment was taken, so there is nothing to refund.`,
      });
    }

    // Refund last: the order is already cancelled, so the seller can't start it.
    const updated = refunding ? await refundOrder(cancelled) : cancelled;
    return res.json({ success: true, order: publicOrder(updated) });
  } catch (error) {
    console.error('Cancel order failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to cancel the order, please try again' });
  }
});

// Average of `field` over the orders matching `match`, as { rating, ratingCount }.
const averageRating = async (match, field) => {
  const [result] = await Order.aggregate([
    { $match: { ...match, [field]: { $ne: null } } },
    { $group: { _id: null, avg: { $avg: `$${field}` }, count: { $sum: 1 } } },
  ]);
  if (!result) return { rating: null, ratingCount: 0 };
  return { rating: Math.round(result.avg * 10) / 10, ratingCount: result.count };
};

// POST /api/orders/:id/review
// Body: { email, rating (1-5), feedback }
// Once an order is completed, the buyer reviews the seller and the seller
// reviews the buyer, each once. The reviewed user's account rating (and, for
// marketplace orders, the listing's rating) is recalculated from all their
// order reviews.
router.post('/:id/review', async (req, res) => {
  try {
    if (!requireVerified(req, res, 'leave reviews')) return;
    const email = req.body.email ? String(req.body.email).toLowerCase().trim() : '';
    const rating = Number(req.body.rating);
    const feedback = req.body.feedback ? String(req.body.feedback).trim() : '';

    if (!email) {
      return res.status(400).json({ success: false, message: 'email is required' });
    }
    if (!Number.isInteger(rating) || rating < 1 || rating > 5) {
      return res.status(400).json({ success: false, message: 'Rating must be a whole number from 1 to 5' });
    }
    if (!feedback) {
      return res.status(400).json({ success: false, message: 'Please write some feedback' });
    }
    if (feedback.length > 1000) {
      return res.status(400).json({ success: false, message: 'Feedback must be 1000 characters or fewer' });
    }
    if (!mongoose.isValidObjectId(req.params.id)) {
      return res.status(404).json({ success: false, message: 'Order not found' });
    }

    const order = await Order.findById(req.params.id);
    if (!order) {
      return res.status(404).json({ success: false, message: 'Order not found' });
    }

    // The buyer reviews the seller; the seller reviews the buyer.
    let prefix;
    if (order.buyerEmail === email) prefix = 'seller';
    else if (order.sellerEmail === email) prefix = 'buyer';
    else return res.status(403).json({ success: false, message: 'You are not part of this order' });

    if (!isCompleted(order)) {
      return res.status(409).json({ success: false, message: 'You can review this order once it is completed' });
    }

    // Only the first review counts, even if two taps race.
    const updated = await Order.findOneAndUpdate(
      { _id: order._id, [`${prefix}Rating`]: null },
      {
        $set: {
          [`${prefix}Rating`]: rating,
          [`${prefix}Feedback`]: feedback,
          [`${prefix}ReviewedAt`]: new Date(),
        },
      },
      { new: true }
    );
    if (!updated) {
      return res.status(409).json({ success: false, message: 'You have already reviewed this order' });
    }

    // Refresh the reviewed user's overall rating.
    const reviewedEmail = prefix === 'seller' ? updated.sellerEmail : updated.buyerEmail;
    const userRating = await averageRating({ [`${prefix}Email`]: reviewedEmail }, `${prefix}Rating`);
    await User.updateOne({ email: reviewedEmail }, { $set: userRating });

    const reviewerName = prefix === 'seller' ? updated.buyerName : updated.sellerName;
    await notify(reviewedEmail, {
      type: 'info',
      target: 'orders',
      title: `New ${rating}★ Review`,
      message: `${reviewerName || 'Your trade partner'} rated you ${rating}/5 for ${updated.item} (${updated.orderNumber}): "${feedback.length > 120 ? `${feedback.slice(0, 117)}...` : feedback}"`,
    });

    // A buyer's review of a marketplace order also rates that listing.
    if (prefix === 'seller' && updated.listing) {
      const listingRating = await averageRating({ listing: updated.listing }, 'sellerRating');
      await Listing.updateOne({ _id: updated.listing }, { $set: { rating: listingRating.rating } });
    }

    return res.json({ success: true, order: publicOrder(updated) });
  } catch (error) {
    console.error('Review order failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to save your review, please try again' });
  }
});

module.exports = router;
module.exports.publicOrder = publicOrder;
module.exports.sellerShareOf = sellerShareOf;
module.exports.isCompleted = isCompleted;
module.exports.createOrderFromDeal = createOrderFromDeal;
module.exports.dealSides = dealSides;
