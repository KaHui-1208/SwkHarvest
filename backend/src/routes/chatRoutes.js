const express = require('express');

const Conversation = require('../models/Conversation');
const Message = require('../models/Message');
const User = require('../models/User');
const Request = require('../models/Request');
const Order = require('../models/Order');
const { createOrderFromDeal, dealSides, publicOrder } = require('./orderRoutes');
const { notify, rm } = require('../utils/notify');
const Notification = require('../models/Notification');
const { requireVerified, requireVerifiedToChat } = require('../utils/verification');
const { isHiddenFor, isArchivedFor, messageFilterFor, pinnedAtFor, inboxOrder, MAX_PINNED } = require('../utils/chatVisibility');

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
    archived: isArchivedFor(conversation, me),
    pinned: Boolean(pinnedAtFor(conversation, me)),
    pinnedAt: pinnedAtFor(conversation, me),
    request: conversation.request?.title
      ? { id: conversation.request.id, title: conversation.request.title }
      : null,
  };
};

const publicMessage = (message) => ({
  id: message._id,
  senderEmail: message.senderEmail,
  type: message.type || 'text',
  text: message.text,
  location: message.type === 'location' ? message.location : undefined,
  deal: message.type === 'deal' ? message.deal : undefined,
  checkout: message.type === 'checkout' ? message.checkout : undefined,
  createdAt: message.createdAt,
  readAt: message.readAt,
});

const DEAL_UNITS = ['kg', 'g', 'tonne', 'pcs', 'bundle', 'crate', 'sack'];
const DEAL_METHODS = ['delivery', 'collection'];

// Checks a proposed deal from the request body. Returns { deal } or { error }.
const parseDeal = (body) => {
  const item = String(body?.item || '').trim();
  const quantity = Number(body?.quantity);
  const pricePerUnit = Number(body?.pricePerUnit);
  const totalPrice = Number(body?.totalPrice);
  const unit = String(body?.unit || '').trim();
  const method = String(body?.method || '').trim();
  const date = new Date(body?.date);

  if (!item) return { error: 'Enter the item you are offering' };
  if (item.length > 120) return { error: 'Item name is too long' };
  if (!Number.isFinite(quantity) || quantity <= 0) return { error: 'Enter the quantity you are offering' };
  if (!DEAL_UNITS.includes(unit)) return { error: 'Choose a valid unit' };
  if (!Number.isFinite(pricePerUnit) || pricePerUnit < 0) return { error: 'Enter a valid price per unit' };
  if (!Number.isFinite(totalPrice) || totalPrice < 0) return { error: 'Enter a valid total price' };
  if (!DEAL_METHODS.includes(method)) return { error: 'Choose delivery or self-collection' };
  if (Number.isNaN(date.getTime())) return { error: 'Choose a delivery/collection date' };
  // Allow "today" in any timezone, but nothing clearly in the past.
  if (date.getTime() < Date.now() - 36 * 60 * 60 * 1000) {
    return { error: 'The delivery/collection date is in the past' };
  }

  return {
    deal: {
      item,
      quantity,
      unit,
      pricePerUnit: Math.round(pricePerUnit * 100) / 100,
      totalPrice: Math.round(totalPrice * 100) / 100,
      method,
      date,
      status: 'pending',
    },
  };
};

