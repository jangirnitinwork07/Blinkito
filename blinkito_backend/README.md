# Blinkito Backend (FastAPI + MongoDB Atlas)

Quick-commerce API for the Blinkito Flutter app: catalogue, server-side cart pricing,
orders, Razorpay Test Mode payments, admin panel APIs and live order updates over WebSockets.

## Run it

```bash
cd blinkito_backend
python3 -m venv .venv
source .venv/bin/activate            # Windows: .venv\Scripts\activate
pip install -r requirements.txt
cp .env.example .env                 # then set MONGODB_URI (and DB_NAME=blinkito)
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

- Swagger docs: http://localhost:8000/docs
- On first start the `blinkito` database gets its indexes and is seeded (6 categories, 24 products, admin user).
- Reset the data any time: `python -m app.seed_data --reset` (drops the Blinkito collections and reseeds).
- In Atlas → Network Access, allow your current IP (and the Cloud Run egress, see below).

**Logins (dummy OTP `123456`)**
- Admin: phone `9999999999` (change `ADMIN_PHONES` in `.env`)
- Customer: any valid 10-digit Indian mobile number, e.g. `9876543210`

**Base URL from Flutter**
| Where the app runs | Base URL |
|---|---|
| Flutter Web / iOS Simulator / macOS | `http://localhost:8000` |
| Android Emulator | `http://10.0.2.2:8000` |
| Real phone (same Wi-Fi) | `http://<your-mac-LAN-IP>:8000` |

## Razorpay (Test Mode)
1. Razorpay Dashboard → switch to **Test Mode** → Settings → API Keys → Generate key.
2. Put `RAZORPAY_KEY_ID=rzp_test_...` and `RAZORPAY_SECRET=...` in `.env`, restart.
3. Without keys, `/payment/create-order` returns a simulated order (`simulated: true`) and the app
   completes it with `/payment/simulate`. Set `PAYMENT_SIMULATION_ENABLED=false` in production.

Payment flow: `POST /orders` (payment_method `RAZORPAY`, status *Payment Pending*) →
`POST /payment/create-order` → open Razorpay checkout → `POST /payment/verify`
(HMAC-SHA256 signature check) → order becomes *Order Placed*, stock is reserved, admins are notified.

## Business rules
- Delivery fee ₹25, free when item total ≥ ₹199. Handling charge ₹4.
- Coupon `BLINKITO50`: ₹50 off on item total ≥ ₹149.
- All prices are recalculated on the server; the app never sends prices.
- Stock is reserved when an order is confirmed and returned if it is cancelled.
- Low-stock alert when stock ≤ 10.

## API map
| Area | Endpoints |
|---|---|
| Auth | `POST /auth/login` (send OTP) · `POST /auth/verify-otp` → JWT · `GET/PUT /auth/me` |
| Addresses | `GET/POST /auth/addresses` · `PUT/DELETE /auth/addresses/{id}` · `PATCH /auth/addresses/{id}/default` |
| Catalogue | `GET /categories` · `GET /products?search=&category_id=&sort=` · `GET /products/{id}` · `GET /products/{id}/similar` · `GET /banners` · `GET /coupons` |
| Orders | `POST /orders/quote` · `POST /orders` · `GET /orders/my` · `GET /orders/{id}` · `POST /orders/{id}/cancel` · `POST /orders/{id}/reorder` · `WS /orders/{id}/ws?token=` |
| Payment | `GET /payment/config` · `POST /payment/create-order` · `POST /payment/verify` · `POST /payment/simulate` |
| Admin | `GET /admin/stats` · `GET/POST /admin/products` · `PUT/DELETE /admin/products/{id}` · `PATCH /admin/products/{id}/toggle` · `PATCH /admin/products/{id}/stock` · `GET/POST /admin/categories` · `PUT/DELETE /admin/categories/{id}` · `GET /admin/orders?status=` · `PATCH /admin/orders/{id}/status` · `WS /admin/ws?token=` |

Send `Authorization: Bearer <access_token>` on protected routes. WebSockets take the token as a query parameter.

## Database (MongoDB Atlas)
Uses `motor` (async driver) with pydantic document models in `app/models.py`.

| Collection | Contents |
|---|---|
| `users`, `addresses`, `categories`, `products` | One document per row of the old tables |
| `orders` | Order with its `items` embedded (snapshot of each product at order time) |
| `counters` | Atomic sequences so every `id` stays an integer, exactly like before |

Documents use the integer id as `_id`, so API responses (and the Flutter app) are unchanged.
Stock is reserved and restored with atomic updates. Indexes are created on startup.
`GET /health/db` pings Atlas (useful as a Cloud Run readiness check).

## Deploy to Google Cloud Run
```bash
gcloud run deploy blinkito-api \
  --source . --region asia-south1 --allow-unauthenticated \
  --max-instances 1 --timeout 3600 \
  --set-env-vars DB_NAME=blinkito,DEBUG=false,PAYMENT_SIMULATION_ENABLED=false,SEED_ON_STARTUP=true \
  --set-secrets MONGODB_URI=blinkito-mongodb-uri:latest,JWT_SECRET=blinkito-jwt-secret:latest,RAZORPAY_SECRET=blinkito-razorpay-secret:latest
```
- Store secrets in Secret Manager first (`gcloud secrets create blinkito-mongodb-uri --data-file=-`).
- `--max-instances 1`: the WebSocket hub is in memory, so live updates only reach clients on the same
  instance. To scale out, move `app/realtime.py` to Redis pub/sub or MongoDB change streams.
- `--timeout 3600` keeps WebSockets open up to an hour (the app reconnects after that).
- Atlas Network Access: Cloud Run has no fixed IP by default. Either allow `0.0.0.0/0` (relying on the
  strong DB password) or route egress through a VPC connector + Cloud NAT with a static IP and allow that.
- Point the Flutter app's base URL at the `https://...run.app` URL (WebSockets use `wss://`).

## Demo mode
`AUTO_PROGRESS_ORDERS=true` moves each new order through Packing → Out for Delivery → Delivered
over `AUTO_PROGRESS_SECONDS`, so the tracking screen animates without an admin.
