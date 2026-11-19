const mongoose = require('mongoose');

// A saved delivery address (like an e-commerce address book). One of the
// user's addresses is the default and is picked first at checkout.
const addressSchema = new mongoose.Schema({
  label: { type: String, enum: ['Home', 'Work', 'Farm', 'Other'], default: 'Home' },
  recipientName: { type: String, trim: true, required: true },
  phone: { type: String, trim: true, default: '' },
  address: { type: String, trim: true, required: true },
  // Sarawak division, e.g. "Kuching Division".
  division: { type: String, trim: true, default: '' },
  // Map pin, needed to work out the delivery fee.
  lat: { type: Number, required: true },
  lng: { type: Number, required: true },
  isDefault: { type: Boolean, default: false },
});

const userSchema = new mongoose.Schema(
  {
    name: {
      type: String,
      required: true,
      trim: true,
    },
    email: {
      type: String,
      required: true,
      unique: true,
      lowercase: true,
      trim: true,
    },
    // Malaysian phone number in international format, e.g. +60123456789
    phoneNumber: {
      type: String,
      trim: true,
      default: '',
    },
    password: {
      type: String,
      required: true,
      select: false,
    },
    // 'personal' or 'business'
    accountType: {
      type: String,
      enum: ['personal', 'business'],
      default: 'personal',
    },
    // 'farmer' or 'partner' (buyer)
    role: {
      type: String,
      enum: ['farmer', 'partner'],
      default: 'farmer',
    },
    // 'ic' for personal, 'ssm' for business
    verificationType: {
      type: String,
      enum: ['ic', 'ssm'],
      default: 'ic',
    },
    // IC number (personal) or SSM registration number (business)
    idNumber: {
      type: String,
      required: true,
      trim: true,
    },
    // Company / organisation name (business only)
    entityName: {
      type: String,
      trim: true,
      default: '',
    },
    division: {
      type: String,
      trim: true,
      default: '',
    },
    // Uploaded identity card images, stored as base64 data URLs.
    // Personal accounts must provide both the front and the back of the MyKAD.
    identityCardFront: {
      data: { type: String, default: '' },
      fileName: { type: String, default: '' },
    },
    identityCardBack: {
      data: { type: String, default: '' },
      fileName: { type: String, default: '' },
    },
    // Business accounts: uploaded SSM registration certificate (base64 data URL)
    businessCertificate: {
      data: { type: String, default: '' },
      fileName: { type: String, default: '' },
    },
    // Profile picture shown in chats and on the public profile, stored as a
    // small base64 data URL (the app downsizes it before upload).
    profilePhoto: {
      type: String,
      default: '',
    },
    verified: {
      type: Boolean,
      default: false,
    },
    // Average review score (1-5) and number of reviews received. Null/0
    // until the user has actually been reviewed, so nobody shows a rating
    // they haven't earned.
    rating: {
      type: Number,
      default: null,
    },
    ratingCount: {
      type: Number,
      default: 0,
    },
    addresses: {
      type: [addressSchema],
      default: [],
    },
    // Firebase Cloud Messaging tokens, one per phone / tablet the user is
    // logged in on. Used to send push notifications.
    pushTokens: {
      type: [String],
      default: [],
      select: false,
    },
  },
  { timestamps: true }
);

module.exports = mongoose.model('User', userSchema);