// Records a new message on the conversation summary and bumps the other
// participant's unread count.
const bumpConversation = async (conversation, senderEmail, preview, at) => {
  const other = conversation.participants.find((p) => p !== senderEmail);
  conversation.lastMessage = preview;
  conversation.lastSenderEmail = senderEmail;
  conversation.lastMessageAt = at;
  conversation.unread.set(mapKey(other), (conversation.unread.get(mapKey(other)) || 0) + 1);
  // A new message brings an archived chat back to both inboxes, so nobody
  // misses a reply, deal or checkout.
  if (!conversation.archived) conversation.archived = new Map();
  for (const p of conversation.participants) {
    if (conversation.archived.get(mapKey(p))) conversation.archived.set(mapKey(p), false);
  }
  await conversation.save();
};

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
  const archived = new Map();
  if (conversation.archived) conversation.archived.forEach((v, k) => archived.set(fromKey(k), v));
  const clearedAt = new Map();
  if (conversation.clearedAt) conversation.clearedAt.forEach((v, k) => clearedAt.set(fromKey(k), v));
  const pinnedAt = new Map();
  if (conversation.pinnedAt) conversation.pinnedAt.forEach((v, k) => v && pinnedAt.set(fromKey(k), v));
  return { ...conversation.toObject(), _id: conversation._id, names, unread, archived, clearedAt, pinnedAt };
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
      // Chats this user deleted stay hidden until a newer message arrives.
      // Pinned chats first, then by latest message.
      conversations: conversations
        .map(withPlainMaps)
        .filter((c) => !isHiddenFor(c, email))
        .sort(inboxOrder(email))
        .map((c) => publicConversation(c, email)),
    });
  } catch (error) {
    console.error('Fetch conversations failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to load chats, please try again' });
  }
});

// POST /api/chats/start
// Body: { email, name, otherEmail, otherName?, requestId? }
// Finds the conversation between the two users, creating it if needed.
// `requestId` links the chat to the sourcing request it was opened from.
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
    if (!(await requireVerifiedToChat(req, res, [otherEmail]))) return;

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

    if (req.body.requestId) {
      let request = null;
      try {
        request = await Request.findById(req.body.requestId);
      } catch (_) {
        request = null;
      }
      // Only link a request posted by one of the two people in this chat.
      if (request && participants.includes(request.buyerEmail)) {
        conversation.request = { id: request._id, title: request.title };
        await conversation.save();
      }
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
    // Reading the chat also clears its "new message" notification.
    await Notification.updateMany(
      { userEmail: email, groupKey: `chat:${conversation._id}`, isRead: false },
      { $set: { isRead: true } }
    );

    // Messages from before this user deleted the chat are hidden from them.
    const messages = await Message.find(messageFilterFor(withPlainMaps(conversation), email)).sort({ createdAt: 1 });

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

// POST /api/chats/:id/archive  { email, archived: true | false }
// Moves the chat to / from this user's Archived list (the other person's
// inbox is not affected). A new message unarchives it automatically.
router.post('/:id/archive', async (req, res) => {
  try {
    const email = normEmail(req.body.email);
    if (!email) return res.status(400).json({ success: false, message: 'email is required' });
    const conversation = await loadOwnConversation(req.params.id, email, res);
    if (!conversation) return;
    const archived = req.body.archived !== false;
    // Archiving also unpins (pins are for the inbox).
    await Conversation.updateOne(
      { _id: conversation._id },
      archived
        ? { $set: { [`archived.${mapKey(email)}`]: true }, $unset: { [`pinnedAt.${mapKey(email)}`]: '' } }
        : { $set: { [`archived.${mapKey(email)}`]: false } }
    );
    conversation.archived.set(mapKey(email), archived);
    if (archived && conversation.pinnedAt) conversation.pinnedAt.delete(mapKey(email));
    return res.json({
      success: true,
      message: archived ? 'Chat archived' : 'Chat moved back to your inbox',
      conversation: publicConversation(withPlainMaps(conversation), email),
    });
  } catch (error) {
    console.error('Archive chat failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not update the chat, please try again' });
  }
});

