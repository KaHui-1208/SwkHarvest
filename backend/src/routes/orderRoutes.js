const express = require('express');

const Order = require('../models/Order');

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
  status: order.status,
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

module.exports = router;
module.exports.publicOrder = publicOrder;
module.exports.createOrderFromDeal = createOrderFromDeal;
