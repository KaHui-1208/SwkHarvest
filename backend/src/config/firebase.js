const fs = require('fs');
const path = require('path');

// Firebase Admin, used to send phone push notifications (FCM).
//
// Needs a service-account key from the Firebase console, saved as
// backend/firebase-service-account.json (or point FIREBASE_SERVICE_ACCOUNT in
// backend/.env at the file). Without it, push is simply switched off and the
// in-app bell still works.
let messaging;

const getMessaging = () => {
  if (messaging !== undefined) return messaging;
  const keyPath = path.resolve(
    __dirname,
    '../..',
    process.env.FIREBASE_SERVICE_ACCOUNT || 'firebase-service-account.json'
  );
  if (!fs.existsSync(keyPath)) {
    console.log('Push notifications off: no Firebase key at', keyPath);
    messaging = null;
    return messaging;
  }
  try {
    const admin = require('firebase-admin');
    const app = admin.apps.length
      ? admin.app()
      : admin.initializeApp({ credential: admin.credential.cert(JSON.parse(fs.readFileSync(keyPath, 'utf8'))) });
    messaging = admin.messaging(app);
    console.log('Push notifications on (Firebase project:', app.options.credential.projectId || 'ok', ')');
  } catch (error) {
    console.error('Push notifications off: Firebase key could not be loaded -', error.message);
    messaging = null;
  }
  return messaging;
};

module.exports = { getMessaging };
