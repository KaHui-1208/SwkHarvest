const mongoose = require('mongoose');

// A sourcing request ("I need X") posted to the Sourcing Requests board.
const requestSchema = new mongoose.Schema(
  {
    title: {
      type: String,
      required: true,
      trim: true,
    },
    category: {
      type: String,
      trim: true,
      default: 'Other',
    },
    location: {
      type: String,
      trim: true,
      default: '',
    },
    // Free text so users can write "500kg", "20 crates", "Negotiable", …
    quantity: {
      type: String,
      trim: true,
      default: 'Negotiable',
    },
    // Target maximum price in RM/kg; null when the poster didn't set one.
    maxPrice: {
      type: Number,
      default: null,
    },
    details: {
      type: String,
      trim: true,
      default: '',
    },
    tags: {
      type: [String],
      default: [],
    },
    // Optional sample photo of what's wanted, stored as a URL or base64 data URL.
    imageUrl: {
      type: String,
      default: '',
    },
    // How long the request stays on the board in hours, chosen when posting.
    // (Requests posted before this field existed only have durationDays.)
    durationHours: {
      type: Number,
      default: null,
    },
    durationDays: {
      type: Number,
      default: null,
    },
    // Emergency posts are short-lived (1 hour) and flagged on the board.
    isEmergency: {
      type: Boolean,
      default: false,
    },
    // Requests past this time are hidden from the board.
    expiresAt: {
      type: Date,
      required: true,
    },
    // Poster of the request. No auth/session tokens exist yet, so the user
    // is identified by the account fields already known to the app.
    buyerName: {
      type: String,
      required: true,
      trim: true,
    },
    buyerEmail: {
      type: String,
      required: true,
      lowercase: true,
      trim: true,
    },
  },
  { timestamps: true }
);

module.exports = mongoose.model('Request', requestSchema);
