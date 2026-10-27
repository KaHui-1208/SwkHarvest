const mongoose = require('mongoose');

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
  },
  { timestamps: true }
);

module.exports = mongoose.model('User', userSchema);
