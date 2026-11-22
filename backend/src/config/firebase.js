const fs = require('fs');
const path = require('path');

// Firebase Admin, used for phone push notifications (FCM) and to check the
// phone-number sign-in used by "forgot password" (Firebase Auth).
//
// Needs a service-account key from the Firebase console, saved as
// backend/firebase-service-account.json (or point FIREBASE_SERVICE_ACCOUNT in
// backend/.env at the file). Without it, push and SMS password reset are off.
let adminApp;

const getAdminApp = () => {
  if (adminApp !== undefined) return adminApp;
  const keyPath = path.resolve(
    __dirname,
    '../..',
    process.env.FIREBASE_SERVICE_ACCOUNT || 'firebase-service-account.json'
  );
  if (!fs.existsSync(keyPath)) {
    console.log('Firebase off (push + SMS reset): no key at', keyPath);
    adminApp = null;
    return adminApp;
  }
  try {
    const admin = require('firebase-admin');
    adminApp = admin.apps.length
      ? admin.app()
      : admin.initializeApp({ credential: admin.credential.cert(JSON.parse(fs.readFileSync(keyPath, 'utf8'))) });
    console.log('Firebase on (project:', adminApp.options.credential.projectId || 'ok', ')');
  } catch (error) {
    console.error('Firebase off: key could not be loaded -', error.message);
    adminApp = null;
  }
  return adminApp;
};

const getMessaging = () => {
  const app = getAdminApp();
  return app ? require('firebase-admin').messaging(app) : null;
};

const getAuth = () => {
  const app = getAdminApp();
  return app ? require('firebase-admin').auth(app) : null;
};

module.exports = { getAdminApp, getMessaging, getAuth };
