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
    // SwkHarvest's escrow cut of the fee, in RM. The seller gets
    // totalPrice - platformFee. Null on orders made before 17 Nov 2026, where
    // the whole serviceFee was the platform's.
    platformFee: {
      type: Number,
      default: null,
    },
    // How serviceFee was worked out for delivery orders (see
    // utils/deliveryFare.js). Null for self-pickup and deal orders.
    deliveryFare: {
      type: {
        _id: false,
        vehicle: String,
        vehicleLabel: String,
        baseFare: Number,
        distanceKm: Number,
        // 'road' = driving distance; 'estimate' = routing was unavailable.
        distanceSource: String,
        extraKm: Number,
        mileageFee: Number,
        services: [{ _id: false, id: String, label: String, price: Number }],
        servicesFee: Number,
        total: Number,
      },
      default: null,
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
    //   delivery:   Preparing -> Ready to Deliver -> On the Way -> Arrived (seller, photo proof)
    //               -> Received (buyer confirms; releases the seller's payment)
    //   cash orders add a last step: -> Cash Collected (seller confirms)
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
    // Online payment through Stripe Checkout. The seller can only start
    // fulfilling the order (Preparing -> next step) once it is paid.
    paymentStatus: {
      type: String,
      enum: ['unpaid', 'paid'],
      default: 'unpaid',
    },
    // How the buyer pays: 'online' (Stripe, before the order starts) or 'cash'
    // (cash on delivery / pickup). Cash orders start without payment and end
    // with both sides confirming: the buyer confirms receiving the goods and
    // paying, then the seller confirms the cash was collected.
    paymentOption: {
      type: String,
      enum: ['online', 'cash'],
      default: 'online',
    },
    // Deal orders: after accepting in chat the buyer still has to choose how
    // to pay (online / cash) and, for delivery, where to deliver. Until then
    // it is 'pending' and the order can't be paid or started. Marketplace
    // orders get both at checkout, so they are 'confirmed' straight away.
    checkoutStatus: {
      type: String,
      enum: ['pending', 'confirmed'],
      default: 'confirmed',
    },
    checkoutConfirmedAt: { type: Date, default: null },
    paidAt: { type: Date, default: null },
    amountPaid: { type: Number, default: 0 },
    // e.g. "Visa •••• 4242" or "FPX Online Banking".
    paymentMethod: { type: String, default: '' },
    stripeSessionId: { type: String, default: '' },
    stripePaymentIntentId: { type: String, default: '' },
    // The buyer's charge (useful for refunds in the Stripe Dashboard).
    stripeChargeId: { type: String, default: '' },
    // In-app escrow for the seller's share (total minus the service fee):
    // 'held' once the buyer has paid, 'released' when the goods arrive /
    // are picked up. This is a record only - no money is transferred.
    sellerPayment: {
      type: String,
      enum: ['none', 'held', 'released'],
      default: 'none',
    },
    sellerAmount: { type: Number, default: 0 },
    sellerPaymentReleasedAt: { type: Date, default: null },
    // Buyer cancellation (status 'Cancelled'), allowed while 'Preparing'.
    // See utils/orderCancel.js for the reasons the buyer chooses from.
    cancelReason: { type: String, trim: true, default: '' },
    cancelNote: { type: String, trim: true, default: '' },
    cancelledAt: { type: Date, default: null },
    cancelledBy: { type: String, lowercase: true, trim: true, default: '' },
    // Stripe refund of an online payment when the order is cancelled.
    //   none -> processing (asking Stripe) -> pending | succeeded | failed
    refundStatus: {
      type: String,
      enum: ['none', 'processing', 'pending', 'succeeded', 'failed'],
      default: 'none',
    },
    refundId: { type: String, default: '' },
    refundAmount: { type: Number, default: 0 },
    // When SwkHarvest asked Stripe for the refund, and when Stripe completed it.
    refundRequestedAt: { type: Date, default: null },
    refundedAt: { type: Date, default: null },
    refundError: { type: String, default: '' },
    // Review the buyer gives the seller once the order is completed.
    sellerRating: { type: Number, min: 1, max: 5, default: null },
    sellerFeedback: { type: String, trim: true, default: '' },
    sellerReviewedAt: { type: Date, default: null },
    // Review the seller gives the buyer once the order is completed.
    buyerRating: { type: Number, min: 1, max: 5, default: null },
    buyerFeedback: { type: String, trim: true, default: '' },
    buyerReviewedAt: { type: Date, default: null },
    // Phone numbers saved when the order is placed, so the seller can call
    // the buyer on arrival and the buyer can call the seller at pickup.
    buyerPhone: { type: String, trim: true, default: '' },
    sellerPhone: { type: String, trim: true, default: '' },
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
