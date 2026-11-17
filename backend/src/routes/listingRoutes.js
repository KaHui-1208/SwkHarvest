const express = require('express');

const Listing = require('../models/Listing');
const { isVehicle } = require('../utils/deliveryFare');

const router = express.Router();

// Shape a Mongo listing document the way the app's UI expects.
const publicListing = (listing) => ({
  id: listing._id,
  name: listing.name,
  farmer: listing.farmerName,
  farmerEmail: listing.farmerEmail,
  location: listing.location,
  category: listing.category,
  price: listing.price,
  stock: listing.stock,
  rating: listing.rating,
  tags: listing.tags,
  imageUrl: listing.imageUrl,
  isFree: listing.isFree,
  isLimitedTime: listing.isLimitedTime,
  durationValue: listing.durationValue,
  durationUnit: listing.durationUnit,
  offersSelfPickup: listing.offersSelfPickup !== false,
  offersDelivery: listing.offersDelivery === true,
  pickupAddress: listing.pickupAddress || '',
  pickupLat: listing.pickupLat,
  pickupLng: listing.pickupLng,
  deliveryVehicle: listing.deliveryVehicle || '',
  createdAt: listing.createdAt,
});

// Reads the pickup point from a request body. Coordinates are kept only when
// both are valid numbers.
const readPickup = (body) => {
  const lat = Number(body.pickupLat);
  const lng = Number(body.pickupLng);
  const hasCoords =
    body.pickupLat !== null && body.pickupLat !== undefined && body.pickupLat !== '' &&
    body.pickupLng !== null && body.pickupLng !== undefined && body.pickupLng !== '' &&
    Number.isFinite(lat) && Number.isFinite(lng) &&
    Math.abs(lat) <= 90 && Math.abs(lng) <= 180;
  return {
    pickupAddress: body.pickupAddress ? String(body.pickupAddress).trim() : '',
    pickupLat: hasCoords ? lat : null,
    pickupLng: hasCoords ? lng : null,
  };
};

const PICKUP_REQUIRED_MESSAGE =
  'Self-pickup needs a pickup address: type it in or select the location on the map';
// Delivery is priced by road distance from the farm, so it needs a map pin.
const VEHICLE_REQUIRED_MESSAGE = 'Delivery needs your delivery vehicle: choose the vehicle you deliver with';
const FARM_PIN_REQUIRED_MESSAGE =
  'Delivery needs your farm location: tap "Select on Map" so the delivery fee can be worked out';

// GET /api/listings
// Returns every published listing across all farmers, newest first, for the
// marketplace / Browse Crops view (a farmer's own posts are included).
router.get('/', async (req, res) => {
  try {
    const listings = await Listing.find({}).sort({ createdAt: -1 });

    return res.json({
      success: true,
      listings: listings.map(publicListing),
    });
  } catch (error) {
    console.error('Fetch marketplace listings failed:', error.message);
    return res
      .status(500)
      .json({ success: false, message: 'Failed to load marketplace listings, please try again' });
  }
});

// POST /api/listings
// Creates a new harvest listing for a farmer.
router.post('/', async (req, res) => {
  try {
    const {
      name,
      price,
      stock,
      category,
      location,
      tags,
      imageUrl,
      isFree,
      isLimitedTime,
      durationValue,
      durationUnit,
      offersSelfPickup,
      offersDelivery,
      farmerName,
      farmerEmail,
    } = req.body;

    if (!name || !farmerEmail) {
      return res
        .status(400)
        .json({ success: false, message: 'Produce name and farmer account are required' });
    }

    // Older clients that don't send these fields fall back to self-pickup only.
    const pickup = offersSelfPickup === undefined ? true : Boolean(offersSelfPickup);
    const delivery = Boolean(offersDelivery);
    if (!pickup && !delivery) {
      return res
        .status(400)
        .json({ success: false, message: 'Choose at least one option: self-pickup or delivery' });
    }

    const pickupPoint = readPickup(req.body);
    if (pickup && !pickupPoint.pickupAddress && pickupPoint.pickupLat === null) {
      return res.status(400).json({ success: false, message: PICKUP_REQUIRED_MESSAGE });
    }
    if (delivery && pickupPoint.pickupLat === null) {
      return res.status(400).json({ success: false, message: FARM_PIN_REQUIRED_MESSAGE });
    }
    const deliveryVehicle = req.body.deliveryVehicle ? String(req.body.deliveryVehicle) : '';
    if (delivery && !isVehicle(deliveryVehicle)) {
      return res.status(400).json({ success: false, message: VEHICLE_REQUIRED_MESSAGE });
    }

    const listing = await Listing.create({
      name: String(name).trim(),
      price: isFree ? 0 : Number(price) || 0,
      stock: Number(stock) || 0,
      category: category ? String(category).trim() : '',
      location: location ? String(location).trim() : '',
      tags: Array.isArray(tags) ? tags.map(String) : [],
      imageUrl: imageUrl ? String(imageUrl) : '',
      isFree: Boolean(isFree),
      isLimitedTime: Boolean(isLimitedTime),
      durationValue: isLimitedTime ? Number(durationValue) || 24 : null,
      durationUnit: durationUnit === 'Days' ? 'Days' : 'Hours',
      offersSelfPickup: pickup,
      offersDelivery: delivery,
      ...(pickup || delivery ? pickupPoint : {}),
      deliveryVehicle: delivery ? deliveryVehicle : '',
      farmerName: farmerName ? String(farmerName).trim() : 'Farmer',
      farmerEmail: String(farmerEmail).toLowerCase().trim(),
    });

    return res.status(201).json({
      success: true,
      message: 'Listing posted successfully',
      listing: publicListing(listing),
    });
  } catch (error) {
    console.error('Create listing failed:', error.message);
    return res
      .status(500)
      .json({ success: false, message: 'Failed to post listing, please try again' });
  }
});

