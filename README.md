# Blinkito · Groceries in minutes

A Blinkit-style quick-commerce app: **Flutter** customer app (Android, iOS, Web) with a built-in
**Admin Panel**, backed by **FastAPI** with **Razorpay** (test mode) payments and live order updates.

```
Blinkito/
├── blinkito_backend/    FastAPI + SQLAlchemy (async) + JWT + Razorpay + WebSockets
└── blinkito_frontend/   Flutter (Provider + go_router), customer app + /admin panel
```

---

## 1. Prerequisites

| Tool | Version |
|---|---|
| Python | 3.10+ |
| Flutter | 3.27+ (tested with 3.44) |
| Android Studio / Xcode | for emulators & simulators |
| Chrome | for Flutter Web and the admin panel |

---

## 2. Backend (FastAPI)

```bash
cd blinkito_backend
python3 -m venv .venv
source .venv/bin/activate                 # Windows: .venv\Scripts\activate
pip install -r requirements.txt
cp .env.example .env                      # then set JWT_SECRET (and Razorpay keys, optional)
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

- API docs: http://localhost:8000/docs
- First start creates `blinkito.db` with 6 categories, 24 products and the admin user.
- Reset demo data: `python -m app.seed_data --reset`
- Demo mode: `AUTO_PROGRESS_ORDERS=true` in `.env` moves orders through
  Packing → Out for Delivery → Delivered automatically.

---

## 3. Frontend (Flutter)

```bash
cd blinkito_frontend
flutter pub get
flutter analyze          # optional: `dart fix --apply` auto-fixes const-style lints
```

### Run the customer app

| Target | Command | Backend URL used |
|---|---|---|
| Web (Chrome) | `flutter run -d chrome --web-port 5000` | `http://localhost:8000` |
| Android emulator | `flutter run -d emulator-5554` | `http://10.0.2.2:8000` |
| iOS simulator | `flutter run -d "iPhone 16"` | `http://localhost:8000` |
| Real phone (same Wi-Fi) | `flutter run --dart-define=API_BASE_URL=http://<your-mac-ip>:8000` | your Mac's LAN IP |

Find your Mac's IP with `ipconfig getifaddr en0`. List devices with `flutter devices`.

### Open the Admin Panel

Run the web app and go to **http://localhost:5000/admin** (or tap *Admin Panel* in Profile when
logged in as an admin). It also works on tablets/phones, but is optimised for desktop browsers.

### Demo logins (dummy OTP `123456`)

| Role | Phone |
|---|---|
| Admin | `9999999999` (change `ADMIN_PHONES` in backend `.env`) |
| Customer | any valid 10-digit Indian mobile number, e.g. `9876543210` |

---

## 4. Payments (Razorpay test mode)

**Without keys** (default): choosing *Pay Online* opens a simulated Razorpay dialog
(**Pay now** / **Fail**), so the full flow works out of the box.

**With real test keys:**
1. Razorpay Dashboard → switch to **Test Mode** → *Account & Settings → API Keys* → Generate.
2. In `blinkito_backend/.env` set `RAZORPAY_KEY_ID=rzp_test_...` and `RAZORPAY_SECRET=...`, restart.
3. Pay with Razorpay's test methods, e.g. UPI ID `success@razorpay`, or a test card from
   https://razorpay.com/docs/payments/payments/test-card-details/

| Platform | Checkout used |
|---|---|
| Android / iOS | `razorpay_flutter` native sheet |
| Web | Razorpay Checkout JS (loaded in `web/index.html`) |
| macOS / Windows desktop | simulated dialog |

Flow: `POST /orders` (Payment Pending) → `POST /payment/create-order` → Razorpay checkout →
`POST /payment/verify` (HMAC signature check) → order confirmed, stock reserved, admin notified live.

Before going live set `PAYMENT_SIMULATION_ENABLED=false` and `DEBUG=false` (hides the dev OTP).

---

## 5. Release builds

```bash
# Android APK / App Bundle
flutter build apk --release --dart-define=API_BASE_URL=https://api.yourdomain.com
flutter build appbundle --release --dart-define=API_BASE_URL=https://api.yourdomain.com

# iOS (then archive in Xcode)
flutter build ipa --dart-define=API_BASE_URL=https://api.yourdomain.com

# Web (customer site + /admin) -> build/web, deploy to any static host
flutter build web --release --dart-define=API_BASE_URL=https://api.yourdomain.com
```

For the web build, configure the host to serve `index.html` for unknown paths (SPA fallback),
otherwise refreshing `/admin` returns 404. Use `https`/`wss` for the API in production and set
`CORS_ORIGINS` in the backend `.env` to your web domain.

Backend in production: PostgreSQL (`pip install asyncpg`, set `DATABASE_URL`), a strong
`JWT_SECRET`, and run with `uvicorn app.main:app --host 0.0.0.0 --port 8000 --workers 1`
(the live-order socket hub is in-memory, so use one worker or move it to Redis pub/sub).

---

## 6. Feature map

**Customer:** animated splash · home with sticky location header, live search, banner carousel,
category grid, ADD → `[- 1 +]` steppers, floating View Cart bar · category browser · product
details with similar products · cart with coupon `BLINKITO50`, free-delivery progress, bill summary
and change-address sheet · Razorpay / COD payment · order success + 10-minute countdown + live
status steps · My Orders with one-tap Reorder · profile & saved addresses.

**Admin (`/admin`):** dashboard (revenue, orders, active products, low-stock alerts, status
breakdown, recent orders) · products CRUD with live preview, stock quick-edit and availability
toggle · categories CRUD · real-time orders with status dropdown, filters, search and new-order
toasts.

---

## 7. Troubleshooting

| Problem | Fix |
|---|---|
| "Cannot reach the server" | Backend running? Use `--host 0.0.0.0`. Android emulator must use `10.0.2.2`. |
| Android: HTTP blocked | `android:usesCleartextTraffic="true"` is set in `AndroidManifest.xml` (dev only). |
| Real phone can't connect | Same Wi-Fi, pass `--dart-define=API_BASE_URL=http://<mac-ip>:8000`, allow port 8000 in the macOS firewall. |
| Some product images missing | A seed image URL may be down. Edit the product in the admin panel and paste a new image URL. |
| Admin page shows "customer account" | Log out and log in with an admin phone from `ADMIN_PHONES`. |
| Live badge says "Updating" | WebSocket reconnecting. Check the backend is up. Tracking falls back to polling every 20 s. |