// POST /api/chats/:id/pin  { email, pinned: true | false }
// Pins the chat to the top of this user's inbox (up to MAX_PINNED). Pinning
// an archived chat moves it back to the inbox.
router.post('/:id/pin', async (req, res) => {
  try {
    const email = normEmail(req.body.email);
    if (!email) return res.status(400).json({ success: false, message: 'email is required' });
    const conversation = await loadOwnConversation(req.params.id, email, res);
    if (!conversation) return;
    const key = mapKey(email);
    const pinned = req.body.pinned !== false;

    if (pinned && !pinnedAtFor(withPlainMaps(conversation), email)) {
      // Count only pins that are still in the inbox (not deleted / archived).
      const others = await Conversation.find({
        _id: { $ne: conversation._id },
        participants: email,
        [`pinnedAt.${key}`]: { $exists: true, $ne: null },
      });
      const count = others
        .map(withPlainMaps)
        .filter((c) => !isHiddenFor(c, email) && !isArchivedFor(c, email)).length;
      if (count >= MAX_PINNED) {
        return res.status(409).json({
          success: false,
          code: 'PIN_LIMIT',
          message: `You can pin up to ${MAX_PINNED} chats. Unpin one first.`,
        });
      }
    }

    await Conversation.updateOne(
      { _id: conversation._id },
      pinned
        ? { $set: { [`pinnedAt.${key}`]: new Date(), [`archived.${key}`]: false } }
        : { $unset: { [`pinnedAt.${key}`]: '' } }
    );
    const fresh = await Conversation.findById(conversation._id);
    return res.json({
      success: true,
      message: pinned ? 'Chat pinned' : 'Chat unpinned',
      conversation: publicConversation(withPlainMaps(fresh), email),
    });
  } catch (error) {
    console.error('Pin chat failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not update the chat, please try again' });
  }
});

// DELETE /api/chats/:id?email=me@example.com
// Deletes the chat for this user only: it leaves their inbox and its
// messages are hidden from them. The other person keeps the full chat, and
// the messages stay in the database (deals and orders point at them). If a
// new message arrives, the chat comes back with only the new messages.
router.delete('/:id', async (req, res) => {
  try {
    const email = normEmail(req.query.email);
    if (!email) return res.status(400).json({ success: false, message: 'email is required' });
    const conversation = await loadOwnConversation(req.params.id, email, res);
    if (!conversation) return;
    const key = mapKey(email);
    await Conversation.updateOne(
      { _id: conversation._id },
      {
        $set: { [`clearedAt.${key}`]: new Date(), [`archived.${key}`]: false, [`unread.${key}`]: 0 },
        $unset: { [`pinnedAt.${key}`]: '' },
      }
    );
    await Notification.updateMany(
      { userEmail: email, groupKey: `chat:${conversation._id}`, isRead: false },
      { $set: { isRead: true } }
    );
    return res.json({ success: true, message: 'Chat deleted' });
  } catch (error) {
    console.error('Delete chat failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not delete the chat, please try again' });
  }
});

