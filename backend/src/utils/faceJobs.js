// Background face checks. Registration / rescan saves the account with
// faceVerification.status 'checking' and calls queueFaceCheck(); the check
// runs here one at a time (to keep memory low), then the final verification
// status is saved and the user is notified. Checks still 'checking' when the
// server restarts are picked up again by resumeFaceChecks().

const User = require('../models/User');
const { verifyFace } = require('./faceMatch');
const { notify } = require('./notify');

// Everything is decided automatically - no admin step:
//   OCR not verified   -> the OCR result (rescan the MyKAD first)
//   face verified      -> verified
//   face failed        -> rejected (shown to the user as "Failed"; retry in Profile)
const combine = (ocrStatus, ocrNote, face) => {
  if (ocrStatus !== 'verified') return { status: ocrStatus || 'unverified', note: ocrNote };
  if (face.status === 'verified') return { status: 'verified', note: `Verified automatically: your MyKAD matched and ${face.note.charAt(0).toLowerCase()}${face.note.slice(1)}` };
  return { status: 'rejected', note: face.note };
};

// When the face engine itself fails (crash, timeout, out of memory) the
// check is run again later instead of asking an admin.
const MAX_ATTEMPTS = 3;
const RETRY_DELAY_MS = 3 * 60 * 1000;

const queue = [];
let running = false;

const runOne = async (userId) => {
  const user = await User.findById(userId).select('+faceSelfie +faceSideA +faceSideB');
  if (!user || !user.faceVerification || user.faceVerification.status !== 'checking') return;

  const face = await verifyFace({
    icFront: user.identityCardFront && user.identityCardFront.data,
    selfie: user.faceSelfie,
    sideA: user.faceSideA,
    sideB: user.faceSideB,
  });
  const now = new Date();

  if (face.status === 'retry') {
    const attempts = (user.faceVerification.attempts || 0) + 1;
    if (attempts < MAX_ATTEMPTS) {
      await User.updateOne(
        { _id: user._id, 'faceVerification.status': 'checking' },
        { $set: { 'faceVerification.attempts': attempts } }
      );
      setTimeout(() => queueFaceCheck(user._id), RETRY_DELAY_MS).unref();
      return;
    }
    // Still failing: ask the user to do the check again (not their fault).
    const note = 'We could not finish the face check because of a server problem. Please do the face check again in Profile > Verification.';
    const done = await User.findOneAndUpdate(
      { _id: user._id, 'faceVerification.status': 'checking' },
      {
        $set: {
          'faceVerification.status': 'failed',
          'faceVerification.note': note,
          'faceVerification.attempts': attempts,
          'faceVerification.checkedAt': now,
          verificationStatus: 'unverified',
          verificationNote: note,
          verified: false,
          verifiedAt: null,
          verifiedBy: '',
          faceSelfie: '',
          faceSideA: '',
          faceSideB: '',
        },
        $push: { verificationHistory: { status: 'unverified', note, by: 'face', at: now } },
      },
      { new: true }
    );
    if (done) await notify(done.email, { type: 'alert', target: 'profile', title: 'Face Check Not Finished', message: note });
    return;
  }

  const final = combine(user.faceVerification.ocrStatus, user.faceVerification.ocrNote, face);
  const updated = await User.findOneAndUpdate(
    { _id: user._id, 'faceVerification.status': 'checking' },
    {
      $set: {
        'faceVerification.status': face.status,
        'faceVerification.note': face.note,
        'faceVerification.distance': face.distance,
        'faceVerification.livenessPassed': Boolean(face.liveness && face.liveness.passed),
        'faceVerification.liveness': face.liveness || null,
        'faceVerification.engine': face.engine,
        'faceVerification.checkedAt': face.checkedAt || now,
        verificationStatus: final.status,
        verificationNote: final.note,
        verified: final.status === 'verified',
        verifiedAt: final.status === 'verified' ? now : null,
        verifiedBy: final.status === 'verified' ? 'ocr+face' : '',
        // Decided: the live photos are not needed any more.
        faceSelfie: '',
        faceSideA: '',
        faceSideB: '',
      },
      $push: { verificationHistory: { status: final.status, note: final.note, by: 'face', at: now } },
    },
    { new: true }
  );
  if (!updated) return; // the user rescanned meanwhile; that check runs next

  const title = { verified: 'Account Verified', rejected: 'Face Check Failed' }[final.status] || 'Verification Update';
  await notify(updated.email, { type: final.status === 'verified' ? 'success' : 'alert', target: 'profile', title, message: final.note });
};

const pump = async () => {
  if (running) return;
  running = true;
  while (queue.length) {
    const id = queue.shift();
    try {
      await runOne(id);
    } catch (error) {
      console.error('Face check job failed:', error.message);
    }
  }
  running = false;
};

// Adds the account to the queue (once) and starts it if idle.
const queueFaceCheck = (userId) => {
  const id = String(userId);
  if (!queue.includes(id)) queue.push(id);
  setImmediate(pump);
};

// After a restart: queue every account still waiting for its face check.
const resumeFaceChecks = async () => {
  try {
    const waiting = await User.find({ 'faceVerification.status': 'checking' }).select('_id');
    waiting.forEach((u) => queueFaceCheck(u._id));
    if (waiting.length) console.log(`Resuming ${waiting.length} face check(s)`);
  } catch (error) {
    console.error('Could not resume face checks:', error.message);
  }
};

module.exports = { queueFaceCheck, resumeFaceChecks, combine };
