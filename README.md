# SwkHarvest

A local produce sourcing platform for **Sarawak** that connects farmers with
sourcing partners (buyers). Final Year Project.

- **Frontend:** Flutter (mobile app)
- **Backend:** Node.js + Express (REST API)
- **Database:** MongoDB Atlas (via Mongoose)
- **Tooling:** GitHub for version control, VS Code as the IDE

---

## User roles

| Role | Description |
| --- | --- |
| **Farmer** | Lists harvest / surplus produce, responds to buyer sourcing requests, manages orders and contracts. |
| **Sourcing Partner (Buyer)** | Browses produce, filters by location / category / tag, posts sourcing requests, completes transactions. |

Each role can register as a **personal** or **business** account and is
identity‑verified (MyKad IC for personal, SSM registration for business).

---

## Planned features

| Feature | Status |
| --- | --- |
| User registration and login | UI built · not connected to backend (simulated) |
| User verification (IC / SSM) | UI built · mock verification only |
| Product (harvest) management | UI built · mock data only |
| Product search | UI built · mock data only |
| Location / category / tag filtering | UI built · mock data only |
| Buyer sourcing requests | UI built · mock data only |
| In‑app messaging | UI built (`chat_screen.dart`) · mock data only |
| Rating and feedback | UI built (`FeedbackDirectoryScreen`) · mock data only |
| Free / low‑cost surplus produce | UI built · mock data only |
| Notifications | UI built (`notification_screen.dart`) · mock data only |
| Transaction completion | UI built · mock data only |

> **Current state:** the Flutter app is a working **UI prototype** driven
> entirely by hard‑coded data inside each screen's `State`. The backend is a
> **skeleton** that connects to MongoDB and exposes a health‑check endpoint.
> The two are not yet integrated beyond a single "Test API Connection" button.

---

## Repository structure

```
swk_harvest/
├── lib/                      Flutter app — UI prototype (mock data)
│   ├── main.dart             App entry, theme, sets home to LoginScreen
│   ├── login_screen.dart     Login form + in-memory demo UserStore
│   ├── registration_screen.dart  3-step register/verify wizard
│   ├── farmer_screen.dart    Farmer dashboard (listings, requests, orders, feedback)
│   ├── buyer_screen.dart     Buyer dashboard (browse, requests, orders, PDF export)
│   ├── marketplace.dart      Standalone marketplace screen (not currently linked)
│   ├── chat_screen.dart      In-app messaging UI
│   ├── notification_screen.dart  Notifications list UI
│   └── services/
│       └── api_service.dart  Original static helper for GET /api/test
│
├── frontend/                 Clean, backend-connected Dart code (new feature work)
│   ├── config/api_config.dart    Base URL, timeout, endpoint paths
│   ├── models/api_exception.dart Error type thrown by API calls
│   ├── services/api_service.dart Entry point for backend calls (GET/POST helpers)
│   └── README.md
│
├── backend/                  Node.js + Express API
│   ├── src/
│   │   ├── server.js         Express app, CORS, JSON, mounts routes under /api
│   │   ├── config/database.js  mongoose.connect(MONGODB_URI)
│   │   └── routes/testRoutes.js  GET /api/test
│   ├── .env                  PORT + MONGODB_URI  (contains live credentials — do not commit)
│   └── package.json
│
├── android/ ios/ web/ linux/ macos/ windows/   Flutter platform projects
├── test/widget_test.dart     Default Flutter counter test (not yet updated for this app)
├── pubspec.yaml              Flutter dependencies
├── package.json              Stray CommonJS file at repo root — unused by Flutter
└── instruction.txt           Project brief / task notes
```

---

## Flutter frontend (`lib/`)

- **Entry:** `main.dart` → `SwkHarvestApp` → `MaterialApp` (Material 3, emerald
  `#059669` / teal `#0D9488` colour scheme, Inter font via `google_fonts`) →
  `home: LoginScreen()`.
- **Navigation:** imperative `Navigator.push` / `pushReplacement` with
  `MaterialPageRoute`. No named routes, no router package.
- **State:** local `setState` only. No Provider / Riverpod / Bloc. Every screen
  holds its own hard‑coded `List<Map<String, dynamic>>` sample data.

### Screens

