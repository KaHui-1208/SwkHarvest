require('dotenv').config();

const express = require('express');
const cors = require('cors');

const connectDatabase = require('./config/database');
const testRoutes = require('./routes/testRoutes');

const app = express();

app.use(cors());
app.use(express.json());

connectDatabase();

app.use('/api', testRoutes);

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