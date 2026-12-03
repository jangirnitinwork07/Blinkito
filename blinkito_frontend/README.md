# Blinkito Frontend (Flutter)

One codebase for the customer app (Android, iOS, Web) and the admin web panel (`/admin`).

Setup, run commands (mobile, web, admin), payments and release builds are in the
project README one folder up: `../README.md`.

Quick start (backend running on port 8000):

```bash
flutter pub get
flutter run -d chrome --web-port 5000     # customer: http://localhost:5000  ·  admin: /admin
```

## Structure

```
lib/
  main.dart                    MultiProvider + router; syncs user-scoped state on login/logout
  core/
    constants/api_constants.dart   base URL per platform, endpoint paths, app constants
    network/api_client.dart        Dio + JWT header + FastAPI error -> ApiException
    network/socket_service.dart    auto-reconnecting WebSocket (live order updates)
    router/app_router.dart         go_router routes + login/admin guards
    storage/local_storage.dart     token, user, cart, coupon, selected address
    theme/app_theme.dart           light purple theme (AppColors, AppTheme)
    utils/responsive.dart          breakpoints, ResponsiveWrapper, grid columns
    utils/formatters.dart          ₹ formatting, dates, countdown
  data/
    models/                    product, user/address, cart item, bill, order, payment, dashboard
    repositories/              auth, product, order (+payment), admin
  providers/                   auth, product, cart, address, order, admin (ChangeNotifier)
  presentation/
    screens/                   splash, auth, home, category, details, cart, payment, orders, profile, admin/
    widgets/                   product card, cart bar, steppers, address sheet, bill card, admin shell...
  core/payment/                Razorpay gateway (native SDK on mobile, checkout.js on web, simulated fallback)
```

Prices are never computed for checkout on the device: the cart asks the backend
(`POST /orders/quote`) for the bill, so coupon, delivery fee and handling charge always match.
