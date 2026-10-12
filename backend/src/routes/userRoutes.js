const express = require('express');

const User = require('../models/User');
const Listing = require('../models/Listing');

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