// GET /api/listings/mine?email=farmer@example.com
// Returns every listing owned by the given farmer, newest first.
router.get('/mine', async (req, res) => {
  try {
    const email = req.query.email ? String(req.query.email).toLowerCase().trim() : '';
    if (!email) {
      return res.status(400).json({ success: false, message: 'email is required' });
    }

    const listings = await Listing.find({ farmerEmail: email }).sort({ createdAt: -1 });

    return res.json({
      success: true,
      listings: listings.map(publicListing),
    });
  } catch (error) {
    console.error('Fetch listings failed:', error.message);
    return res
      .status(500)
      .json({ success: false, message: 'Failed to load listings, please try again' });
  }
});

// PUT /api/listings/:id
// Updates every editable field of a listing. `farmerEmail`, when supplied,
// must match the listing's owner.
router.put('/:id', async (req, res) => {
  try {
    const {
      name,
      price,
      stock,
      category,
      location,
      tags,
      imageUrl,
      isFree,
      isLimitedTime,
      durationValue,
      durationUnit,
      offersSelfPickup,
      offersDelivery,
      farmerEmail,
    } = req.body;

    if (!name) {
      return res.status(400).json({ success: false, message: 'Produce name is required' });
    }

    const listing = await Listing.findById(req.params.id);
    if (!listing) {
      return res.status(404).json({ success: false, message: 'Listing not found' });
    }

    if (farmerEmail && listing.farmerEmail !== String(farmerEmail).toLowerCase().trim()) {
      return res
        .status(403)
        .json({ success: false, message: 'You can only edit your own listings' });
    }

    listing.name = String(name).trim();
    listing.price = isFree ? 0 : Number(price) || 0;
    listing.stock = Number(stock) || 0;
    if (category !== undefined) listing.category = String(category).trim();
    if (location !== undefined) listing.location = String(location).trim();
    if (Array.isArray(tags)) listing.tags = tags.map(String);
    if (imageUrl !== undefined) listing.imageUrl = String(imageUrl);
    listing.isFree = Boolean(isFree);
    listing.isLimitedTime = Boolean(isLimitedTime);
    listing.durationValue = isLimitedTime ? Number(durationValue) || 24 : null;
    listing.durationUnit = durationUnit === 'Days' ? 'Days' : 'Hours';
    if (offersSelfPickup !== undefined) listing.offersSelfPickup = Boolean(offersSelfPickup);
    if (offersDelivery !== undefined) listing.offersDelivery = Boolean(offersDelivery);
    if (!listing.offersSelfPickup && !listing.offersDelivery) {
      return res
        .status(400)
        .json({ success: false, message: 'Choose at least one option: self-pickup or delivery' });
    }

    // Only replace the pickup point when the app sends one.
    if (req.body.pickupAddress !== undefined || req.body.pickupLat !== undefined) {
      Object.assign(listing, readPickup(req.body));
    }
    if (listing.offersSelfPickup && !listing.pickupAddress && listing.pickupLat == null) {
      return res.status(400).json({ success: false, message: PICKUP_REQUIRED_MESSAGE });
    }
    if (listing.offersDelivery && listing.pickupLat == null) {
      return res.status(400).json({ success: false, message: FARM_PIN_REQUIRED_MESSAGE });
    }
    if (req.body.deliveryVehicle !== undefined) listing.deliveryVehicle = String(req.body.deliveryVehicle || '');
    if (listing.offersDelivery && !isVehicle(listing.deliveryVehicle)) {
      return res.status(400).json({ success: false, message: VEHICLE_REQUIRED_MESSAGE });
    }

    await listing.save();

    return res.json({
      success: true,
      message: 'Listing updated successfully',
      listing: publicListing(listing),
    });
  } catch (error) {
    if (error.name === 'CastError') {
      return res.status(404).json({ success: false, message: 'Listing not found' });
    }
    console.error('Update listing failed:', error.message);
    return res
      .status(500)
      .json({ success: false, message: 'Failed to update listing, please try again' });
  }
});

// DELETE /api/listings/:id?email=farmer@example.com
// Deletes a listing. `email`, when supplied, must match the listing's owner.
router.delete('/:id', async (req, res) => {
  try {
    const email = req.query.email ? String(req.query.email).toLowerCase().trim() : '';

    const listing = await Listing.findById(req.params.id);
    if (!listing) {
      return res.status(404).json({ success: false, message: 'Listing not found' });
    }

    if (email && listing.farmerEmail !== email) {
      return res
        .status(403)
        .json({ success: false, message: 'You can only delete your own listings' });
    }

    await listing.deleteOne();

    return res.json({ success: true, message: 'Listing deleted successfully' });
  } catch (error) {
    if (error.name === 'CastError') {
      return res.status(404).json({ success: false, message: 'Listing not found' });
    }
    console.error('Delete listing failed:', error.message);
    return res
      .status(500)
      .json({ success: false, message: 'Failed to delete listing, please try again' });
  }
});

module.exports = router;
