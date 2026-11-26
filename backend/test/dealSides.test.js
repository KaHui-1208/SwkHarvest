const test = require('node:test');
const assert = require('node:assert');

const { dealSides } = require('../src/routes/orderRoutes');

const msg = (proposerRole) => ({ senderEmail: 'proposer@x.com', deal: { proposerRole } });

test('"I am selling": the proposer sells, the person who accepts buys and pays', () => {
  assert.deepStrictEqual(dealSides(msg('seller'), 'other@x.com'), { sellerEmail: 'proposer@x.com', buyerEmail: 'other@x.com' });
});

test('"I want to buy": the proposer buys and pays, the person who accepts sells', () => {
  assert.deepStrictEqual(dealSides(msg('buyer'), 'other@x.com'), { sellerEmail: 'other@x.com', buyerEmail: 'proposer@x.com' });
});

test('older deals without a role keep working as before (proposer sells)', () => {
  assert.deepStrictEqual(dealSides(msg(undefined), 'other@x.com'), { sellerEmail: 'proposer@x.com', buyerEmail: 'other@x.com' });
});
