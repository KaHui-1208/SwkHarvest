const mongoose = require('mongoose');

const connectDatabase = async () => {
  try {
    await mongoose.connect(process.env.MONGODB_URI);

    console.log('MongoDB connected successfully');

    // The orders collection used to have a plain unique index on dealMessage,
    // which only allows one order without a deal (i.e. one marketplace order).
    // syncIndexes replaces it with the partial index defined in the model.
    try {
      await require('../models/Order').syncIndexes();
    } catch (error) {
      console.error('Order index sync failed:', error.message);
    }
  } catch (error) {
    console.error('MongoDB connection failed:', error.message);
    process.exit(1);
  }
};

module.exports = connectDatabase;