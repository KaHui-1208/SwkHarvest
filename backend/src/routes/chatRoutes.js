const express = require('express');

const Conversation = require('../models/Conversation');
const Message = require('../models/Message');
const User = require('../models/User');

const router = express.Router();

const normEmail = (value) => (value ? String(value).toLowerCase().trim() : '');

// Shape a conversation from the point of view of `me`.
const publicConversation = (conversation, me) => {
  const other = conversation.participants.find((p) => p !== me) || '';
  return {
    id: conversation._id,
    otherEmail: other,
    otherName: conversation.names.get(other) || other,
    lastMessage: conversation.lastMessage,
    lastSenderEmail: conversation.lastSenderEmail,
    lastMessageAt: conversation.lastMessageAt,
    unreadCount: conversation.unread.get(me) || 0,
  };
};

const publicMessage = (message) => ({
  id: message._id,
  senderEmail: message.senderEmail,
  type: message.type || 'text',
  text: message.text,
  location: message.type === 'location' ? message.location : undefined,
  createdAt: message.createdAt,
  readAt: message.readAt,
});

// Mongo map keys cannot contain '.', which every email has.
const mapKey = (email) => email.replace(/\./g, '․');
const fromKey = (key) => key.replace(/․/g, '.');

// Loads a conversation and checks that `email` takes part in it.
const loadOwnConversation = async (id, email, res) => {
  let conversation;
  try {
    conversation = await Conversation.findById(id);
  } catch (_) {
    conversation = null;
  }
  if (!conversation) {
    res.status(404).json({ success: false, message: 'Conversation not found' });
    return null;
  }
  if (!conversation.participants.includes(email)) {
    res.status(403).json({ success: false, message: 'You are not part of this conversation' });
    return null;
  }
  return conversation;
};

// Maps on the documents are stored with escaped keys; expose plain emails.
const withPlainMaps = (conversation) => {
  const names = new Map();
  conversation.names.forEach((v, k) => names.set(fromKey(k), v));
  const unread = new Map();
  conversation.unread.forEach((v, k) => unread.set(fromKey(k), v));
  return { ...conversation.toObject(), _id: conversation._id, names, unread };
};

// GET /api/chats?email=me@example.com
// Lists every conversation the user takes part in, most recent first.
router.get('/', async (req, res) => {
  try {
    const email = normEmail(req.query.email);
    if (!email) {
      return res.status(400).json({ success: false, message: 'email is required' });
    }

    const conversations = await Conversation.find({ participants: email }).sort({
      lastMessageAt: -1,
      updatedAt: -1,
    });

    return res.json({
      success: true,
      conversations: conversations.map((c) => publicConversation(withPlainMaps(c), email)),
    });
  } catch (error) {
    console.error('Fetch conversations failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to load chats, please try again' });
  }
});

// POST /api/chats/start
// Body: { email, name, otherEmail, otherName? }
// Finds the conversation between the two users, creating it if needed.
router.post('/start', async (req, res) => {
  try {
    const email = normEmail(req.body.email);
    const otherEmail = normEmail(req.body.otherEmail);

    if (!email || !otherEmail) {
      return res.status(400).json({ success: false, message: 'Both users are required' });
    }
    if (email === otherEmail) {
      return res.status(400).json({ success: false, message: 'You cannot chat with yourself' });
    }

    const participants = [email, otherEmail].sort();
    let conversation = await Conversation.findOne({ participants: { $all: participants, $size: 2 } });

    if (!conversation) {
      // Prefer the names on the user accounts; fall back to what the app sent.
      const users = await User.find({ email: { $in: [email, otherEmail] } }).select('name email');
      const nameOf = (e) => users.find((u) => u.email === e)?.name;

      const myName = nameOf(email) || (req.body.name ? String(req.body.name).trim() : email);
      const otherName = nameOf(otherEmail) || (req.body.otherName ? String(req.body.otherName).trim() : '');

      if (!otherName) {
        return res.status(404).json({ success: false, message: 'No user found with that email' });
      }

      conversation = await Conversation.create({
        participants,
        names: { [mapKey(email)]: myName, [mapKey(otherEmail)]: otherName },
        unread: { [mapKey(email)]: 0, [mapKey(otherEmail)]: 0 },
      });
    }

    return res.json({
      success: true,
      conversation: publicConversation(withPlainMaps(conversation), email),
    });
  } catch (error) {
    console.error('Start conversation failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to open chat, please try again' });
  }
});

// GET /api/chats/:id/messages?email=me@example.com
// Returns the conversation's messages, oldest first, and marks the ones sent
// by the other participant as read.
router.get('/:id/messages', async (req, res) => {
  try {
    const email = normEmail(req.query.email);
    if (!email) {
      return res.status(400).json({ success: false, message: 'email is required' });
    }

    const conversation = await loadOwnConversation(req.params.id, email, res);
    if (!conversation) return;

    await Message.updateMany(
      { conversation: conversation._id, senderEmail: { $ne: email }, readAt: null },
      { $set: { readAt: new Date() } }
    );
    if (conversation.unread.get(mapKey(email))) {
      conversation.unread.set(mapKey(email), 0);
      await conversation.save();
    }

    const messages = await Message.find({ conversation: conversation._id }).sort({ createdAt: 1 });

    return res.json({
      success: true,
      conversation: publicConversation(withPlainMaps(conversation), email),
      messages: messages.map(publicMessage),
    });
  } catch (error) {
    console.error('Fetch messages failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to load messages, please try again' });
  }
});

// POST /api/chats/:id/messages
// Body: { email, text } or { email, type: 'location', location: { lat, lng, label } }
router.post('/:id/messages', async (req, res) => {
  try {
    const email = normEmail(req.body.email);
    const isLocation = req.body.type === 'location';
    const text = req.body.text ? String(req.body.text).trim() : '';

    if (!email) {
      return res.status(400).json({ success: false, message: 'email is required' });
    }

    let location;
    if (isLocation) {
      const lat = Number(req.body.location?.lat);
      const lng = Number(req.body.location?.lng);
      if (!Number.isFinite(lat) || !Number.isFinite(lng) || Math.abs(lat) > 90 || Math.abs(lng) > 180) {
        return res.status(400).json({ success: false, message: 'A valid location is required' });
      }
      const label = req.body.location?.label ? String(req.body.location.label).trim().slice(0, 300) : '';
      location = { lat, lng, label };
    } else {
      if (!text) {
        return res.status(400).json({ success: false, message: 'Message text is required' });
      }
      if (text.length > 4000) {
        return res.status(400).json({ success: false, message: 'Message is too long' });
      }
    }

    const conversation = await loadOwnConversation(req.params.id, email, res);
    if (!conversation) return;

    const message = await Message.create(
      isLocation
        ? { conversation: conversation._id, senderEmail: email, type: 'location', location }
        : { conversation: conversation._id, senderEmail: email, text }
    );

    const other = conversation.participants.find((p) => p !== email);
    conversation.lastMessage = isLocation ? '📍 Location' : text;
    conversation.lastSenderEmail = email;
    conversation.lastMessageAt = message.createdAt;
    conversation.unread.set(mapKey(other), (conversation.unread.get(mapKey(other)) || 0) + 1);
    await conversation.save();

    return res.status(201).json({ success: true, message: publicMessage(message) });
  } catch (error) {
    console.error('Send message failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to send message, please try again' });
  }
});

module.exports = router;
