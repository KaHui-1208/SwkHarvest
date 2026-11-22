// When limited-time listings end. Used by the listing and order routes.

const durationMs = (value, unit) =>
  (Number(value) || 24) * (unit === 'Days' ? 24 : 1) * 60 * 60 * 1000;

// When a limited-time listing ends (null = no time limit). Old listings saved
// before expiresAt existed count from when they were posted.
const expiryOf = (listing) => {
  if (!listing.isLimitedTime) return null;
  if (listing.expiresAt) return listing.expiresAt;
  const posted = listing.createdAt ? new Date(listing.createdAt).getTime() : Date.now();
  return new Date(posted + durationMs(listing.durationValue, listing.durationUnit));
};

const isListingExpired = (listing) => {
  const end = expiryOf(listing);
  return end != null && new Date(end).getTime() <= Date.now();
};

module.exports = { durationMs, expiryOf, isListingExpired };
