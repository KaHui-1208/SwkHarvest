const express = require('express');

const User = require('../models/User');
const Listing = require('../models/Listing');
const Order = require('../models/Order');

const { normalisePhone } = require('../utils/phone');
const { propagateName } = require('../utils/userName');

const MAX_ADDRESSES = 10;
const ADDRESS_LABELS = ['Home', 'Work', 'Farm', 'Other'];

const router = express.Router();

const normEmail = (value) => (value ? String(value).toLowerCase().trim() : '');

// What other users may see. Never includes the IC / SSM number or the
// uploaded identity documents.
const publicProfile = (user, listingCount) => ({
  name: user.name,
  email: user.email,
  accountType: user.accountType,
  role: user.role,
  entityName: user.entityName,
  division: user.division,
  verified: user.verified,
  profilePhoto: user.profilePhoto || '',
  listingCount,
  memberSince: user.createdAt,
  rating: user.rating,
  ratingCount: user.ratingCount || 0,
});

// Every review in an order, as { from, to } pairs. The buyer rates the seller
// (sellerRating) and the seller rates the buyer (buyerRating).
const reviewsOf = (order) => {
  const base = {
    orderId: order._id,
    orderNumber: order.orderNumber,
    item: order.item,
    source: order.source || 'marketplace',
  };
  const out = [];
  if (order.sellerRating != null) {
    out.push({
      ...base,
      id: `${order._id}-s`,
      rating: order.sellerRating,
      feedback: order.sellerFeedback || '',
      at: order.sellerReviewedAt || order.updatedAt,
      fromEmail: order.buyerEmail,
      fromName: order.buyerName || order.buyerEmail,
      fromRole: 'buyer',
      toEmail: order.sellerEmail,
      toName: order.sellerName || order.sellerEmail,
    });
  }
  if (order.buyerRating != null) {
    out.push({
      ...base,
      id: `${order._id}-b`,
      rating: order.buyerRating,
      feedback: order.buyerFeedback || '',
      at: order.buyerReviewedAt || order.updatedAt,
      fromEmail: order.sellerEmail,
      fromName: order.sellerName || order.sellerEmail,
      fromRole: 'seller',
      toEmail: order.buyerEmail,
      toName: order.buyerName || order.buyerEmail,
    });
  }
  return out;
};

const summaryOf = (reviews) => {
  const count = reviews.length;
  const average = count
    ? Math.round((reviews.reduce((sum, r) => sum + r.rating, 0) / count) * 10) / 10
    : null;
  const stars = [1, 2, 3, 4, 5].reduce(
    (acc, n) => ({ ...acc, [n]: reviews.filter((r) => r.rating === n).length }),
    {}
  );
  return { average, count, stars };
};

// GET /api/users/reviews?email=someone@example.com
// The reviews the user received from trade partners and the ones they gave,
// newest first, taken from completed orders.
router.get('/reviews', async (req, res) => {
  try {
    const email = normEmail(req.query.email);
    if (!email) {
      return res.status(400).json({ success: false, message: 'email is required' });
    }

    const orders = await Order.find({
      $and: [
        { $or: [{ sellerEmail: email }, { buyerEmail: email }] },
        { $or: [{ sellerRating: { $ne: null } }, { buyerRating: { $ne: null } }] },
      ],
    }).select(
      'orderNumber item source buyerEmail buyerName sellerEmail sellerName ' +
        'sellerRating sellerFeedback sellerReviewedAt buyerRating buyerFeedback buyerReviewedAt updatedAt'
    );

    const all = orders
      .flatMap(reviewsOf)
      .sort((a, b) => new Date(b.at).getTime() - new Date(a.at).getTime());
    const received = all.filter((r) => r.toEmail === email);
    const given = all.filter((r) => r.fromEmail === email);

    return res.json({ success: true, summary: summaryOf(received), received, given });
  } catch (error) {
    console.error('Fetch reviews failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to load reviews, please try again' });
  }
});

// "750412135891" -> "•••• 5891": the full IC / SSM number never leaves the
// server, even for the account owner.
const maskId = (value) => {
  const v = String(value || '').trim();
  return v.length <= 4 ? v : `•••• ${v.slice(-4)}`;
};

