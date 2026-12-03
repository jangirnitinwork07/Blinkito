import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../firebase_options.dart';
import '../constants/api_constants.dart';
import '../network/api_client.dart';
import '../router/app_router.dart';
import '../theme/app_theme.dart';

/// Background / terminated-state handler (Android & iOS only).
/// Notification messages are displayed by the OS; this just has to exist and be top-level.
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await NotificationService.initFirebase();
  debugPrint('[FCM] background message: ${message.messageId}');
}

/// Firebase Cloud Messaging: permission, token sync with the backend,
/// purple in-app banner for foreground pushes and tap-to-open order tracking.
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  /// Web push certificate (Firebase Console > Project settings > Cloud Messaging > Web Push certificates).
  /// Override without editing code: flutter run -d chrome --dart-define=FCM_VAPID_KEY=xxxx
  static const String vapidKey = String.fromEnvironment(
    'FCM_VAPID_KEY',
    defaultValue: 'BE6OLB0tM37E8RG-tQ78bEDjVwQUSBGd23qInTM37tASyURlYMjbU_mr3UvuCe_vin12K55NL1ZAY1wHDPC5izQ',
  );

  static bool get _vapidKeyMissing => vapidKey.isEmpty || vapidKey.startsWith('PASTE_');

  /// Give this to MaterialApp.router so banners work from anywhere.
  final GlobalKey<ScaffoldMessengerState> messengerKey = GlobalKey<ScaffoldMessengerState>();

  static bool _firebaseReady = false;
  static bool get isAvailable => _firebaseReady;

  ApiClient? _api;
  GoRouter? _router;
  bool _listening = false;
  String? _lastSentToken;
  int? _pendingOrderId; // tapped while the splash screen was still up
  final List<StreamSubscription> _subs = [];

  // ------------------------------------------------------------------ setup
  /// Call once in main() before runApp. Never throws: without a valid Firebase config the
  /// app still runs, just without push notifications.
  static Future<bool> initFirebase() async {
    if (_firebaseReady) return true;
    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
      }
      if (!kIsWeb) {
        FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
      }
      _firebaseReady = true;
    } catch (e) {
      debugPrint('[FCM] Firebase init skipped: $e');
      _firebaseReady = false;
    }
    return _firebaseReady;
  }

  /// Wires the service to the API client and router; starts the message listeners.
  Future<void> attach({required ApiClient api, required GoRouter router}) async {
    _api = api;
    _router = router;
    if (!_firebaseReady || _listening) return;
    _listening = true;

    final messaging = FirebaseMessaging.instance;

    // iOS: also show the system banner while the app is open? We show our own banner instead.
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      await messaging.setForegroundNotificationPresentationOptions(alert: false, badge: true, sound: true);
    }

    _subs.add(FirebaseMessaging.onMessage.listen(_onForegroundMessage));
    _subs.add(FirebaseMessaging.onMessageOpenedApp.listen(_onMessageTapped));
    _subs.add(messaging.onTokenRefresh.listen((token) => _sendTokenToBackend(token, force: true)));

    // App launched from a terminated state by tapping a notification.
    try {
      final initial = await messaging.getInitialMessage();
      if (initial != null) _onMessageTapped(initial);
    } catch (e) {
      debugPrint('[FCM] getInitialMessage failed: $e');
    }
  }

  /// Call after login and on app start when a session already exists.
  Future<void> registerForUser() async {
    if (!_firebaseReady || _api?.token == null) return;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        debugPrint('[FCM] notification permission denied');
        return;
      }
      final token = await _getToken();
      if (token != null) await _sendTokenToBackend(token);
    } catch (e) {
      debugPrint('[FCM] register failed: $e');
    }
  }

  /// Call just before logout (while the auth token is still valid).
  Future<void> unregister() async {
    _lastSentToken = null;
    if (!_firebaseReady || _api?.token == null) return;
    try {
      await _api!.delete(ApiConstants.fcmToken);
    } catch (e) {
      debugPrint('[FCM] unregister failed: $e');
    }
  }

  Future<String?> _getToken() async {
    final messaging = FirebaseMessaging.instance;
    if (kIsWeb) {
      if (_vapidKeyMissing) {
        debugPrint('[FCM] Web push disabled: set NotificationService.vapidKey (or --dart-define=FCM_VAPID_KEY).');
        return null;
      }
      return messaging.getToken(vapidKey: vapidKey);
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      // The APNs token must exist before an FCM token can be issued on iOS.
      var apns = await messaging.getAPNSToken();
      for (var i = 0; apns == null && i < 5; i++) {
        await Future<void>.delayed(const Duration(seconds: 1));
        apns = await messaging.getAPNSToken();
      }
      if (apns == null) {
        debugPrint('[FCM] APNs token not available (simulator or push capability missing)');
        return null;
      }
    }
    return messaging.getToken();
  }

  Future<void> _sendTokenToBackend(String token, {bool force = false}) async {
    final api = _api;
    if (api == null || api.token == null) return; // not logged in: sent after login
    if (!force && token == _lastSentToken) return;
    try {
      await api.post(ApiConstants.fcmToken, data: {'token': token, 'platform': _platformName});
      _lastSentToken = token;
      debugPrint('[FCM] token registered with backend');
    } catch (e) {
      debugPrint('[FCM] could not save token: $e');
    }
  }

  static String get _platformName {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return 'android';
      case TargetPlatform.iOS:
        return 'ios';
      default:
        return defaultTargetPlatform.name;
    }
  }

  // ------------------------------------------------------------------ messages
  void _onForegroundMessage(RemoteMessage message) {
    final title = message.notification?.title ?? message.data['title']?.toString() ?? 'Blinkito';
    final body = message.notification?.body ?? message.data['body']?.toString() ?? '';
    final orderId = _orderIdOf(message);
    _showBanner(title, body, orderId);
  }

  void _onMessageTapped(RemoteMessage message) {
    final orderId = _orderIdOf(message);
    if (orderId != null) openOrder(orderId);
  }

  static int? _orderIdOf(RemoteMessage message) => int.tryParse('${message.data['order_id'] ?? ''}');

  /// Navigates to the order tracking screen, waiting for the splash screen to finish first.
  void openOrder(int orderId) {
    final router = _router;
    if (router == null) return;
    if (_currentPath(router) == Routes.splash) {
      final alreadyWaiting = _pendingOrderId != null;
      _pendingOrderId = orderId;
      if (!alreadyWaiting) router.routerDelegate.addListener(_flushPendingOrder);
      return;
    }
    router.push(Routes.order(orderId));
  }

  void _flushPendingOrder() {
    final router = _router;
    if (router == null || _currentPath(router) == Routes.splash) return;
    router.routerDelegate.removeListener(_flushPendingOrder);
    final id = _pendingOrderId;
    _pendingOrderId = null;
    if (id != null) {
      // Let the splash -> home transition settle before pushing.
      WidgetsBinding.instance.addPostFrameCallback((_) => router.push(Routes.order(id)));
    }
  }

  static String _currentPath(GoRouter router) {
    try {
      return router.routerDelegate.currentConfiguration.uri.path;
    } catch (_) {
      return '';
    }
  }

  void _showBanner(String title, String body, int? orderId) {
    final messenger = messengerKey.currentState;
    if (messenger == null) return;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.primary,
          elevation: 8,
          duration: const Duration(seconds: 5),
          margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          content: InkWell(
            onTap: orderId == null
                ? null
                : () {
                    messenger.hideCurrentSnackBar();
                    openOrder(orderId);
                  },
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.local_shipping_rounded, color: Colors.white, size: 22),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                      if (body.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          body,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 12.5),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          action: orderId == null
              ? null
              : SnackBarAction(
                  label: 'TRACK',
                  textColor: Colors.white,
                  onPressed: () => openOrder(orderId),
                ),
        ),
      );
  }

  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _listening = false;
  }
}
