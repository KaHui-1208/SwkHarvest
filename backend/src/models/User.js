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
    // What is shown for the IC / SSM number. For MyKad only the last 4
    // digits are kept (XXXXXX-XX-5819); the SSM number is public, so it is
    // kept in full.
    idNumber: {
      type: String,
      required: true,
      trim: true,
    },
    // HMAC of the full IC / SSM number (utils/idHash.js). Unique, so one
    // IC / SSM number = one account. Missing on accounts that could not be
    // hashed (see scripts/migrate-verification.js).
    idHash: {
      type: String,
      unique: true,
      sparse: true,
      select: false,
    },
    // SHA-256 of each uploaded MyKad / SSM image, so a photo can't be reused
    // for another account.
    documentHashes: {
      type: [String],
      default: [],
      index: true,
      select: false,
    },
    // Set by the server only (never from the app):
    //   verified    passed automatically: OCR matched (and, for MyKAD, the
    //               face check matched), or approved by an admin
    //   pending     the automatic face check is still running (faceJobs.js)
    //   rejected    the face check did not match the MyKAD (or an admin
    //               rejected it); the user can redo it
    //   unverified  not passed yet / no documents; rescan in Profile
    verificationStatus: {
      type: String,
      enum: ['unverified', 'pending', 'verified', 'rejected'],
      default: 'unverified',
    },
    // Short reason shown to the user, e.g. "IC number matched the card".
    verificationNote: {
      type: String,
      default: '',
    },
    verifiedAt: { type: Date, default: null },
    // Admins review 'pending' accounts (requirements Part D 5.5). Set with
    // scripts/make-admin.js, never from the app.
    isAdmin: { type: Boolean, default: false },
    // Who changed the verification status, when and why (newest last).
    verificationHistory: {
      type: [
        new mongoose.Schema(
          {
            status: String,
            note: String,
            by: String, // 'ocr', 'user' (rescan) or the admin's email
            at: { type: Date, default: Date.now },
          },
          { _id: false }
        ),
      ],
      default: [],
      select: false,
    },
    // 'ocr', 'legacy' (verified before 22 Nov 2026) or an admin's user id
    verifiedBy: { type: String, default: '' },
    // Counts the user's document resubmissions (Profile > Verification).
    // An admin decision names the submission it is for, so one submission
    // can only be decided once; a resubmission after a rejection is a new
    // request with a new number. Missing on older accounts = 0.
    verificationAttempt: { type: Number, default: 0 },
    // Set by an admin. A suspended account can't log in and every login
    // token it had stops working (tokenVersion is bumped too).
    suspension: {
      active: { type: Boolean, default: false },
      reason: { type: String, default: '' },
      at: { type: Date, default: null },
      by: { type: String, default: '' }, // admin's email
    },
    // Live selfie check for Personal (MyKad) accounts - see utils/faceMatch.js.
    //   checking  waiting for / running the background check
    //   verified  live + face matched the MyKAD photo
    //   failed    not live, a different face, or no photo found on the
    //             MyKAD (user retries from Profile)
    //   pending   only on accounts from before the check became automatic
    //   none      no face check (business accounts, older accounts)
    // ocrStatus / ocrNote keep the MyKAD OCR result so the final status can
    // be worked out when the background check finishes.
    faceVerification: {
      status: {
        type: String,
        enum: ['none', 'checking', 'verified', 'pending', 'failed'],
        default: 'none',
      },
      note: { type: String, default: '' },
      distance: { type: Number, default: null },
      livenessPassed: { type: Boolean, default: false },
      liveness: { type: Object, default: null },
      engine: { type: String, default: '' },
      checkedAt: { type: Date, default: null },
      ocrStatus: { type: String, default: '' },
      ocrNote: { type: String, default: '' },
      // When the user agreed to the live selfie on the app's consent screen.
      consentAt: { type: Date, default: null },
      // Engine failures so far for this check (it is retried automatically).
      attempts: { type: Number, default: 0 },
    },
    // "Ask an admin for help" (camera can't pass the automatic check): the
    // submission it was for, the user's note and when. See canAskAdmin in
    // utils/adminRules.js.
    adminHelp: {
      attempt: { type: Number, default: null },
      note: { type: String, default: '' },
      at: { type: Date, default: null },
    },
    // Random id of the app's registration form. If the app times out but
    // the server still created the account, pressing "Create Account" again
    // sends the same id and just gets this account back (no "already
    // exists" error, no second account). See POST /api/auth/register.
    registrationKey: { type: String, index: true, sparse: true, select: false },
    // The three live photos (data URLs). Kept only while the check runs or
    // an admin still has to look at them; deleted once decided.
    faceSelfie: { type: String, default: '', select: false },
    faceSideA: { type: String, default: '', select: false },
    faceSideB: { type: String, default: '', select: false },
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
    // true only when verificationStatus is 'verified' (kept for the badges).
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
    // Bumped when the password is reset: every login token issued before
    // stops working (signs the user out on all devices).
    tokenVersion: {
      type: Number,
      default: 0,
    },
    // Forgot password: a 6-digit code emailed to the user, stored hashed.
    passwordReset: {
      type: new mongoose.Schema(
        {
          codeHash: { type: String, default: '' },
          expiresAt: { type: Date, default: null },
          attempts: { type: Number, default: 0 },
          requestedAt: { type: Date, default: null },
        },
        { _id: false }
      ),
      default: () => ({}),
      select: false,
    },
  },
  { timestamps: true }
);

module.exports = mongoose.model('User', userSchema);
