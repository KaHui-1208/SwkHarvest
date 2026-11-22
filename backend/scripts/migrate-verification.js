// One-off migration for accounts made before the 22 Nov 2026 verification
// changes (requirements Part D 5.1-5.3).
//
//   node scripts/migrate-verification.js           dry run, changes nothing
//   node scripts/migrate-verification.js --apply   saves the changes
//
// For every user it:
//   - sets idHash from the full IC / SSM number (one IC = one account)
//   - replaces a full MyKad number with XXXXXX-XX-<last 4>  (can't be undone)
//   - saves hashes of the uploaded card / certificate images
//   - sets verificationStatus: verified -> 'verified' (verifiedBy 'legacy'),
//     has documents -> 'pending', otherwise 'unverified'
// If two accounts share an IC / SSM number, only the oldest gets the idHash;
// the others are listed so you can deal with them by hand.
require('dotenv').config({ path: require('path').resolve(__dirname, '../.env') });
const mongoose = require('mongoose');

const User = require('../src/models/User');
const { parseIc, digitsOf } = require('../src/utils/mykad');
const { checkSsm, ssmKey } = require('../src/utils/ssm');
const { hashId, hashImage } = require('../src/utils/idHash');

const APPLY = process.argv.includes('--apply');

const bufferOf = (dataUrl) => {
  if (!dataUrl) return null;
  const comma = dataUrl.indexOf(',');
  const b = Buffer.from(comma === -1 ? dataUrl : dataUrl.slice(comma + 1), 'base64');
  return b.length ? b : null;
};

(async () => {
  await mongoose.connect(process.env.MONGODB_URI);
  const users = await User.find({})
    .select('+idHash +documentHashes')
    .sort({ createdAt: 1 });

  // idHash -> email of the account that owns it. Accounts that already have
  // one (registered after the change) are counted first.
  const seen = new Map(users.filter((u) => u.idHash).map((u) => [u.idHash, u.email]));
  const counts = { total: users.length, hashed: 0, masked: 0, duplicates: 0, badNumber: 0 };
  const status = { verified: 0, pending: 0, unverified: 0 };
  const problems = [];

  for (const user of users) {
    const set = {};
    const isSsm = user.verificationType === 'ssm';
    const raw = String(user.idNumber || '');

    // 1. idHash (skipped if the number is already masked or invalid)
    let key = null;
    if (user.idHash) {
      key = 'already';
    } else if (isSsm) {
      const ssm = checkSsm(raw);
      if (ssm.ok) key = hashId('ssm', ssmKey(ssm.normalized));
      else problems.push(`${user.email}: SSM "${raw}" - ${ssm.reason}`);
    } else if (/^\d{12}$/.test(digitsOf(raw)) && !raw.includes('X')) {
      const ic = parseIc(raw);
      if (!ic.ok) problems.push(`${user.email}: IC ${raw.slice(0, 6)}...${raw.slice(-4)} - ${ic.reason} (hashed anyway)`);
      key = hashId('ic', digitsOf(raw));
      set.idNumber = `XXXXXX-XX-${digitsOf(raw).slice(-4)}`;
      counts.masked++;
    } else if (!raw.includes('X')) {
      problems.push(`${user.email}: IC "${raw}" is not 12 digits`);
      counts.badNumber++;
    }
    if (key && key !== 'already') {
      if (seen.has(key)) {
        problems.push(`${user.email}: same ${isSsm ? 'SSM' : 'IC'} number as ${seen.get(key)} - no idHash set`);
        counts.duplicates++;
      } else {
        seen.set(key, user.email);
        set.idHash = key;
        counts.hashed++;
      }
    }

    // 2. document hashes
    if (!user.documentHashes || user.documentHashes.length === 0) {
      const docs = isSsm
        ? [user.businessCertificate && user.businessCertificate.data]
        : [user.identityCardFront && user.identityCardFront.data, user.identityCardBack && user.identityCardBack.data];
      const hashes = docs.map(bufferOf).filter(Boolean).map(hashImage);
      if (hashes.length) set.documentHashes = hashes;
    }

    // 3. status
    if (!user.verifiedBy) {
      const hasDocs = isSsm
        ? Boolean(user.businessCertificate && user.businessCertificate.data)
        : Boolean(user.identityCardFront && user.identityCardFront.data);
      const s = user.verified ? 'verified' : hasDocs ? 'pending' : 'unverified';
      set.verificationStatus = s;
      set.verified = s === 'verified';
      if (s === 'verified') {
        set.verifiedBy = 'legacy';
        set.verificationNote = 'Verified before the stronger checks (22 Nov 2026).';
      } else if (s === 'pending') {
        set.verificationNote = 'Documents waiting for an admin check.';
      }
      status[s]++;
    }

    if (APPLY && Object.keys(set).length) {
      await User.updateOne({ _id: user._id }, { $set: set });
    }
  }

  console.log(APPLY ? '\nAPPLIED' : '\nDRY RUN - nothing saved. Run with --apply to save.');
  console.log(counts);
  console.log('status ->', status);
  if (problems.length) console.log('\nNeeds a look:\n  ' + problems.join('\n  '));
  if (APPLY) {
    await User.createIndexes();
    console.log('\nIndex created (unique idHash).');
  }
  await mongoose.disconnect();
})().catch(async (e) => {
  console.error('Migration failed:', e.message);
  await mongoose.disconnect();
  process.exit(1);
});