// POST /api/chats/:id/messages
// Body: { email, text }, { email, type: 'location', location: { lat, lng, label } }
// or { email, type: 'deal', deal: { item, quantity, unit, pricePerUnit, totalPrice, method, date } }
router.post('/:id/messages', async (req, res) => {
  try {
    const email = normEmail(req.body.email);
    const isLocation = req.body.type === 'location';
    const isDeal = req.body.type === 'deal';
    const text = req.body.text ? String(req.body.text).trim() : '';

    if (!email) {
      return res.status(400).json({ success: false, message: 'email is required' });
    }

    const conversation = await loadOwnConversation(req.params.id, email, res);
    if (!conversation) return;
    if (!(await requireVerifiedToChat(req, res, conversation.participants.filter((p) => p !== email)))) return;

    let location;
    let deal;
    if (isDeal) {
      // In a chat started from a sourcing request, the item is always the
      // request's title - whatever the app sent is ignored - and the person
      // who posted the request is always the buyer.
      const linked = conversation.request?.title ? conversation.request : null;
      const parsed = parseDeal(linked ? { ...req.body.deal, item: linked.title } : req.body.deal);
      if (parsed.error) {
        return res.status(400).json({ success: false, message: parsed.error });
      }
      let proposerRole = req.body.deal?.proposerRole === 'buyer' ? 'buyer' : 'seller';
      if (linked) {
        const request = await Request.findById(linked.id).select('buyerEmail');
        if (request) proposerRole = request.buyerEmail === email ? 'buyer' : 'seller';
      }
      // Only verified accounts can buy or sell.
      if (!requireVerified(req, res, proposerRole === 'seller' ? 'send deal proposals to sell' : 'send offers to buy')) return;
      deal = { ...(linked ? { ...parsed.deal, requestId: linked.id } : parsed.deal), proposerRole };
    } else if (isLocation) {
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

    let content;
    let preview;
    if (isDeal) {
      content = { type: 'deal', deal };
      preview = '🤝 Deal proposal';
    } else if (isLocation) {
      content = { type: 'location', location };
      preview = '📍 Location';
    } else {
      content = { text };
      preview = text;
    }

    const message = await Message.create({
      conversation: conversation._id,
      senderEmail: email,
      ...content,
    });

    await bumpConversation(conversation, email, preview, message.createdAt);

    // Tell the other person. Chat messages share one notification per chat
    // (updated with the latest message) so a conversation doesn't flood the list.
    const other = conversation.participants.find((p) => p !== email);
    const senderName = withPlainMaps(conversation).names.get(email) || email;
    if (isDeal) {
      await notify(other, {
        type: 'order',
        target: 'chat',
        title: deal.proposerRole === 'buyer' ? 'New Purchase Offer' : 'New Deal Proposal',
        message:
          deal.proposerRole === 'buyer'
            ? `${senderName} wants to buy ${deal.quantity} ${deal.unit} ${deal.item} from you for ${rm(deal.totalPrice)}. Open Messages to accept or reject it.`
            : `${senderName} proposed a deal: ${deal.quantity} ${deal.unit} ${deal.item} for ${rm(deal.totalPrice)}. Open Messages to accept or reject it.`,
      });
    } else {
      await notify(other, {
        type: 'info',
        target: 'chat',
        groupKey: `chat:${conversation._id}`,
        title: `New message from ${senderName}`,
        message: isLocation ? 'Shared a location' : preview.length > 140 ? `${preview.slice(0, 137)}...` : preview,
      });
    }

    return res.status(201).json({ success: true, message: publicMessage(message) });
  } catch (error) {
    console.error('Send message failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to send message, please try again' });
  }
});

