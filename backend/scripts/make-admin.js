// Makes an account an admin (or removes it), for verification review.
//   node scripts/make-admin.js someone@mail.com
//   node scripts/make-admin.js someone@mail.com --remove
require('dotenv').config({ path: require('path').resolve(__dirname, '../.env') });
const mongoose = require('mongoose');
const User = require('../src/models/User');

const email = String(process.argv[2] || '').toLowerCase().trim();
const remove = process.argv.includes('--remove');
if (!email) {
  console.log('Usage: node scripts/make-admin.js <email> [--remove]');
  process.exit(1);
}

(async () => {
  await mongoose.connect(process.env.MONGODB_URI);
  const r = await User.updateOne({ email }, { $set: { isAdmin: !remove } });
  console.log(r.matchedCount ? `${email} is ${remove ? 'no longer' : 'now'} an admin.` : `No account with email ${email}`);
  await mongoose.disconnect();
})();