| Screen | File | Notes |
| --- | --- | --- |
| Login | `login_screen.dart` | Form + `UserStore` (4 hard‑coded demo users). Login is a 1.2s `Future.delayed` simulation — no real auth. Currently always routes to `FarmerScreen`. Has a **Test API Connection** button that calls `GET /api/test`. |
| Registration | `registration_screen.dart` | 3 steps: details → IC/SSM verification (mocked) → password. Nothing is persisted. |
| Farmer dashboard | `farmer_screen.dart` | Bottom nav: Crops / Orders / Messages. Sub‑tabs: My Harvest Listings, Browse Crops, Sourcing Requests. Contracts & orders, buyer demands. Receives `accountType`, `userName`, `userEmail`, `userLoc`, `verificationCode`. |
| Buyer dashboard | `buyer_screen.dart` | Bottom nav: Market / Orders / Messages. Sub‑tabs: Browse Crops, Sourcing Requests. Exports order documents to PDF (`pdf` + `printing`). **Not reachable from login** (import commented out). |
| Marketplace | `marketplace.dart` | Full browse/search UI. **Not imported anywhere** — currently orphaned. |
| Chat | `chat_screen.dart` | Conversation UI with mock messages. Opened from farmer/buyer screens. |
| Notifications | `notification_screen.dart` | Stateless list of mock notifications. |
| Feedback directory | defined in both `farmer_screen.dart` and `buyer_screen.dart` | Rating & review browser. Class is **duplicated** across the two files. |

### Dependencies (`pubspec.yaml`)

`google_fonts`, `lucide_icons`, `pdf`, `printing`, `http`, `cupertino_icons`;
`flutter_lints` for analysis.

---

## Backend (`backend/`)

Express 5 + Mongoose 9. Entry point `src/server.js`:

1. Loads `.env` with `dotenv`.
2. Enables `cors()` (open to all origins) and `express.json()`.
3. Calls `connectDatabase()` — `mongoose.connect(process.env.MONGODB_URI)`;
   on failure it logs and `process.exit(1)`.
4. Mounts `testRoutes` under `/api`.
5. Listens on `0.0.0.0:${PORT || 5000}` (bound to all interfaces for phone testing).

### API endpoints

| Method | Path | Response |
| --- | --- | --- |
| `GET` | `/` | `{ "success": true, "message": "SwkHarvest API is running" }` |
| `GET` | `/api/test` | `{ "success": true, "message": "SwkHarvest API connection successful" }` |

### Database

- Connection only. **No Mongoose schemas or models exist yet**, and no route
  reads from or writes to the database.
- Connection string lives in `backend/.env` as `MONGODB_URI` (MongoDB Atlas SRV
  URI pointing at the `swk_harvest` database).

### Scripts

```bash
npm start     # node src/server.js
npm run dev   # nodemon src/server.js  (auto-reload)
```

---

## How the pieces communicate

### Flutter ↔ Backend

- All HTTP goes through the `http` package in `api_service.dart`
  (`lib/services/` original, `frontend/services/` clean rewrite).
- Base URL is hard‑coded: `http://localhost:5000/api` for web/desktop,
  `http://10.0.2.2:5000/api` for the Android emulator.
- **Only one call is wired up today:** the Test API Connection button →
  `GET /api/test`. Every other screen uses local mock data.

### Backend ↔ MongoDB

- A single Mongoose connection is opened at server startup from `MONGODB_URI`.
- Nothing queries or mutates the database yet — there are no models or
  persistence-backed endpoints.

---

## Getting started

### Prerequisites

- Flutter SDK (Dart `^3.11.5`)
- Node.js 18+ and npm
- A MongoDB Atlas connection string

### 1. Run the backend

```bash
cd backend
npm install
# create .env with:
#   PORT=5000
#   MONGODB_URI=<your MongoDB Atlas connection string>
npm run dev
```

Check it: open <http://localhost:5000/api/test>.

### 2. Run the Flutter app

```bash
flutter pub get
flutter run          # pick a device; use Chrome for the localhost backend
```

If running on the Android emulator, set the API base URL to
`http://10.0.2.2:5000/api` (see `frontend/config/api_config.dart`).

---

## Known gaps / next steps

- **Authentication** — replace the simulated login and in‑memory `UserStore`
  with real register/login endpoints (hashing, tokens) and wire the
  registration wizard to the backend.
- **Data models** — add Mongoose schemas (User, Product/Harvest, SourcingRequest,
  Order, Message, Rating, Notification) and CRUD routes.
- **Screen integration** — swap each screen's hard‑coded lists for API calls via
  `frontend/services/api_service.dart`; introduce a state‑management solution.
- **Routing** — connect `BuyerScreen` to login (route by role) and either link
  or remove the orphaned `marketplace.dart`.
- **De‑duplication** — extract the duplicated `FeedbackDirectoryScreen` into a
  shared file; consider splitting the 5k‑line `farmer_screen.dart` /
  `buyer_screen.dart`.
- **Repo hygiene** — track `backend/` in git, add `backend/.gitignore`
  (`node_modules/`, `.env`), remove the stray root `package.json`, and update
  `test/widget_test.dart` (the default counter test does not match this app).
- **Analyzer** — 86 info‑level lints (deprecated `withOpacity`, `avoid_print`,
  `use_build_context_synchronously`); no errors.

---

## Security note

`backend/.env` currently contains a **live MongoDB Atlas username and password**.
Do not commit this file. Rotate the credentials if they have already been pushed,
and add `backend/.gitignore` with `.env` and `node_modules/`.
