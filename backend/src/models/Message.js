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
    // 'text' messages carry `text`; 'location' messages carry `location`.
    type: {
      type: String,
      enum: ['text', 'location'],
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
