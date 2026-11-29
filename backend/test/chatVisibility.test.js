// Per-user delete / archive chat rules (utils/chatVisibility.js). Run: npm test
const test = require('node:test');
const assert = require('node:assert');

const { isHiddenFor, isArchivedFor, messageFilterFor, clearedAtFor, inboxOrder, pinnedAtFor } = require('../src/utils/chatVisibility');

const at = (s) => new Date(`2026-11-29T${s}:00Z`);
const conv = (extra = {}) => ({
  _id: 'c1',
  lastMessageAt: at('10:00'),
  archived: new Map(),
  clearedAt: new Map(),
  ...extra,
});

test('a chat nobody deleted is shown to both people', () => {
  assert.strictEqual(isHiddenFor(conv(), 'a@x.my'), false);
  assert.deepStrictEqual(messageFilterFor(conv(), 'a@x.my'), { conversation: 'c1' });
});

test('deleting hides the chat only for the person who deleted it', () => {
  const c = conv({ clearedAt: new Map([['a@x.my', at('11:00')]]) });
  assert.strictEqual(isHiddenFor(c, 'a@x.my'), true);
  assert.strictEqual(isHiddenFor(c, 'b@x.my'), false);
});

test('a newer message brings a deleted chat back, with only the new messages', () => {
  const c = conv({ lastMessageAt: at('12:00'), clearedAt: new Map([['a@x.my', at('11:00')]]) });
  assert.strictEqual(isHiddenFor(c, 'a@x.my'), false);
  assert.deepStrictEqual(messageFilterFor(c, 'a@x.my'), { conversation: 'c1', createdAt: { $gt: at('11:00') } });
  assert.deepStrictEqual(messageFilterFor(c, 'b@x.my'), { conversation: 'c1' });
});

test('a deleted chat with no messages at all stays hidden', () => {
  assert.strictEqual(isHiddenFor(conv({ lastMessageAt: null, clearedAt: new Map([['a@x.my', at('11:00')]]) }), 'a@x.my'), true);
});

test('archive is per person; older chats without the fields work', () => {
  const c = conv({ archived: new Map([['a@x.my', true]]) });
  assert.strictEqual(isArchivedFor(c, 'a@x.my'), true);
  assert.strictEqual(isArchivedFor(c, 'b@x.my'), false);
  const old = { _id: 'c2', lastMessageAt: at('10:00') };
  assert.strictEqual(isArchivedFor(old, 'a@x.my'), false);
  assert.strictEqual(isHiddenFor(old, 'a@x.my'), false);
  assert.strictEqual(clearedAtFor(old, 'a@x.my'), null);
});

test('pinned chats come first, most recently pinned on top; the rest by latest message', () => {
  const me = 'a@x.my';
  const chats = [
    conv({ _id: 'old', lastMessageAt: at('08:00') }),
    conv({ _id: 'new', lastMessageAt: at('12:00') }),
    conv({ _id: 'pin1', lastMessageAt: at('07:00'), pinnedAt: new Map([[me, at('09:00')]]) }),
    conv({ _id: 'pin2', lastMessageAt: at('06:00'), pinnedAt: new Map([[me, at('10:00')]]) }),
    // Pinned by the OTHER person only: not pinned for me.
    conv({ _id: 'theirs', lastMessageAt: at('11:00'), pinnedAt: new Map([['b@x.my', at('10:30')]]) }),
  ];
  assert.deepStrictEqual(chats.sort(inboxOrder(me)).map((c) => c._id), ['pin2', 'pin1', 'new', 'theirs', 'old']);
  assert.strictEqual(pinnedAtFor(conv(), me), null);
});
