const mongoose = require('mongoose');

// An order created when a buyer accepts a seller's deal proposal in chat.
// The seller sees it under "My Contract", the buyer under "My Order".
const orderSchema = new mongoose.Schema(
  {
    // Short human-readable reference, e.g. ORD-3F9A2C.
    orderNumber: {
      type: String,
      required: true,
      unique: true,
    },
    item: {
      type: String,
      required: true,
      trim: true,
    },
    quantity: {
      type: Number,
      required: true,
    },
    unit: {
      type: String,
      required: true,
    },
    pricePerUnit: {
      type: Number,
      required: true,
    },
    totalPrice: {
      type: Number,
      required: true,
    },
    method: {
      type: String,
      enum: ['delivery', 'collection'],
      required: true,
    },
    // Agreed delivery / collection date.
    date: {
      type: Date,
      required: true,
    },
    status: {
      type: String,
      default: 'Preparing',
    },
    sellerEmail: {
      type: String,
      required: true,
      lowercase: true,
      trim: true,
    },
    sellerName: {
      type: String,
      trim: true,
      default: '',
    },
    buyerEmail: {
      type: String,
      required: true,
      lowercase: true,
      trim: true,
    },
    buyerName: {
      type: String,
      trim: true,
      default: '',
    },
    conversation: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Conversation',
    },
    // The accepted deal message; unique so one deal can't create two orders.
    dealMessage: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Message',
      required: true,
      unique: true,
    },
  },
  { timestamps: true }
);

orderSchema.index({ sellerEmail: 1, createdAt: -1 });
orderSchema.index({ buyerEmail: 1, createdAt: -1 });

module.exports = mongoose.model('Order', orderSchema);
