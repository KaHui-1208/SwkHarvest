const mongoose = require('mongoose');

// An in-app notification for one user (the bell icon). Created by the server
// when something happens that the user should know about: a new order, a
// payment, an order step, a review, a chat message or a deal answer.
const notificationSchema = new mongoose.Schema(
  {
    userEmail: { type: String, required: true, lowercase: true, trim: true },
    title: { type: String, required: true, trim: true },
    message: { type: String, trim: true, default: '' },
    // Matches the icons in the app: 'order', 'success', 'alert' or 'info'.
    type: { type: String, enum: ['order', 'success', 'alert', 'info'], default: 'info' },
    // Where tapping it should take the user in the app: 'orders' or 'chat'.
    target: { type: String, default: '' },
    // Set for notifications that update in place instead of piling up
    // (e.g. one "new messages" notification per chat while it is unread).
    groupKey: { type: String, default: '' },
    isRead: { type: Boolean, default: false },
  },
  { timestamps: true }
);

notificationSchema.index({ userEmail: 1, createdAt: -1 });
notificationSchema.index({ userEmail: 1, groupKey: 1, isRead: 1 });

module.exports = mongoose.model('Notification', notificationSchema);
