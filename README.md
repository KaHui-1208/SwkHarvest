# SwkHarvest

SwkHarvest is a local produce marketplace for **Sarawak, Malaysia**. Growers,
small businesses and households list their harvest, post sourcing requests,
agree deals in chat and complete orders. Online payments are held in escrow
until the buyer confirms receipt.

It is a Final Year Project. The app is a Flutter client backed by a Node.js /
Express REST API and MongoDB Atlas.

---

## Contents

1. [One account, every feature](#one-account-every-feature)
2. [Features](#features)
3. [Technology stack and tooling](#technology-stack-and-tooling)
4. [Architecture](#architecture)
5. [Repository structure](#repository-structure)
6. [Backend](#backend)
7. [Database](#database)
8. [Security](#security)
9. [Getting started](#getting-started)
10. [Testing](#testing)

---

## One account, every feature

SwkHarvest has **no separate "farmer" and "sourcing partner" roles**. Every
registered user has the same features: the same person can sell produce,
buy from others, post sourcing requests and answer other people's requests.
Whether someone is the *seller* or the *buyer* is decided by each order, not
by the account.

| Account type | Identity verification | Purpose |
| --- | --- | --- |
| **Personal** | MyKad (IC), read by camera / OCR | Individuals and smallholders |
| **Business** | SSM registration certificate | Companies, shops, restaurants, distributors |

The account type only controls **how the user is verified**. Verification is
needed to post listings or requests and to make deals. Browsing does not need
it.

Two further access levels exist:

- **Guest** (not logged in): can browse up to 5 crops in the marketplace.
  Buying, chatting, posting and every other feature ask the user to log in or
  register first.
- **Admin**: an ordinary account with the `isAdmin` flag. It also reviews
  identity verifications and answers *Help & Support* chats.

---

## Features

### Marketplace
- **Browse Crops** (the main tab). Search and filter by Sarawak division,
  category and tag.
- **My Listings**: create, edit and delete listings with photos, stock,
  tags, self-pickup or delivery, and a pickup point on the map.
- Listing types: **standard**, **discount** (time-limited, shows the
  original price), **free** and **donation** (for surplus produce).
- **Sourcing Requests**: post what you need (quantity, maximum price, time
  limit, emergency flag) or answer other users' requests.
- **Grower Metrics**: your live active-order count and your earnings from
  completed sales.

### Deals and orders
- **Marketplace checkout**: buy directly from a listing, with delivery
  quotes based on road distance (OSRM) and vehicle size.
- **Chat deal proposals**: item, quantity, price, delivery or collection,
  and date.
- **Automatic chat checkout**: once the buyer accepts, the app sends a
  checkout card. The buyer chooses online payment or cash on delivery /
  pickup and gives the delivery address (typed, from the address book, or
  pinned on a map). The order cannot start until this is done.
- **Order tracking**: status steps with photo proof, a full contract view
  (source, agreed price, date, payment) and a History page.
- **Ratings and reviews**: buyers and sellers review each other after every
  completed order.

### Payments
- **Stripe Checkout** for card and FPX payments.
- The **escrow record** keeps the seller's share *held* until the buyer
  confirms delivery or pickup, then marks it *released*. A small platform
  fee applies to online payments.
- **Cash** orders finish with both sides confirming that the cash was paid
  and collected.
- **Earnings** summary and **PDF invoices**.

### Communication
- **In-app chat** with text, location sharing, deal and checkout cards.
- **In-app and push notifications** (Firebase Cloud Messaging).
- **Help & Support** in Profile: FAQ plus an in-app chat with the support
  team (admin).

### Accounts and trust
- Register and log in with email or a Malaysian phone number. Sessions last
  30 days and can optionally stay logged in.
- **MyKad OCR** (Tesseract) and **SSM certificate checks**, with duplicate
  detection by keyed hash and manual review by an admin.
- Password reset by email or by SMS (Firebase phone authentication).
- Profile photo, saved delivery addresses and a public seller profile with
  ratings.

### Experience
- **English / 中文** switchable at any time.
- **Responsive, balanced card grids**: 1 column on phones, 2–3 on tablets
  and wide screens.
- Back-to-top buttons, verified-seller badges and a copyright footer on
  every page.

---

## Technology stack and tooling

| Layer | Technology |
| --- | --- |
| **Mobile / web client** | Flutter 3.41 (Dart ^3.11.5), Material 3, Inter font |
| **Client packages** | `http`, `flutter_secure_storage`, `firebase_core`, `firebase_auth`, `firebase_messaging`, `flutter_map` + `latlong2` (OpenStreetMap), `geolocator`, `image_picker`, `url_launcher`, `pdf`, `printing`, `google_fonts`, `lucide_icons` |
| **Backend** | Node.js (v18+; developed on v24), Express 5 |
| **Backend packages** | `mongoose` 9, `jsonwebtoken`, `bcryptjs`, `stripe`, `firebase-admin`, `tesseract.js`, `sharp`, `nodemailer`, `cors`, `dotenv` |
| **Database** | MongoDB Atlas, accessed through Mongoose |
| **Payments** | Stripe Checkout and webhooks (test mode during development) |
| **Push and SMS** | Firebase Cloud Messaging, Firebase Authentication (phone) |
| **Maps and routing** | OpenStreetMap tiles, OSRM road routing |
| **Version control** | Git, GitHub (with GitHub Desktop) |
| **IDE** | Visual Studio Code with the Flutter / Dart extensions |
| **Quality** | `flutter_lints`, `flutter analyze`, `flutter test`, Node's built-in test runner (`node --test`) |
| **Development** | `nodemon` (auto-reload), `run_tablet.ps1` (runs the app on an Android device using the PC's Wi-Fi IP), Stripe CLI (local webhooks) |

---

## Architecture

```
 ┌──────────────────────┐      HTTPS / JSON       ┌─────────────────────────┐
 │   Flutter app        │  ───────────────────▶   │  Express REST API       │
 │   (Android / web)    │  Bearer JWT on every    │  /api/*                 │
 │                      │  request                │  requireAuth middleware │
 └─────────┬────────────┘                         └──────┬───────┬──────────┘
           │ push / SMS                                  │       │
           ▼                                             ▼       ▼
 ┌──────────────────────┐                  ┌──────────────┐  ┌──────────────┐
 │ Firebase (FCM, Auth) │ ◀── Admin SDK ── │ MongoDB Atlas│  │ Stripe       │
 └──────────────────────┘                  │ (Mongoose)   │  │ Checkout +   │
                                           └──────────────┘  │ webhooks     │
                                                             └──────────────┘
```

- **State management**: each screen keeps its own state with `setState`.
  Language changes redraw every open screen.
- **Navigation**: imperative `Navigator` routes. The main dashboard
  (`farmer_screen.dart`) has four bottom tabs: **Marketplace**, **Orders**,
  **Messages** and **Profile**.
- **Session**: a JWT is kept in secure storage. An expired or revoked token
  sends the user back to the login screen.
- **Images** (listing photos, proofs, documents) are stored in MongoDB as
  downsized `data:` URLs.

---

## Repository structure

```
swk_harvest/
├── lib/                          Flutter application
│   ├── main.dart                 App entry, theme, global copyright footer
│   ├── login_screen.dart         Startup, login, guest entry
│   ├── registration_screen.dart  Registration and identity verification
│   ├── forgot_password_screen.dart
│   ├── verification_screen.dart  Resubmit or review verification status
│   ├── farmer_screen.dart        Main dashboard: Marketplace, Orders, Messages, Profile
│   ├── chat_screen.dart          Conversations and message thread
│   ├── deal_proposal.dart        Deal proposal and checkout cards
│   ├── feedback_directory_screen.dart  Ratings and reviews
│   ├── user_profile_screen.dart  Public user profile
│   ├── address_book_screen.dart  Saved delivery addresses
│   ├── location_picker_screen.dart  Map pin picker (OpenStreetMap)
│   ├── notification_screen.dart
│   ├── admin_review_screen.dart  Admin verification review
│   ├── sarawak_divisions.dart    Division list and coordinates
│   ├── l10n/                     English / Chinese translations
│   ├── services/                 api_service, push_service, session
│   └── widgets/                  center_notice, responsive_grid
│
├── backend/                      Node.js REST API
│   ├── src/
│   │   ├── server.js             App setup and route mounting
│   │   ├── config/               database, firebase, stripe
│   │   ├── middleware/           requireAuth (JWT, guest and public routes)
│   │   ├── models/               Mongoose schemas
│   │   ├── routes/               REST endpoints
│   │   └── utils/                OCR, MyKad / SSM checks, delivery fares,
│   │                             notifications, push, mail, hashing
│   ├── scripts/                  make-admin.js, migrate-verification.js
│   ├── test/                     verification.test.js
│   └── eng.traineddata           Tesseract English model (OCR)
│
├── test/                         Flutter tests
├── android/ ios/ web/ windows/ macos/ linux/   Flutter platform projects
├── run_tablet.ps1                Run the app on a device against this PC's backend
└── pubspec.yaml
```

---

## Backend

Entry point: `backend/src/server.js`. Every route under `/api` except
`/api/test`, `/api/auth/*`, the Stripe webhook and the payment return page
needs a valid JWT (`Authorization: Bearer <token>`). The middleware takes the
user's email from the token, so a client can't act as another user.
`GET /api/listings` is also open to guests, with seller contact details and
the exact pickup location removed.

### API reference

| Area | Endpoints |
| --- | --- |
| **Health** | `GET /api/test` |
| **Auth** `/api/auth` | `POST /register`, `POST /login`, `GET /me`, `POST /forgot-password`, `POST /reset-password`, `POST /phone-reset/check`, `POST /phone-reset`, `POST /check-id`, `POST /scan-ic`, `POST /verify-ssm` |
| **Users** `/api/users` | `GET /me`, `PUT /me`, `PUT /me/verification`, `PUT /addresses`, `PUT /photo`, `GET /profile`, `GET /reviews`, `GET /support`, `POST /push-token`, `DELETE /push-token` |
| **Listings** `/api/listings` | `GET /` (guest access), `GET /mine`, `POST /`, `PUT /:id`, `DELETE /:id` |
| **Requests** `/api/requests` | `GET /`, `POST /`, `PUT /:id`, `DELETE /:id` |
| **Chats** `/api/chats` | `GET /`, `POST /start`, `GET /:id/messages`, `POST /:id/messages`, `POST /:id/messages/:messageId/respond` (accept / decline a deal), `POST /:id/messages/:messageId/checkout` (buyer's payment and address) |
| **Orders** `/api/orders` | `GET /`, `POST /`, `GET /delivery-options`, `POST /delivery-quote`, `PATCH /:id/status`, `POST /:id/review` |
| **Payments** `/api/payments` | `POST /checkout-session`, `POST /verify`, `GET /return`, `POST /webhook` (Stripe, raw body) |
| **Notifications** `/api/notifications` | `GET /`, `PATCH /:id/read`, `PATCH /read-all` |
| **Admin** `/api/admin` | `GET /verifications`, `GET /verifications/:id`, `POST /verifications/:id/approve`, `POST /verifications/:id/reject` |

Responses use the shape `{ "success": true|false, "message": "...", ...data }`.

### Environment variables (`backend/.env`)

| Variable | Required | Purpose |
| --- | --- | --- |
| `PORT` | No (5000) | HTTP port |
| `MONGODB_URI` | **Yes** | MongoDB Atlas connection string |
| `JWT_SECRET` | **Yes** | Signs login tokens. Changing it logs everyone out. |
| `ID_HASH_SECRET` | **Yes** | Keyed hash for IC / SSM numbers. Must never change once accounts exist. |
| `STRIPE_SECRET_KEY` | For payments | Stripe secret key (`sk_test_…` during development) |
| `STRIPE_WEBHOOK_SECRET` | For webhooks | Stripe signing secret (`whsec_…`) |
| `PUBLIC_BACKEND_URL` | When hosted | Public base URL used for the Stripe return pages |
| `FIREBASE_SERVICE_ACCOUNT` | For push / SMS | Path to the Firebase service-account JSON (defaults to `backend/firebase-service-account.json`) |
| `OSRM_URL` | No | Custom road-routing server (defaults to the public OSRM demo server) |
| `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASS`, `MAIL_FROM` | For email | Password-reset emails |

The API still starts without Stripe, Firebase or SMTP. Those features are
switched off and their endpoints explain what is missing.

### Scripts

```bash
npm run dev                                   # development server with auto-reload
npm start                                     # production start
npm test                                      # verification unit tests
node scripts/make-admin.js <email> [--remove] # grant or remove admin rights
```

---

## Database

MongoDB Atlas (`swk_harvest` database), using Mongoose schemas in
`backend/src/models/`:

| Collection | Holds |
| --- | --- |
| **users** | Profile, account type (personal / business), verification status and hashed ID, bcrypt password hash, saved addresses, push tokens, rating, admin flag |
| **listings** | Produce listings: type (standard / discount / free / donation), price, stock, category, tags, photo, location, pickup / delivery options, time limit |
| **requests** | Sourcing requests: quantity, maximum price, location, time limit, emergency flag, photo |
| **conversations** | Chat participants, last message preview, unread state |
| **messages** | Chat messages: `text`, `location`, `deal` (proposal and response) and `checkout` (payment method, delivery address and status) |
| **orders** | Marketplace and chat-deal orders: items, price, delivery or collection, status history with photo proof, payment (online / cash, Stripe references), checkout status, escrow record, two-way reviews |
| **notifications** | In-app notifications with a deep-link target |

Identity numbers are stored only as keyed HMAC hashes (`ID_HASH_SECRET`), so
they can be checked for duplicates without being kept in readable form.

---

## Security

- **Passwords**:
  - New passwords must be 8–72 characters with an uppercase letter, a
    lowercase letter, a number and a symbol, and no spaces.
  - Common passwords and passwords containing the user's name, email name
    or phone number are rejected.
  - The app shows a live strength meter. The same rules are checked again
    on the server.
  - Passwords are hashed with bcrypt and never returned by the API.
- **Sessions**: signed JWTs that last 30 days. A password reset ends the
  user's existing sessions.
- **Access control**:
  - Every write is checked against the user in the token.
  - Only verified users can post or make deals.
  - Admin routes need `isAdmin`.
- **Identity data**: IC / SSM numbers are stored as keyed hashes, and
  documents are checked before they are accepted.
- **Payments**: Stripe webhooks are verified against the raw request body.
  The app never sees or stores card details.
- **Secrets**: `backend/.env` and the Firebase service-account key are
  listed in `.gitignore`. Never commit them. Rotate any credential that
  has been exposed.

---

## Getting started

### Prerequisites
- Flutter SDK 3.41+ (Dart ^3.11.5) and an Android device, emulator or Chrome
- Node.js 18+ and npm
- A MongoDB Atlas cluster
- Optional: a Stripe account (test mode), a Firebase project and SMTP
  credentials

### 1. Backend

```bash
cd backend
npm install
# Create backend/.env (see "Environment variables" above). At minimum:
#   MONGODB_URI=...
#   JWT_SECRET=...
#   ID_HASH_SECRET=...
npm run dev
```

Check it: <http://localhost:5000/api/test>.

To review verifications, make an account an admin:
`node scripts/make-admin.js you@example.com`.

### 2. Flutter app

```bash
flutter pub get
flutter run -d chrome                                            # web, uses http://localhost:5000/api
flutter run --dart-define=API_BASE_URL=http://<PC-IP>:5000/api   # phone or tablet on the same Wi-Fi
```

On Windows, `.\run_tablet.ps1` finds the PC's Wi-Fi IP and sets
`API_BASE_URL` automatically.

### 3. Stripe webhooks (local)

```bash
stripe listen --forward-to localhost:5000/api/payments/webhook
```

Use Stripe's test cards (for example `4242 4242 4242 4242`) while in test
mode.

---

## Testing

```bash
flutter analyze                     # static analysis (no errors or warnings)
flutter test test/l10n_test.dart test/password_policy_test.dart   # translations, password rules
cd backend && npm test              # MyKad / SSM verification, password rules
```

---

© 2026 SwkHarvest. Final Year Project. All rights reserved.
