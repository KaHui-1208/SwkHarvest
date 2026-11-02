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
    type: {
      type: String,
      enum: ['text', 'location', 'deal'],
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
      respondedAt: { type: Date },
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
