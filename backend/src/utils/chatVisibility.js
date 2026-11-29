// Per-user "delete chat" / "archive chat" rules (models/Conversation.js).
// `conversation` has plain-email maps (chatRoutes withPlainMaps).

const getOf = (map, key) => (map && typeof map.get === 'function' ? map.get(key) : map && map[key]);

// When `me` deleted the chat, or null.
const clearedAtFor = (conversation, me) => {
  const at = getOf(conversation.clearedAt, me);
  return at ? new Date(at) : null;
};

// A deleted chat stays out of the inbox until a message newer than the
// deletion arrives.
const isHiddenFor = (conversation, me) => {
  const cleared = clearedAtFor(conversation, me);
  if (!cleared) return false;
  const last = conversation.lastMessageAt ? new Date(conversation.lastMessageAt) : null;
  return !last || last <= cleared;
};

const isArchivedFor = (conversation, me) => getOf(conversation.archived, me) === true;

// Pinned chats per person (like WhatsApp).
const MAX_PINNED = 3;

const pinnedAtFor = (conversation, me) => {
  const at = getOf(conversation.pinnedAt, me);
  return at ? new Date(at) : null;
};

const time = (d) => (d ? new Date(d).getTime() : 0);

// Inbox order for `me`: pinned chats first (most recently pinned on top),
// then the rest by latest message.
const inboxOrder = (me) => (a, b) => {
  const pa = time(pinnedAtFor(a, me));
  const pb = time(pinnedAtFor(b, me));
  if (pa || pb) return pb - pa;
  return time(b.lastMessageAt || b.updatedAt) - time(a.lastMessageAt || a.updatedAt);
};

// Mongo filter for the messages `me` can see in this conversation.
const messageFilterFor = (conversation, me) => {
  const cleared = clearedAtFor(conversation, me);
  return cleared ? { conversation: conversation._id, createdAt: { $gt: cleared } } : { conversation: conversation._id };
};

module.exports = { clearedAtFor, isHiddenFor, isArchivedFor, messageFilterFor, pinnedAtFor, inboxOrder, MAX_PINNED };
