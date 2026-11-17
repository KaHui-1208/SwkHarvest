const mongoose = require('mongoose');

const listingSchema = new mongoose.Schema(
  {
    name: {
      type: String,
      required: true,
      trim: true,
    },
    price: {
      type: Number,
      required: true,
      default: 0,
    },
    stock: {
      type: Number,
      required: true,
      default: 0,
    },
    category: {
      type: String,
      trim: true,
      default: '',
    },
    location: {
      type: String,
      trim: true,
      default: '',
    },
    tags: {
      type: [String],
      default: [],
    },
    // Display photo for the listing, stored as a URL or base64 data URL.
    imageUrl: {
      type: String,
      default: '',
    },
    isFree: {
      type: Boolean,
      default: false,
    },
    isLimitedTime: {
      type: Boolean,
      default: false,
    },
    durationValue: {
      type: Number,
      default: null,
    },
    durationUnit: {
      type: String,
      enum: ['Hours', 'Days'],
      default: 'Hours',
    },
    // How the buyer can receive the produce — at least one must be offered.
    offersSelfPickup: {
      type: Boolean,
      default: true,
    },
    offersDelivery: {
      type: Boolean,
      default: false,
    },
    // Where buyers collect self-pickup orders. Required when self-pickup is
    // offered: typed by the farmer or filled from a spot picked on the map
    // (pickupLat / pickupLng are set only when picked on the map).
    pickupAddress: {
      type: String,
      trim: true,
      default: '',
    },
    pickupLat: {
      type: Number,
      default: null,
    },
    // The seller's own delivery vehicle (an id from utils/deliveryFare.js,
    // e.g. 'van'). Required when delivery is offered; sets the base fare.
    deliveryVehicle: {
      type: String,
      default: '',
    },
    pickupLng: {
      type: Number,
      default: null,
    },
    // Null until the listing has received a real review/rating — new
    // listings should never appear pre-rated.
    rating: {
      type: Number,
      default: null,
    },
    // Owner of the listing. No auth/session tokens exist yet, so the farmer
    // is identified by the account fields already known to the app.
    farmerName: {
      type: String,
      required: true,
      trim: true,
    },
    farmerEmail: {
      type: String,
      required: true,
      lowercase: true,
      trim: true,
    },
  },
  { timestamps: true }
);

module.exports = mongoose.model('Listing', listingSchema);
