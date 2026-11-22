const User = require('../models/User');
const Notification = require('../models/Notification');
const { getMessaging } = require('../config/firebase');

// Errors meaning the phone's token is no longer valid (app uninstalled,
// logged out, token replaced): the token is removed from the user.
const DEAD_TOKEN_ERRORS = new Set([
  'messaging/registration-token-not-registered',
  'messaging/invalid-registration-token',
  'messaging/invalid-argument',
]);

// Sends a phone push for an in-app notification to every device the user is
// logged in on. Never throws.
const sendPush = async (userEmail, notification) => {
  try {
    const messaging = getMessaging();
    if (!messaging) return;
    const user = await User.findOne({ email: userEmail }).select('+pushTokens');
    const tokens = (user && user.pushTokens) || [];
    if (!tokens.length) return;

    const unread = await Notification.countDocuments({ userEmail, isRead: false });
    const result = await messaging.sendEachForMulticast({
      tokens,
      notification: {
        title: notification.title,
        body: notification.message || '',
      },
      // Read by the app when the push is tapped.
      data: {
        notificationId: String(notification._id),
        target: notification.target || '',
        type: notification.type || 'info',
      },
      android: {
        priority: 'high',
        // One push per notification: a grouped chat notification replaces
        // the earlier push for the same chat instead of stacking up.
        collapseKey: notification.groupKey || undefined,
        notification: {
          channelId: 'swkharvest_updates',
          tag: notification.groupKey || String(notification._id),
          notificationCount: unread,
        },
      },
      apns: { payload: { aps: { badge: unread, sound: 'default' } } },
    });

    const dead = result.responses
      .map((r, i) => (!r.success && r.error && DEAD_TOKEN_ERRORS.has(r.error.code) ? tokens[i] : null))
      .filter(Boolean);
    if (dead.length) await User.updateOne({ email: userEmail }, { $pull: { pushTokens: { $in: dead } } });
  } catch (error) {
    console.error('Push failed:', error.message);
  }
};

module.exports = { sendPush };
