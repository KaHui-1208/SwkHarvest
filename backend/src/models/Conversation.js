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
    // Per participant, keyed by email (only affects that person's view):
    //   archived   moved to their "Archived" list; a new message in the chat
    //              brings it back to the inbox
    //   clearedAt  when they deleted the chat: older messages are hidden
    //              from them, and the chat is hidden until a newer message
    // Messages are never removed (deals and orders point at them, and the
    // other person keeps their copy).
    archived: {
      type: Map,
      of: Boolean,
      default: {},
    },
    clearedAt: {
      type: Map,
      of: Date,
      default: {},
    },
    // When they pinned the chat to the top of their inbox (unset = not
    // pinned). At most MAX_PINNED per person (utils/chatVisibility.js).
    pinnedAt: {
      type: Map,
      of: Date,
      default: {},
    },
  },
  { timestamps: true }
);

conversationSchema.index({ participants: 1 });

module.exports = mongoose.model('Conversation', conversationSchema);
