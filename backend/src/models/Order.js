const mongoose = require('mongoose');

// An order between a buyer and a seller. It is created either when a buyer
// accepts a seller's deal proposal in chat, or when a buyer places an order on
// a marketplace listing. The seller sees it under "My Contract", the buyer
// under "My Order".
const orderSchema = new mongoose.Schema(
  {
    // Short human-readable reference, e.g. ORD-3F9A2C.
    orderNumber: {
      type: String,
      required: true,
      unique: true,
    },
    item: {
      type: String,
      required: true,
      trim: true,
    },
    quantity: {
      type: Number,
      required: true,
    },
    unit: {
      type: String,
      required: true,
    },
    pricePerUnit: {
      type: Number,
      required: true,
    },
    totalPrice: {
      type: Number,
      required: true,
    },
    method: {
      type: String,
      enum: ['delivery', 'collection'],
      required: true,
    },
    // Agreed delivery / collection date. Marketplace orders have no agreed
    // date yet, so it is optional.
    date: {
      type: Date,
      default: null,
    },
    // Where the buyer wants marketplace orders delivered.
    deliveryAddress: {
      type: String,
      trim: true,
      default: '',
    },
    // Map pin of the delivery address, when the buyer selected it on the map.
    deliveryLat: {
      type: Number,
      default: null,
    },
    deliveryLng: {
      type: Number,
      default: null,
    },
    // Where the buyer collects self-pickup marketplace orders (the listing's
    // location at the time of ordering).
    pickupLocation: {
      type: String,
      trim: true,
      default: '',
    },
    // Map pin of the pickup point, when the farmer selected it on the map.
    pickupLat: {
      type: Number,
      default: null,
    },
    pickupLng: {
      type: Number,
      default: null,
    },
    // Logistics & escrow fee added at marketplace checkout (already included
    // in totalPrice).
    serviceFee: {
      type: Number,
      default: 0,
    },
    source: {
      type: String,
      enum: ['deal', 'marketplace'],
      default: 'deal',
    },
    // The marketplace listing this order was placed on.
    listing: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Listing',
      default: null,
    },
    // Fulfilment progress:
    //   delivery:   Preparing -> Ready to Deliver -> On the Way -> Arrived (photo proof)
    //   collection: Preparing -> Ready for Pickup -> Picked Up (photo proof)
    status: {
      type: String,
      default: 'Preparing',
    },
    // Every status change, oldest first, for the transaction history.
    statusHistory: {
      type: [
        {
          _id: false,
          status: { type: String, required: true },
          at: { type: Date, default: Date.now },
          by: { type: String, default: '' },
        },
      ],
      default: () => [{ status: 'Preparing', at: new Date() }],
    },
    // Camera photo (base64 data URL) taken when the order arrived / was
    // picked up.
    proofImage: {
      type: String,
      default: '',
    },
    proofAt: {
      type: Date,
      default: null,
    },
    // Review the buyer gives the seller once the order is completed.
    sellerRating: { type: Number, min: 1, max: 5, default: null },
    sellerFeedback: { type: String, trim: true, default: '' },
    sellerReviewedAt: { type: Date, default: null },
    // Review the seller gives the buyer once the order is completed.
    buyerRating: { type: Number, min: 1, max: 5, default: null },
    buyerFeedback: { type: String, trim: true, default: '' },
    buyerReviewedAt: { type: Date, default: null },
    sellerEmail: {
      type: String,
      required: true,
      lowercase: true,
      trim: true,
    },
    sellerName: {
      type: String,
      trim: true,
      default: '',
    },
    buyerEmail: {
      type: String,
      required: true,
      lowercase: true,
      trim: true,
    },
    buyerName: {
      type: String,
      trim: true,
      default: '',
    },
    conversation: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Conversation',
    },
    // The accepted deal message (deal orders only).
    dealMessage: {
      type: mongoose.Schema.Types.ObjectId,
      ref: 'Message',
    },
  },
  { timestamps: true }
);

orderSchema.index({ sellerEmail: 1, createdAt: -1 });
orderSchema.index({ buyerEmail: 1, createdAt: -1 });
// One deal can't create two orders. Partial so marketplace orders (which have
// no deal message) don't collide with each other.
orderSchema.index(
  { dealMessage: 1 },
  { unique: true, partialFilterExpression: { dealMessage: { $type: 'objectId' } } }
);

module.exports = mongoose.model('Order', orderSchema);