// POST /api/chats/:id/messages/:messageId/respond
// Body: { email, action: 'accept' | 'reject' }
// The participant who received a deal proposal accepts or rejects it. A deal
// can only be answered once. Accepting creates an order for both sides.
router.post('/:id/messages/:messageId/respond', async (req, res) => {
  try {
    const email = normEmail(req.body.email);
    const action = req.body.action;

    if (!email) {
      return res.status(400).json({ success: false, message: 'email is required' });
    }
    if (action !== 'accept' && action !== 'reject') {
      return res.status(400).json({ success: false, message: "action must be 'accept' or 'reject'" });
    }
    const conversation = await loadOwnConversation(req.params.id, email, res);
    if (!conversation) return;

    let message;
    try {
      message = await Message.findOne({ _id: req.params.messageId, conversation: conversation._id });
    } catch (_) {
      message = null;
    }
    if (!message || message.type !== 'deal') {
      return res.status(404).json({ success: false, message: 'Deal not found' });
    }
    if (message.senderEmail === email) {
      return res.status(403).json({ success: false, message: 'You cannot answer your own deal' });
    }
    // Accepting makes an order: the responder must be verified whether they
    // end up buying or selling.
    const sides = dealSides(message, email);
    if (action === 'accept' && !requireVerified(req, res, sides.sellerEmail === email ? 'accept offers to buy from you' : 'buy')) return;

    // Only flip a deal that is still pending, so two taps can't both win.
    const status = action === 'accept' ? 'accepted' : 'rejected';
    const respondedAt = new Date();
    const updated = await Message.findOneAndUpdate(
      { _id: message._id, 'deal.status': 'pending' },
      { $set: { 'deal.status': status, 'deal.respondedAt': respondedAt } },
      { new: true }
    );
    if (!updated) {
      return res.status(409).json({ success: false, message: `This deal was already ${message.deal.status}` });
    }

    let order = null;
    if (status === 'accepted') {
      order = await createOrderFromDeal({
        message: updated,
        conversationId: conversation._id,
        responderEmail: email,
        names: withPlainMaps(conversation).names,
      });
    }

    await bumpConversation(
      conversation,
      email,
      status === 'accepted' ? '✅ Deal accepted' : '❌ Deal rejected',
      respondedAt
    );

    // Automatic follow-up from the seller's side (whoever sells, not always
    // the proposer): the buyer chooses how to pay (online / cash) and, for
    // delivery, where to deliver.
    let checkoutMessage = null;
    if (order && order.checkoutStatus === 'pending') {
      checkoutMessage = await Message.findOne({ type: 'checkout', 'checkout.order': order._id });
      if (!checkoutMessage) {
        const at = new Date(respondedAt.getTime() + 1);
        checkoutMessage = await Message.create({
          conversation: conversation._id,
          senderEmail: order.sellerEmail,
          type: 'checkout',
          text: '',
          checkout: {
            order: order._id,
            orderNumber: order.orderNumber,
            item: order.item,
            totalPrice: order.totalPrice,
            method: order.method,
            date: order.date,
            buyerEmail: order.buyerEmail,
            status: 'pending',
          },
          createdAt: at,
        });
        await bumpConversation(
          conversation,
          order.sellerEmail,
          order.method === 'delivery' ? '🧾 Choose payment & delivery address' : '🧾 Choose payment method',
          at
        );
      }
    }

    // Tell the person who proposed the deal.
    const responderName = withPlainMaps(conversation).names.get(email) || email;
    const dealText = `${updated.deal.quantity} ${updated.deal.unit} ${updated.deal.item}`;
    await notify(updated.senderEmail, {
      type: status === 'accepted' ? 'success' : 'alert',
      target: status === 'accepted' ? 'orders' : 'chat',
      title: status === 'accepted' ? 'Deal Accepted' : 'Deal Rejected',
      message:
        status === 'accepted'
          ? order && order.buyerEmail === updated.senderEmail
            ? `${responderName} accepted your offer to buy ${dealText}. Order ${order.orderNumber} is in My Order: open the chat to choose how to pay${order.method === 'delivery' ? ' and where to deliver' : ''}.`
            : `${responderName} accepted your deal for ${dealText}. Order ${order ? order.orderNumber : ''} is in My Contract, waiting for them to choose payment${order && order.method === 'delivery' ? ' and delivery address' : ''}.`
          : `${responderName} rejected your deal for ${dealText}.`,
    });

    return res.json({
      success: true,
      message: publicMessage(updated),
      checkoutMessage: checkoutMessage ? publicMessage(checkoutMessage) : null,
      order: order ? publicOrder(order) : null,
    });
  } catch (error) {
    console.error('Respond to deal failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to answer the deal, please try again' });
  }
});

