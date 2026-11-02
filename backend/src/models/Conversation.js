const mongoose = require('mongoose');

// A one-to-one chat thread between two users, identified by email.
const conversationSchema = new mongoose.Schema(
  {
    // Exactly two emails, sorted, so a pair of users always maps to one thread.
    participants: {
      type: [String],
      required: true,
      validate: (v) => Array.isArray(v) && v.length === 2,
    },
    // Display name for each participant, keyed by email.
    names: {
      type: Map,
      of: String,
      default: {},
    },
    lastMessage: {
      type: String,
      default: '',
    },
    lastSenderEmail: {
      type: String,
      default: '',
    },
    lastMessageAt: {
      type: Date,
      default: null,
    },
    // The sourcing request this chat was started from, if any. Deals proposed
    // in the chat are for this request's item. A later request between the
    // same two users replaces it.
    request: {
      id: { type: mongoose.Schema.Types.ObjectId, ref: 'Request' },
      title: { type: String, trim: true },
    },
    // Unread message count for each participant, keyed by email.
    unread: {
      type: Map,
      of: Number,
      default: {},
    },
  },
  { timestamps: true }
);

conversationSchema.index({ participants: 1 });

module.exports = mongoose.model('Conversation', conversationSchema);
