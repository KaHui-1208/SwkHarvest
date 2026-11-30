const express = require('express');

const Request = require('../models/Request');
const User = require('../models/User');
const { requireVerified } = require('../utils/verification');

const router = express.Router();

// Time limits a request can be posted for, in hours. The shortest one is the
// "Emergency" post.
const EMERGENCY_HOURS = 1;
const ALLOWED_DURATION_HOURS = [EMERGENCY_HOURS, 3, 8, 24, 72, 168, 336, 720];

// Shape a Mongo request document the way the app's UI expects. `poster` is
// the posting user's { rating, ratingCount }, when known.
const publicRequest = (request, poster) => ({
  id: request._id,
  title: request.title,
  category: request.category,
  location: request.location,
  quantity: request.quantity,
  maxPrice: request.maxPrice,
  details: request.details,
  tags: request.tags,
  imageUrl: request.imageUrl,
  durationHours: request.durationHours ?? (request.durationDays || 0) * 24,
  isEmergency: request.isEmergency === true,
  expiresAt: request.expiresAt,
  buyerName: request.buyerName,
  buyerEmail: request.buyerEmail,
  buyerRating: poster && typeof poster.rating === 'number' ? poster.rating : null,
  buyerRatingCount: poster ? poster.ratingCount || 0 : 0,
  buyerVerified: poster ? poster.verified === true : false,
  createdAt: request.createdAt,
});

// Attaches each poster's real rating (from their user account) to requests.
const withPosterRatings = async (requests) => {
  const emails = [...new Set(requests.map((r) => r.buyerEmail))];
  const users = await User.find({ email: { $in: emails } }).select('email rating ratingCount verified');
  const byEmail = new Map(users.map((u) => [u.email, u]));
  return requests.map((r) => publicRequest(r, byEmail.get(r.buyerEmail)));
};

const cleanTags = (tags) => (Array.isArray(tags) ? tags.map(String) : []);
const cleanPrice = (value) => {
  const price = Number(value);
  return Number.isFinite(price) && price > 0 ? price : null;
};

// GET /api/requests
// Returns every request that hasn't passed its time limit yet: emergency
// posts pinned first, then newest first.
router.get('/', async (req, res) => {
  try {
    const all = await Request.find({ expiresAt: { $gt: new Date() } }).sort({
      isEmergency: -1,
      createdAt: -1,
    });
    // Requests of suspended accounts are left out.
    const suspended = new Set(
      (await User.find({ email: { $in: [...new Set(all.map((r) => r.buyerEmail))] }, 'suspension.active': true }).select('email'))
        .map((u) => u.email)
    );
    const requests = all.filter((r) => !suspended.has(r.buyerEmail));

    return res.json({
      success: true,
      requests: await withPosterRatings(requests),
    });
  } catch (error) {
    console.error('Fetch requests failed:', error.message);
    return res
      .status(500)
      .json({ success: false, message: 'Failed to load requests, please try again' });
  }
});

// POST /api/requests
// Posts a new sourcing request that stays live for `durationHours`.
router.post('/', async (req, res) => {
  try {
    if (!requireVerified(req, res, 'post requests')) return;
    const {
      title,
      category,
      location,
      quantity,
      maxPrice,
      details,
      tags,
      imageUrl,
      durationHours,
      buyerName,
      buyerEmail,
    } = req.body;

    if (!title || !buyerEmail) {
      return res
        .status(400)
        .json({ success: false, message: 'Request title and account are required' });
    }

    const hours = Number(durationHours);
    if (!ALLOWED_DURATION_HOURS.includes(hours)) {
      return res
        .status(400)
        .json({ success: false, message: 'Choose a valid time limit for the request' });
    }

    const request = await Request.create({
      title: String(title).trim(),
      category: category ? String(category).trim() : 'Other',
      location: location ? String(location).trim() : '',
      quantity: quantity ? String(quantity).trim() : 'Negotiable',
      maxPrice: cleanPrice(maxPrice),
      details: details ? String(details).trim() : '',
      tags: cleanTags(tags),
      imageUrl: imageUrl ? String(imageUrl) : '',
      durationHours: hours,
      isEmergency: hours === EMERGENCY_HOURS,
      expiresAt: new Date(Date.now() + hours * 60 * 60 * 1000),
      buyerName: buyerName ? String(buyerName).trim() : 'User',
      buyerEmail: String(buyerEmail).toLowerCase().trim(),
    });

    return res.status(201).json({
      success: true,
      message: 'Request posted successfully',
      request: (await withPosterRatings([request]))[0],
    });
  } catch (error) {
    console.error('Create request failed:', error.message);
    return res
      .status(500)
      .json({ success: false, message: 'Failed to post request, please try again' });
  }
});

// PUT /api/requests/:id
// Updates a request's details. The time limit is kept as originally posted.
// `buyerEmail` must match the request's owner.
router.put('/:id', async (req, res) => {
  try {
    if (!requireVerified(req, res, 'edit requests')) return;
    const {
      title,
      category,
      location,
      quantity,
      maxPrice,
      details,
      tags,
      imageUrl,
      buyerEmail,
    } = req.body;

    if (!title) {
      return res.status(400).json({ success: false, message: 'Request title is required' });
    }

    const request = await Request.findById(req.params.id);
    if (!request) {
      return res.status(404).json({ success: false, message: 'Request not found' });
    }

    if (request.buyerEmail !== String(buyerEmail || '').toLowerCase().trim()) {
      return res
        .status(403)
        .json({ success: false, message: 'You can only edit your own requests' });
    }

    request.title = String(title).trim();
    if (category !== undefined) request.category = String(category).trim();
    if (location !== undefined) request.location = String(location).trim();
    if (quantity !== undefined) request.quantity = String(quantity).trim() || 'Negotiable';
    if (maxPrice !== undefined) request.maxPrice = cleanPrice(maxPrice);
    if (details !== undefined) request.details = String(details).trim();
    if (tags !== undefined) request.tags = cleanTags(tags);
    // '' removes the sample photo.
    if (imageUrl !== undefined) request.imageUrl = String(imageUrl);

    await request.save();

    return res.json({
      success: true,
      message: 'Request updated successfully',
      request: (await withPosterRatings([request]))[0],
    });
  } catch (error) {
    console.error('Update request failed:', error.message);
    return res
      .status(500)
      .json({ success: false, message: 'Failed to update request, please try again' });
  }
});

// DELETE /api/requests/:id?email=buyer@example.com
// Deletes a request; only its owner may do so.
router.delete('/:id', async (req, res) => {
  try {
    const email = req.query.email ? String(req.query.email).toLowerCase().trim() : '';

    const request = await Request.findById(req.params.id);
    if (!request) {
      return res.status(404).json({ success: false, message: 'Request not found' });
    }

    if (request.buyerEmail !== email) {
      return res
        .status(403)
        .json({ success: false, message: 'You can only delete your own requests' });
    }

    await request.deleteOne();

    return res.json({ success: true, message: 'Request deleted successfully' });
  } catch (error) {
    console.error('Delete request failed:', error.message);
    return res
      .status(500)
      .json({ success: false, message: 'Failed to delete request, please try again' });
  }
});

module.exports = router;
