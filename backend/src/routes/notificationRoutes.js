const express = require('express');
const mongoose = require('mongoose');

const Notification = require('../models/Notification');

const router = express.Router();

const normEmail = (v) => (v ? String(v).toLowerCase().trim() : '');

const publicNotification = (n) => ({
  id: n._id,
  title: n.title,
  message: n.message,
  type: n.type,
  target: n.target,
  isRead: n.isRead,
  createdAt: n.createdAt,
});

// GET /api/notifications?email=me@example.com
// The user's latest 50 notifications, newest first, plus the unread count.
router.get('/', async (req, res) => {
  try {
    const email = normEmail(req.query.email);
    if (!email) return res.status(400).json({ success: false, message: 'email is required' });
    const [items, unread] = await Promise.all([
      Notification.find({ userEmail: email }).sort({ createdAt: -1 }).limit(50),
      Notification.countDocuments({ userEmail: email, isRead: false }),
    ]);
    return res.json({ success: true, notifications: items.map(publicNotification), unread });
  } catch (error) {
    console.error('Fetch notifications failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to load notifications' });
  }
});

// PATCH /api/notifications/read-all   Body: { email }
router.patch('/read-all', async (req, res) => {
  try {
    const email = normEmail(req.body.email);
    if (!email) return res.status(400).json({ success: false, message: 'email is required' });
    await Notification.updateMany({ userEmail: email, isRead: false }, { $set: { isRead: true } });
    return res.json({ success: true });
  } catch (error) {
    console.error('Mark all notifications read failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to update notifications' });
  }
});

// PATCH /api/notifications/:id/read   Body: { email }
router.patch('/:id/read', async (req, res) => {
  try {
    const email = normEmail(req.body.email);
    if (!email) return res.status(400).json({ success: false, message: 'email is required' });
    if (!mongoose.isValidObjectId(req.params.id)) {
      return res.status(404).json({ success: false, message: 'Notification not found' });
    }
    // Only the owner can mark their own notification.
    await Notification.updateOne({ _id: req.params.id, userEmail: email }, { $set: { isRead: true } });
    return res.json({ success: true });
  } catch (error) {
    console.error('Mark notification read failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to update notification' });
  }
});

module.exports = router;
