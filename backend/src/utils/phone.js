// Malaysian phone numbers, shared by registration, the profile and orders.

// Accept "+60 12-345 6789", "0123456789", etc. and return +60XXXXXXXXX,
// or null if it isn't a valid Malaysian number (8-10 digits after +60).
const normalisePhone = (value) => {
  const digits = String(value || '')
    .replace(/\D/g, '')
    .replace(/^60/, '')
    .replace(/^0+/, '');
  return /^[1-9]\d{7,9}$/.test(digits) ? `+60${digits}` : null;
};

module.exports = { normalisePhone };
