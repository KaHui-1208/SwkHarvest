const express = require('express');

const mongoose = require('mongoose');

const Order = require('../models/Order');
const Listing = require('../models/Listing');
const User = require('../models/User');

const router = express.Router();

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
  createdAt: order.createdAt,
});

// Creates the order for an accepted deal message. Safe to call twice for the
// same deal: the existing order is returned instead of a duplicate.
const createOrderFromDeal = async ({ message, conversationId, buyerEmail, names }) => {
  const existing = await Order.findOne({ dealMessage: message._id });
  if (existing) return existing;

  const { deal } = message;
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
      sellerEmail: message.senderEmail,
      sellerName: names.get(message.senderEmail) || message.senderEmail,
      buyerEmail,
      buyerName: names.get(buyerEmail) || buyerEmail,
      conversation: conversationId,
      dealMessage: message._id,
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

    return res.json({ success: true, orders: orders.map(publicOrder) });
  } catch (error) {
    console.error('Fetch orders failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to load orders, please try again' });
  }
});

// Logistics & escrow fee charged at marketplace checkout (matches the app).
const MARKETPLACE_SERVICE_FEE = 20;

// POST /api/orders
// Body: { buyerEmail, buyerName?, listingId, quantity,
//         method: 'delivery' | 'collection', deliveryAddress?,
//         deliveryLat?, deliveryLng? }
// The method must be one the listing offers; delivery needs an address.
// Places an order on a marketplace listing. Price and seller come from the
// listing in the database (not from the app), and the listing's stock is
// reduced so it can't be oversold.
router.post('/', async (req, res) => {
  try {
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
    if (method === 'delivery' && !deliveryAddress) {
      return res.status(400).json({ success: false, message: 'Please enter a delivery address' });
    }

    const listing = await Listing.findById(listingId);
    if (!listing) {
      return res.status(404).json({ success: false, message: 'This listing is no longer available' });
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

    const buyer = await User.findOne({ email: buyerEmail }).select('name');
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
        serviceFee: MARKETPLACE_SERVICE_FEE,
        totalPrice: subtotal + MARKETPLACE_SERVICE_FEE,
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
        source: 'marketplace',
        listing: listing._id,
      });
    } catch (error) {
      // Give the stock back if the order couldn't be saved.
      await Listing.updateOne({ _id: listing._id }, { $inc: { stock: quantity } });
      throw error;
    }

    return res.status(201).json({ success: true, order: publicOrder(order) });
  } catch (error) {
    console.error('Create order failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to place the order, please try again' });
  }
});

// The order of fulfilment steps for each method. The last step needs a photo.
const STATUS_FLOW = {
  delivery: ['Preparing', 'Ready to Deliver', 'On the Way', 'Arrived'],
  collection: ['Preparing', 'Ready for Pickup', 'Picked Up'],
};

// PATCH /api/orders/:id/status
// Body: { email, status, proofImage? }
// Moves an order to its next step. Steps can't be skipped or undone, and the
// final step (Arrived / Picked Up) needs a camera photo as proof, sent as a
// base64 image data URL. The seller does every step except self-pickup
// "Picked Up", which the buyer confirms with their own photo.
router.patch('/:id/status', async (req, res) => {
  try {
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

    const flow = STATUS_FLOW[order.method] || STATUS_FLOW.delivery;
    const current = flow.indexOf(order.status);
    const expected = flow[current + 1];
    if (!expected) {
      return res.status(409).json({ success: false, message: `This order is already ${order.status}` });
    }
    if (nextStatus !== expected) {
      return res.status(400).json({ success: false, message: `The next step for this order is "${expected}"` });
    }

    const isFinal = current + 1 === flow.length - 1;

    // Self-pickup: the buyer confirms "Picked Up" with their own photo.
    // Every other step (and delivery "Arrived") is done by the seller.
    const actor = isFinal && order.method === 'collection' ? 'buyer' : 'seller';
    if ((actor === 'buyer' ? order.buyerEmail : order.sellerEmail) !== email) {
      return res.status(403).json({
        success: false,
        message:
          actor === 'buyer'
            ? 'Only the buyer can confirm the pickup'
            : `Only the seller can mark this order as ${expected}`,
      });
    }
    if (isFinal && !/^data:image\/[a-z+.-]+;base64,/i.test(proofImage)) {
      return res.status(400).json({ success: false, message: 'A photo is required as proof for this step' });
    }

    const now = new Date();
    const update = {
      $set: { status: nextStatus },
      $push: { statusHistory: { status: nextStatus, at: now, by: email } },
    };
    if (isFinal) {
      update.$set.proofImage = proofImage;
      update.$set.proofAt = now;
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

    return res.json({ success: true, order: publicOrder(updated) });
  } catch (error) {
    console.error('Update order status failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to update the order, please try again' });
  }
});

// Statuses at which an order has finished every step.
const COMPLETED_STATUSES = ['Arrived', 'Picked Up', 'Delivered'];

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

    if (!COMPLETED_STATUSES.includes(order.status)) {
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
module.exports.createOrderFromDeal = createOrderFromDeal;