const publicAddress = (a) => ({
  id: a._id,
  label: a.label,
  recipientName: a.recipientName,
  phone: a.phone || '',
  address: a.address,
  division: a.division || '',
  lat: a.lat,
  lng: a.lng,
  isDefault: a.isDefault === true,
});

// The logged-in user's own account, as shown on their Profile tab.
const ownAccount = (user) => ({
  name: user.name,
  email: user.email,
  phoneNumber: user.phoneNumber || '',
  accountType: user.accountType,
  role: user.role,
  entityName: user.entityName || '',
  division: user.division || '',
  verificationType: user.verificationType,
  idNumberMasked: maskId(user.idNumber),
  verified: user.verified === true,
  verificationStatus: user.verificationStatus || (user.verified ? 'verified' : 'unverified'),
  verificationNote: user.verificationNote || '',
  faceVerificationStatus: (user.faceVerification && user.faceVerification.status) || 'none',
  faceVerificationNote: (user.faceVerification && user.faceVerification.note) || '',
  // Waiting for an admin after "Ask an admin for help".
  waitingForAdmin:
    user.verificationStatus === 'pending' && !(user.faceVerification && user.faceVerification.status === 'checking'),
  canAskAdmin: require('../utils/adminRules').canAskAdmin(user).ok,
  isAdmin: user.isAdmin === true,
  profilePhoto: user.profilePhoto || '',
  memberSince: user.createdAt,
  rating: user.rating,
  ratingCount: user.ratingCount || 0,
  addresses: (user.addresses || []).map(publicAddress),
});

// POST /api/users/me/verification/help  { note?, selfie? }
// For users whose camera can't pass the automatic check: sends the
// documents already on file (plus, for MyKAD, a plain selfie) to the admin
// queue. An admin then approves or rejects (routes/adminRoutes.js).
const MAX_HELP_SELFIE_BYTES = 3 * 1024 * 1024;
router.post('/me/verification/help', async (req, res) => {
  try {
    const { canAskAdmin } = require('../utils/adminRules');
    const { notifyAdmins } = require('../utils/verification');
    const user = await User.findById(req.user._id);
    if (!user) return res.status(404).json({ success: false, message: 'Account not found' });
    const allowed = canAskAdmin(user);
    if (!allowed.ok) return res.status(allowed.status).json({ success: false, code: allowed.code, message: allowed.message });

    const note = String(req.body.note || '').trim().slice(0, 300);
    const selfie = String(req.body.selfie || '');
    const isBusiness = user.accountType === 'business';
    if (!isBusiness) {
      if (!/^data:image\/(jpeg|jpg|png|webp);base64,/i.test(selfie)) {
        return res.status(400).json({ success: false, message: 'Take a selfie so the admin can compare it with your MyKAD.' });
      }
      if (Buffer.byteLength(selfie) > MAX_HELP_SELFIE_BYTES) {
        return res.status(400).json({ success: false, message: 'The selfie is too large. Please take it again.' });
      }
    }

    const now = new Date();
    const verificationNote = 'Waiting for an admin to check your documents. You will get a notification when it is done.';
    const updated = await User.findOneAndUpdate(
      // Same state as checked above (no double request, no race with a rescan).
      { _id: user._id, verificationStatus: user.verificationStatus, verificationAttempt: user.verificationAttempt },
      {
        $set: {
          verificationStatus: 'pending',
          verificationNote,
          verified: false,
          verifiedAt: null,
          verifiedBy: '',
          // The admin compares this with the MyKAD photo; deleted once decided.
          faceSelfie: isBusiness ? '' : selfie,
          faceSideA: '',
          faceSideB: '',
          adminHelp: { attempt: Number(user.verificationAttempt) || 0, note, at: now },
        },
        $push: {
          verificationHistory: {
            status: 'pending',
            note: note ? `Asked an admin for help: ${note}` : 'Asked an admin for help.',
            by: 'user',
            at: now,
          },
        },
      },
      { new: true }
    );
    if (!updated) return res.status(409).json({ success: false, message: 'Your verification changed just now. Reload and try again.' });

    notifyAdmins(
      'Account asks for verification help',
      `${updated.name} (${updated.email}) could not pass the automatic check${note ? `: ${note}` : '.'}`
    );
    return res.json({
      success: true,
      message: 'Sent to an admin. You will get a notification when they have checked your documents.',
      account: ownAccount(updated),
    });
  } catch (error) {
    console.error('Verification help request failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not send your request, please try again' });
  }
});

