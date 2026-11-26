require('dotenv').config();

const express = require('express');
const cors = require('cors');

const connectDatabase = require('./config/database');
const testRoutes = require('./routes/testRoutes');
const authRoutes = require('./routes/authRoutes');
const listingRoutes = require('./routes/listingRoutes');
const chatRoutes = require('./routes/chatRoutes');
const userRoutes = require('./routes/userRoutes');
const requestRoutes = require('./routes/requestRoutes');
const orderRoutes = require('./routes/orderRoutes');
const paymentRoutes = require('./routes/paymentRoutes');
const notificationRoutes = require('./routes/notificationRoutes');
const requireAuth = require('./middleware/requireAuth');
const adminRoutes = require('./routes/adminRoutes');
const { requireAdmin } = require('./utils/verification');

const app = express();

app.use(cors());

// Stripe webhook: PUBLIC (Stripe has no login token; every event is checked
// with STRIPE_WEBHOOK_SECRET instead). Registered here, once, before
// express.json() and before the logged-in /api/payments routes:
//   - express.raw keeps the exact bytes Stripe signed, which the signature
//     check needs (express.json would parse and change them);
//   - being first, requireAuth on /api/payments never sees this path.
// Anything other than POST gets a clear 405 instead of a login error.
app
  .route('/api/payments/webhook')
  .post(express.raw({ type: 'application/json' }), paymentRoutes.webhookHandler)
  .all((req, res) =>
    res
      .status(405)
      .set('Allow', 'POST')
      .json({ success: false, message: 'Stripe webhook endpoint: only POST requests from Stripe are accepted' })
  );

// Larger limit so base64 identity-card images (+ the 3 live face check
// photos) fit in the JSON body
app.use(express.json({ limit: '15mb' }));

app.use('/api', testRoutes);
app.use('/api/auth', authRoutes);
// Everything below needs a login token (see middleware/requireAuth.js).
app.use('/api/listings', requireAuth, listingRoutes);
app.use('/api/chats', requireAuth, chatRoutes);
app.use('/api/users', requireAuth, userRoutes);
app.use('/api/requests', requireAuth, requestRoutes);
app.use('/api/orders', requireAuth, orderRoutes);
app.use('/api/payments', requireAuth, paymentRoutes);
app.use('/api/notifications', requireAuth, notificationRoutes);
app.use('/api/admin', requireAuth, requireAdmin, adminRoutes);

app.get('/', (req, res) => {
  res.json({
    success: true,
    message: 'SwkHarvest API is running'
  });
});

// Started with `node src/server.js` / `npm start`: connect and listen.
// Loaded by a test (require('../src/server')): only the app is exported, so
// tests run without a database or an open port.
if (require.main === module) {
  if (!process.env.JWT_SECRET) {
    console.error('JWT_SECRET is missing in backend/.env - logins will fail.');
  }
  if (!process.env.STRIPE_WEBHOOK_SECRET) {
    console.error('STRIPE_WEBHOOK_SECRET is missing - the Stripe webhook will answer 503.');
  }

  // Then pick up face checks that were still running when the server stopped.
  connectDatabase().then(() => require('./utils/faceJobs').resumeFaceChecks());

  const PORT = process.env.PORT || 5000;

  app.listen(PORT, '0.0.0.0', () => {
    console.log(`SwkHarvest API running on port ${PORT}`);
  }); //easy for phone testing
}

module.exports = app;