// POST /api/chats/:id/messages/:messageId/checkout
// Body: { email, paymentOption: 'online' | 'cash', deliveryAddress?, deliveryLat?, deliveryLng? }
// The buyer answers the automatic checkout message sent after accepting a
// deal: how they pay and (for delivery) where to deliver. Saved on the order,
// which can then be paid (online) or prepared (cash). Answered once.
router.post('/:id/messages/:messageId/checkout', async (req, res) => {
  try {
    const email = normEmail(req.body.email);
    const paymentOption = String(req.body.paymentOption || '');
    if (!email) return res.status(400).json({ success: false, message: 'email is required' });
    if (paymentOption !== 'online' && paymentOption !== 'cash') {
      return res.status(400).json({ success: false, message: 'Choose online payment or cash' });
    }
    if (!requireVerified(req, res, 'buy')) return;

    const conversation = await loadOwnConversation(req.params.id, email, res);
    if (!conversation) return;

    let message;
    try {
      message = await Message.findOne({ _id: req.params.messageId, conversation: conversation._id, type: 'checkout' });
    } catch (_) {
      message = null;
    }
    if (!message) return res.status(404).json({ success: false, message: 'Checkout not found' });

    const order = await Order.findById(message.checkout.order);
    if (!order) return res.status(404).json({ success: false, message: 'Order not found' });
    if (order.buyerEmail !== email) {
      return res.status(403).json({ success: false, message: 'Only the buyer can choose payment and delivery address' });
    }
    if (order.status === 'Cancelled') {
      return res.status(409).json({ success: false, message: 'This order was cancelled' });
    }
    if (order.checkoutStatus !== 'pending') {
      return res.status(409).json({ success: false, message: 'Payment and delivery address were already chosen' });
    }

    const isDelivery = order.method === 'delivery';
    const deliveryAddress = isDelivery ? String(req.body.deliveryAddress || '').trim() : '';
    if (isDelivery && !deliveryAddress) {
      return res.status(400).json({ success: false, message: 'Enter the delivery address' });
    }
    if (deliveryAddress.length > 500) {
      return res.status(400).json({ success: false, message: 'The delivery address is too long' });
    }
    const lat = Number(req.body.deliveryLat);
    const lng = Number(req.body.deliveryLng);
    const hasPin =
      isDelivery &&
      req.body.deliveryLat != null && req.body.deliveryLng != null &&
      req.body.deliveryLat !== '' && req.body.deliveryLng !== '' &&
      Number.isFinite(lat) && Number.isFinite(lng) && Math.abs(lat) <= 90 && Math.abs(lng) <= 180;
    // Stripe can't take less than RM 2.00.
    if (paymentOption === 'online' && order.totalPrice < 2) {
      return res.status(400).json({ success: false, message: 'Online payment needs an order total of at least RM 2.00. Choose cash instead.' });
    }

    const now = new Date();
    // Only flip a pending checkout, so two taps can't both win.
    const savedOrder = await Order.findOneAndUpdate(
      { _id: order._id, checkoutStatus: 'pending' },
      {
        $set: {
          checkoutStatus: 'confirmed',
          checkoutConfirmedAt: now,
          paymentOption,
          deliveryAddress,
          deliveryLat: hasPin ? lat : null,
          deliveryLng: hasPin ? lng : null,
        },
      },
      { new: true }
    );
    if (!savedOrder) {
      return res.status(409).json({ success: false, message: 'Payment and delivery address were already chosen' });
    }

    const savedMessage = await Message.findByIdAndUpdate(
      message._id,
      {
        $set: {
          'checkout.status': 'confirmed',
          'checkout.paymentOption': paymentOption,
          'checkout.deliveryAddress': deliveryAddress,
          'checkout.deliveryLat': hasPin ? lat : null,
          'checkout.deliveryLng': hasPin ? lng : null,
          'checkout.confirmedAt': now,
        },
      },
      { new: true }
    );

    const payText =
      paymentOption === 'cash' ? (isDelivery ? 'Cash on Delivery' : 'Cash at Pickup') : 'Online payment (Stripe)';
    await bumpConversation(conversation, email, `✅ ${payText}${isDelivery ? ' • address sent' : ''}`, now);

    const buyerName = withPlainMaps(conversation).names.get(email) || email;
    const ref = `${savedOrder.item} (${savedOrder.orderNumber})`;
    await notify(savedOrder.sellerEmail, {
      type: 'order',
      target: 'orders',
      title: paymentOption === 'cash' ? 'Buyer Chose Cash' : 'Buyer Chose Online Payment',
      message:
        paymentOption === 'cash'
          ? `${buyerName} will pay ${rm(savedOrder.totalPrice)} in cash ${isDelivery ? 'on delivery' : 'at pickup'} for ${ref}.${isDelivery ? ` Deliver to: ${deliveryAddress}.` : ''} You can start preparing it in My Contract.`
          : `${buyerName} will pay ${rm(savedOrder.totalPrice)} online for ${ref}.${isDelivery ? ` Deliver to: ${deliveryAddress}.` : ''} You can start preparing once it is paid.`,
    });

    return res.json({ success: true, message: publicMessage(savedMessage), order: publicOrder(savedOrder) });
  } catch (error) {
    console.error('Deal checkout failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to save your choice, please try again' });
  }
});

module.exports = router;