// PUT /api/users/me/verification
//   { idNumber, identityCardFront, identityCardBack }   (personal, MyKad)
//   { idNumber, businessCertificate }                   (business, SSM)
// Images are data URLs. Lets an unverified / pending / rejected user scan
// their documents again (requirements Part D 5.5). Runs the same server
// checks as registration.
router.put('/me/verification', async (req, res) => {
  try {
    const { checkIdentity, IdentityError } = require('./authRoutes');
    const { notifyAdmins } = require('../utils/verification');
    const user = await User.findById(req.user._id);
    if (!user) return res.status(404).json({ success: false, message: 'Account not found' });
    if (user.verified) {
      return res.status(409).json({ success: false, message: 'Your account is already verified' });
    }

    const dataOf = (v) => (v && typeof v === 'object' ? v.data : v) || '';
    const isBusiness = user.accountType === 'business';
    let identity;
    try {
      identity = await checkIdentity({
        type: isBusiness ? 'ssm' : 'ic',
        idNumber: req.body.idNumber,
        front: dataOf(req.body.identityCardFront),
        back: dataOf(req.body.identityCardBack),
        certificate: dataOf(req.body.businessCertificate),
        name: user.name,
        entityName: user.entityName,
        // Live face check photos (Personal accounts; see utils/faceMatch.js)
        selfie: dataOf(req.body.faceSelfie),
        sideA: dataOf(req.body.faceSideA),
        sideB: dataOf(req.body.faceSideB),
        faceConsent: req.body.faceConsent,
        faceConsentAt: req.body.faceConsentAt,
        excludeId: user._id,
      });
    } catch (error) {
      if (error instanceof IdentityError) {
        return res.status(error.status).json({ success: false, message: error.message });
      }
      throw error;
    }

    const { verificationHistory, ...fields } = identity;
    Object.assign(user, fields);
    // A new submission: any admin decision now has to be about this one.
    user.verificationAttempt = (user.verificationAttempt || 0) + 1;
    if (isBusiness) {
      user.businessCertificate = { data: dataOf(req.body.businessCertificate), fileName: 'ssm_certificate' };
    } else {
      user.identityCardFront = { data: dataOf(req.body.identityCardFront), fileName: 'mykad_front' };
      user.identityCardBack = { data: dataOf(req.body.identityCardBack), fileName: 'mykad_back' };
    }
    await user.save();
    await User.updateOne(
      { _id: user._id },
      { $push: { verificationHistory: { ...verificationHistory[0], by: 'user' } } }
    );
    const faceChecking = identity.faceVerification && identity.faceVerification.status === 'checking';
    if (faceChecking) {
      require('../utils/faceJobs').queueFaceCheck(user._id);
    } else if (identity.verificationStatus === 'pending') {
      notifyAdmins('Account to verify', `${user.name} (${user.email}) rescanned: ${identity.verificationNote}`);
    }

    return res.json({
      success: true,
      message: identity.verified ? 'Your account is verified.' : identity.verificationNote,
      account: ownAccount(user),
    });
  } catch (error) {
    if (error && error.code === 11000) {
      return res.status(409).json({ success: false, message: 'This IC / SSM number is already linked to another account.' });
    }
    console.error('Rescan verification failed:', error.message);
    return res.status(500).json({ success: false, message: 'Could not check your documents, please try again' });
  }
});

// GET /api/users/me?email=someone@example.com
router.get('/me', async (req, res) => {
  try {
    const email = normEmail(req.query.email);
    if (!email) return res.status(400).json({ success: false, message: 'email is required' });
    const user = await User.findOne({ email });
    if (!user) return res.status(404).json({ success: false, message: 'User not found' });
    return res.json({ success: true, user: ownAccount(user) });
  } catch (error) {
    console.error('Fetch account failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to load your account, please try again' });
  }
});

