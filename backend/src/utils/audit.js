const AdminAuditLog = require('../models/AdminAuditLog');

// Writes one admin audit entry (models/AdminAuditLog.js). Called after the
// action itself succeeded. Never throws: a failed write is logged loudly so
// the action isn't reported as failed when it actually happened.
const recordAudit = async (req, action, target, { reason = '', changes = [], details = {} } = {}) => {
  try {
    await AdminAuditLog.create({
      action,
      adminId: req.user._id,
      adminEmail: req.user.email,
      targetUserId: target._id,
      targetEmail: target.email || '',
      targetName: target.name || '',
      reason: String(reason || '').slice(0, 500),
      changes,
      details,
      ip: String(req.headers['x-forwarded-for'] || req.ip || '').split(',')[0].trim(),
      at: new Date(),
    });
  } catch (error) {
    console.error(`AUDIT WRITE FAILED (${action} on ${target._id} by ${req.user.email}):`, error.message);
  }
};

module.exports = { recordAudit };
