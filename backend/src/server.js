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

if (!process.env.JWT_SECRET) {
  console.error('JWT_SECRET is missing in backend/.env - logins will fail.');
}

const app = express();

app.use(cors());
// Stripe webhooks are verified against the exact raw body, so this route must
// be registered before express.json() parses (and changes) the body.
app.post('/api/payments/webhook', express.raw({ type: 'application/json' }), paymentRoutes.webhookHandler);
// Larger limit so base64 identity-card images fit in the JSON body
app.use(express.json({ limit: '10mb' }));

connectDatabase();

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

const PORT = process.env.PORT || 5000;

app.listen(PORT, '0.0.0.0', () => {
  console.log(`SwkHarvest API running on port ${PORT}`);
}); //easy for phone testing