// PUT /api/users/me
// Body: { email, name?, phoneNumber?, division? }. A new name is also copied onto the
// user's listings, requests and chats; past orders keep the old name.
router.put('/me', async (req, res) => {
  try {
    const email = normEmail(req.body.email);
    if (!email) return res.status(400).json({ success: false, message: 'email is required' });
    const user = await User.findOne({ email });
    if (!user) return res.status(404).json({ success: false, message: 'User not found' });

    const oldName = user.name;
    if (req.body.name !== undefined) {
      const name = String(req.body.name).replace(/\s+/g, ' ').trim();
      if (name.length < 2) {
        return res.status(400).json({ success: false, message: 'Name must be at least 2 characters' });
      }
      if (name.length > 60) {
        return res.status(400).json({ success: false, message: 'Name must be 60 characters or fewer' });
      }
      user.name = name;
    }
    if (req.body.phoneNumber !== undefined) {
      const phone = normalisePhone(req.body.phoneNumber);
      if (!phone) {
        return res.status(400).json({ success: false, message: 'Enter a valid Malaysian phone number, e.g. +60123456789' });
      }
      // Phone numbers double as a login identifier, so they must be unique.
      if (phone !== user.phoneNumber && (await User.exists({ phoneNumber: phone, _id: { $ne: user._id } }))) {
        return res.status(409).json({ success: false, message: 'Another account already uses this phone number' });
      }
      user.phoneNumber = phone;
    }
    if (req.body.division !== undefined) {
      user.division = String(req.body.division).replace(/ Division$/i, '').trim();
    }
    await user.save();

    if (user.name !== oldName) await propagateName(email, user.name);

    return res.json({ success: true, message: 'Profile updated', user: ownAccount(user) });
  } catch (error) {
    console.error('Update account failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to update your profile, please try again' });
  }
});

// PUT /api/users/addresses
// Body: { email, addresses: [...] } — replaces the whole address book.
// Exactly one address ends up as the default (the first one if none is).
router.put('/addresses', async (req, res) => {
  try {
    const email = normEmail(req.body.email);
    if (!email) return res.status(400).json({ success: false, message: 'email is required' });
    const list = Array.isArray(req.body.addresses) ? req.body.addresses : null;
    if (!list) return res.status(400).json({ success: false, message: 'addresses must be a list' });
    if (list.length > MAX_ADDRESSES) {
      return res.status(400).json({ success: false, message: `You can save up to ${MAX_ADDRESSES} addresses` });
    }

    const clean = [];
    for (const a of list) {
      const recipientName = String(a.recipientName || '').trim();
      const address = String(a.address || '').trim();
      const lat = Number(a.lat);
      const lng = Number(a.lng);
      if (!recipientName) return res.status(400).json({ success: false, message: 'Each address needs a recipient name' });
      if (!address) return res.status(400).json({ success: false, message: 'Each address needs the address details' });
      if (a.lat == null || a.lng == null || !Number.isFinite(lat) || !Number.isFinite(lng) ||
          Math.abs(lat) > 90 || Math.abs(lng) > 180) {
        return res.status(400).json({ success: false, message: `Pin "${address}" on the map so the delivery fee can be worked out` });
      }
      clean.push({
        ...(a.id && /^[a-f0-9]{24}$/i.test(String(a.id)) ? { _id: String(a.id) } : {}),
        label: ADDRESS_LABELS.includes(a.label) ? a.label : 'Other',
        recipientName,
        phone: a.phone ? normalisePhone(a.phone) || String(a.phone).trim() : '',
        address,
        division: String(a.division || '').trim(),
        lat,
        lng,
        isDefault: a.isDefault === true,
      });
    }
    const firstDefault = clean.findIndex((a) => a.isDefault);
    clean.forEach((a, i) => { a.isDefault = i === (firstDefault === -1 ? 0 : firstDefault); });

    const user = await User.findOneAndUpdate({ email }, { $set: { addresses: clean } }, { new: true, runValidators: true });
    if (!user) return res.status(404).json({ success: false, message: 'User not found' });
    return res.json({ success: true, addresses: user.addresses.map(publicAddress) });
  } catch (error) {
    console.error('Save addresses failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to save your addresses, please try again' });
  }
});

