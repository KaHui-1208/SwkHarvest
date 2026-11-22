const nodemailer = require('nodemailer');

// Sends emails (password reset codes). Set these in backend/.env:
//   SMTP_HOST=smtp.gmail.com  SMTP_PORT=465
//   SMTP_USER=you@gmail.com   SMTP_PASS=<16-letter Gmail app password>
//   MAIL_FROM="SwkHarvest <you@gmail.com>"   (optional)
// Without them the email is printed in the backend console instead, so the
// reset flow can still be tested.
let transporter;

const getTransporter = () => {
  if (transporter !== undefined) return transporter;
  const { SMTP_HOST, SMTP_PORT, SMTP_USER, SMTP_PASS } = process.env;
  if (!SMTP_HOST || !SMTP_USER || !SMTP_PASS) {
    transporter = null;
    return transporter;
  }
  const port = Number(SMTP_PORT) || 465;
  transporter = nodemailer.createTransport({
    host: SMTP_HOST,
    port,
    secure: port === 465,
    auth: { user: SMTP_USER, pass: SMTP_PASS },
  });
  return transporter;
};

// Returns true when the email was handed to the mail server.
const sendMail = async ({ to, subject, text, html }) => {
  const t = getTransporter();
  if (!t) {
    console.log(`\n[EMAIL NOT SENT - no SMTP settings in backend/.env]\nTo: ${to}\nSubject: ${subject}\n${text}\n`);
    return false;
  }
  await t.sendMail({ from: process.env.MAIL_FROM || process.env.SMTP_USER, to, subject, text, html });
  return true;
};

module.exports = { sendMail };
