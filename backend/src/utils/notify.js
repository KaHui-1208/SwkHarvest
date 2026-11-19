const Notification = require('../models/Notification');
const { sendPush } = require('./push');

// Creates a notification for a user. Never throws: a failed notification must
// not break the order / chat action that triggered it.
//   notify(email, { title, message, type, target, groupKey })
// With groupKey, an existing UNREAD notification with the same key is updated
// (and moved to the top) instead of adding another one.
const notify = async (email, { title, message = '', type = 'info', target = '', groupKey = '' }) => {
  try {
    const userEmail = email ? String(email).toLowerCase().trim() : '';
    if (!userEmail || !title) return;
    if (groupKey) {
      const updated = await Notification.findOneAndUpdate(
        { userEmail, groupKey, isRead: false },
        { $set: { title, message, type, target, createdAt: new Date() } },
        { new: true, timestamps: false }
      );
      if (updated) {
        sendPush(userEmail, updated); // not awaited: never slows the action down
        return;
      }
    }
    const created = await Notification.create({ userEmail, title, message, type, target, groupKey });
    sendPush(userEmail, created);
  } catch (error) {
    console.error('Notification failed:', error.message);
  }
};

const rm = (n) => `RM ${Number(n || 0).toFixed(2)}`;

module.exports = { notify, rm };