// POST /api/users/push-token  { email, token }
// Remembers this device for push notifications. A token belongs to one user
// at a time (the last one who logged in on that device).
router.post('/push-token', async (req, res) => {
  try {
    const email = normEmail(req.body.email);
    const token = req.body.token ? String(req.body.token).trim() : '';
    if (!email || !token || token.length > 4096) {
      return res.status(400).json({ success: false, message: 'email and token are required' });
    }
    await User.updateMany({ email: { $ne: email }, pushTokens: token }, { $pull: { pushTokens: token } });
    const user = await User.findOne({ email }).select('+pushTokens');
    if (!user) return res.status(404).json({ success: false, message: 'User not found' });
    // Newest last; keep the 5 most recent devices.
    user.pushTokens = [...user.pushTokens.filter((t) => t !== token), token].slice(-5);
    await user.save();
    return res.json({ success: true });
  } catch (error) {
    console.error('Save push token failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to turn on notifications' });
  }
});

// DELETE /api/users/push-token  { email, token }
// Called on sign-out so the device stops getting this user's pushes.
router.delete('/push-token', async (req, res) => {
  try {
    const email = normEmail(req.body.email);
    const token = req.body.token ? String(req.body.token).trim() : '';
    if (!email || !token) return res.status(400).json({ success: false, message: 'email and token are required' });
    await User.updateOne({ email }, { $pull: { pushTokens: token } });
    return res.json({ success: true });
  } catch (error) {
    console.error('Remove push token failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to turn off notifications' });
  }
});

// GET /api/users/support
// The account that answers "Chat with Support" in Profile: the first admin.
router.get('/support', async (req, res) => {
  try {
    const admin = await User.findOne({ isAdmin: true }).sort({ createdAt: 1 }).select('email name');
    if (!admin) {
      return res.status(404).json({ success: false, message: 'Support is not available right now' });
    }
    return res.json({ success: true, support: { email: admin.email, name: admin.name || 'SwkHarvest Support' } });
  } catch (error) {
    console.error('Fetch support contact failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to load support, please try again' });
  }
});

// GET /api/users/profile?email=someone@example.com
router.get('/profile', async (req, res) => {
  try {
    const email = normEmail(req.query.email);
    if (!email) {
      return res.status(400).json({ success: false, message: 'email is required' });
    }

    const user = await User.findOne({ email });
    if (!user) {
      return res.status(404).json({ success: false, message: 'User not found' });
    }

    const listingCount = await Listing.countDocuments({ farmerEmail: email });

    return res.json({ success: true, user: publicProfile(user, listingCount) });
  } catch (error) {
    console.error('Fetch profile failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to load profile, please try again' });
  }
});

// PUT /api/users/photo
// Body: { email, photo } — photo is a data:image/... URL, or '' to remove it.
router.put('/photo', async (req, res) => {
  try {
    const email = normEmail(req.body.email);
    const photo = req.body.photo ? String(req.body.photo) : '';

    if (!email) {
      return res.status(400).json({ success: false, message: 'email is required' });
    }
    if (photo && !photo.startsWith('data:image/')) {
      return res.status(400).json({ success: false, message: 'Photo must be an image' });
    }
    // ~1.5MB of base64; the app uploads a downsized picture well under this.
    if (photo.length > 2 * 1024 * 1024) {
      return res.status(400).json({ success: false, message: 'Photo is too large' });
    }

    const user = await User.findOneAndUpdate({ email }, { profilePhoto: photo }, { new: true });
    if (!user) {
      return res.status(404).json({ success: false, message: 'User not found' });
    }

    return res.json({ success: true, message: 'Profile photo updated', profilePhoto: user.profilePhoto });
  } catch (error) {
    console.error('Update profile photo failed:', error.message);
    return res.status(500).json({ success: false, message: 'Failed to update photo, please try again' });
  }
});

module.exports = router;
