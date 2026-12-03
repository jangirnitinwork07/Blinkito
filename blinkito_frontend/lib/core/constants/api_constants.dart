
/// Backend URLs.
///
/// Override at build/run time:
///   flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8000
class ApiConstants {
  ApiConstants._();

  static const _override = String.fromEnvironment('API_BASE_URL');


   /// Production Cloud Run API URL (Default for Web, Android & iOS)
  static const String _liveBaseUrl =
      'https://blinkito-api-281116502985.asia-south1.run.app';

  static String get baseUrl {
    if (_override.isNotEmpty) return _override;
    return _liveBaseUrl;
  }

  // /// Web / iOS simulator / desktop -> localhost, Android emulator -> 10.0.2.2
  // static String get baseUrl {
  //   if (_override.isNotEmpty) return _override;
  //   if (kIsWeb) return 'http://localhost:8000';
  //   if (defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:8000';
  //   return 'http://localhost:8000';
  // }

  /// ws:// or wss:// version of [baseUrl].
  static String get wsBaseUrl => baseUrl.replaceFirst(RegExp(r'^http'), 'ws');

  static const connectTimeout = Duration(seconds: 45);
  static const receiveTimeout = Duration(seconds: 45);

  // ---- Auth
  static const login = '/auth/login';
  static const verifyOtp = '/auth/verify-otp';
  static const me = '/auth/me';
  static const addresses = '/auth/addresses';
  static const fcmToken = '/auth/fcm-token';

  // ---- Catalogue
  static const categories = '/categories';
  static const products = '/products';
  static const banners = '/banners';
  static const coupons = '/coupons';

  // ---- Orders
  static const quote = '/orders/quote';
  static const orders = '/orders';
  static const myOrders = '/orders/my';

  // ---- Payment
  static const paymentConfig = '/payment/config';
  static const paymentCreateOrder = '/payment/create-order';
  static const paymentVerify = '/payment/verify';
  static const paymentSimulate = '/payment/simulate';

  // ---- Admin
  static const adminStats = '/admin/stats';
  static const adminProducts = '/admin/products';
  static const adminCategories = '/admin/categories';
  static const adminOrders = '/admin/orders';
  static const adminSocket = '/admin/ws';
}

class AppConstants {
  AppConstants._();

  static const appName = 'Blinkito';
  static const tagline = 'Groceries in minutes';
  static const deliveryEtaMinutes = 10;
  static const maxQuantityPerItem = 20;

  /// Order statuses an admin can choose (same strings as the backend).
  static const orderStatuses = ['Order Placed', 'Packing', 'Out for Delivery', 'Delivered'];
  static const statusCancelled = 'Cancelled';
  static const statusPaymentPending = 'Payment Pending';
}
