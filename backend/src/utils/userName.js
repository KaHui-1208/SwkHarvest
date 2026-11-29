const Listing = require('../models/Listing');
const Request = require('../models/Request');
const Conversation = require('../models/Conversation');

// Copies a user's new name onto their listings, requests and chats. Past
// orders keep the old name.
const propagateName = (email, name) => {
  const key = `names.${email.replace(/\./g, '․')}`; // same key encoding as chatRoutes
  return Promise.all([
    Listing.updateMany({ farmerEmail: email }, { $set: { farmerName: name } }),
    Request.updateMany({ buyerEmail: email }, { $set: { buyerName: name } }),
    Conversation.updateMany({ participants: email }, { $set: { [key]: name } }),
  ]);
};

module.exports = { propagateName };
