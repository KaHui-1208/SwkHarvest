const mongoose = require('mongoose');

const messageSchema = new mongoose.Schema(
  {
    conversation: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Conversation',
      required: true,
    },
    senderEmail: {
      type: String,
      required: true,
      lowercase: true,
      trim: true,
    },
    // 'text' messages carry `text`; 'location' messages carry `location`;
    // 'deal' messages carry `deal` (a seller's offer the buyer can answer).
    // 'checkout' messages are sent automatically when a deal is accepted:
    // the buyer picks how to pay and where to deliver on it.
    type: {
      type: String,
      enum: ['text', 'location', 'deal', 'checkout'],
      default: 'text',
    },
    text: {
      type: String,
      trim: true,
      default: '',
    },
    location: {
      lat: { type: Number },
      lng: { type: Number },
      // No defaults here, so text messages don't store an empty location.
      label: { type: String, trim: true },
    },
    // No defaults here either, so other messages don't store an empty deal.
    deal: {
      item: { type: String, trim: true },
      // Set when the chat is linked to a sourcing request.
      requestId: { type: mongoose.Schema.Types.ObjectId, ref: 'Request' },
      quantity: { type: Number },
      unit: { type: String, trim: true },
      pricePerUnit: { type: Number },
      totalPrice: { type: Number },
      method: { type: String, enum: ['delivery', 'collection'] },
      date: { type: Date },
      status: { type: String, enum: ['pending', 'accepted', 'rejected'] },
      // Which side the person who SENT the proposal is on. 'seller': "I'm
      // selling this to you"; 'buyer': "I want to buy this from you".
      // Older deals have none and count as 'seller'.
      proposerRole: { type: String, enum: ['seller', 'buyer'] },
      respondedAt: { type: Date },
    },
    // No defaults, so other messages don't store an empty checkout.
    checkout: {
      order: { type: mongoose.Schema.Types.ObjectId, ref: 'Order' },
      orderNumber: { type: String },
      item: { type: String },
      totalPrice: { type: Number },
      method: { type: String, enum: ['delivery', 'collection'] },
      date: { type: Date },
      buyerEmail: { type: String, lowercase: true, trim: true },
      status: { type: String, enum: ['pending', 'confirmed'] },
      paymentOption: { type: String, enum: ['online', 'cash'] },
      deliveryAddress: { type: String, trim: true },
      deliveryLat: { type: Number },
      deliveryLng: { type: Number },
      confirmedAt: { type: Date },
    },
    // Set when the other participant opens the conversation (blue ticks).
    readAt: {
      type: Date,
      default: null,
    },
  },
  { timestamps: true }
);

messageSchema.index({ conversation: 1, createdAt: 1 });

module.exports = mongoose.model('Message', messageSchema);
