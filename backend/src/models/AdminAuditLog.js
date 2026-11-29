const mongoose = require('mongoose');

// One entry per admin action (verification decisions, account edits,
// suspensions, deletions). Append-only: no route updates or deletes these.
// The target's email and name are copied in, so the history still reads
// after the account itself has been deleted.
const ACTIONS = [
  'verification.approve',
  'verification.reject',
  'user.edit',
  'user.suspend',
  'user.unsuspend',
  'user.delete',
];

const adminAuditLogSchema = new mongoose.Schema(
  {
    action: { type: String, enum: ACTIONS, required: true },
    adminId: { type: mongoose.Schema.Types.ObjectId, required: true, index: true },
    adminEmail: { type: String, required: true },
    targetUserId: { type: mongoose.Schema.Types.ObjectId, required: true, index: true },
    targetEmail: { type: String, default: '' },
    targetName: { type: String, default: '' },
    reason: { type: String, default: '' },
    // Edits: one entry per changed field.
    changes: {
      type: [new mongoose.Schema({ field: String, from: mongoose.Schema.Types.Mixed, to: mongoose.Schema.Types.Mixed }, { _id: false })],
      default: [],
    },
    // Anything else worth keeping, e.g. the verification status before /
    // after and which submission (attempt) was decided.
    details: { type: Object, default: {} },
    ip: { type: String, default: '' },
    at: { type: Date, default: Date.now, index: true },
  },
  { versionKey: false }
);

adminAuditLogSchema.index({ targetUserId: 1, at: -1 });

const AdminAuditLog = mongoose.model('AdminAuditLog', adminAuditLogSchema);
AdminAuditLog.ACTIONS = ACTIONS;

module.exports = AdminAuditLog;
