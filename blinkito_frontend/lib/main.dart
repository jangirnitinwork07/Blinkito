import 'package:flutter/material.dart';
import 'package:flutter_web_plugins/url_strategy.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import 'core/constants/api_constants.dart';
import 'core/network/api_client.dart';
import 'core/router/app_router.dart';
import 'core/services/notification_service.dart';
import 'core/storage/local_storage.dart';
import 'core/theme/app_theme.dart';
import 'data/repositories/admin_repository.dart';
import 'data/repositories/auth_repository.dart';
import 'data/repositories/order_repository.dart';
import 'data/repositories/product_repository.dart';
import 'providers/address_provider.dart';
import 'providers/admin_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/cart_provider.dart';
import 'providers/order_provider.dart';
import 'providers/product_provider.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  usePathUrlStrategy(); // clean web URLs: /admin instead of /#/admin

  // Push notifications. Safe if Firebase isn't configured: the app runs without pushes.
  await NotificationService.initFirebase();

  final storage = await LocalStorage.init();
  final api = ApiClient(storage);

  final authRepo = AuthRepository(api);
  final productRepo = ProductRepository(api);
  final orderRepo = OrderRepository(api);
  final adminRepo = AdminRepository(api);

  final auth = AuthProvider(repository: authRepo, storage: storage, api: api)..init();
  auth.beforeLogout = NotificationService.instance.unregister;

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider(create: (_) => ProductProvider(repository: productRepo)),
        ChangeNotifierProvider(create: (_) => CartProvider(repository: orderRepo, storage: storage)),
        ChangeNotifierProvider(create: (_) => AddressProvider(repository: authRepo, storage: storage)),
        ChangeNotifierProvider(create: (_) => OrderProvider(repository: orderRepo)),
        ChangeNotifierProvider(create: (_) => AdminProvider(repository: adminRepo)),
      ],
      child: BlinkitoApp(auth: auth, api: api),
    ),
  );
}

class BlinkitoApp extends StatefulWidget {
  const BlinkitoApp({super.key, required this.auth, required this.api});

  final AuthProvider auth;
  final ApiClient api;

  @override
  State<BlinkitoApp> createState() => _BlinkitoAppState();
}

class _BlinkitoAppState extends State<BlinkitoApp> {
  late final GoRouter _router = createRouter(widget.auth);
  bool _wasLoggedIn = false;

  @override
  void initState() {
    super.initState();
    NotificationService.instance.attach(api: widget.api, router: _router);
    _wasLoggedIn = widget.auth.isLoggedIn;
    widget.auth.addListener(_onAuthChanged);
    if (_wasLoggedIn) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _onLogin());
    }
  }

  /// Keeps user-scoped providers in sync with login / logout.
  void _onAuthChanged() {
    final loggedIn = widget.auth.isLoggedIn;
    if (loggedIn == _wasLoggedIn) return;
    _wasLoggedIn = loggedIn;
    if (loggedIn) {
      _onLogin();
    } else {
      context.read<AddressProvider>().clear();
      context.read<OrderProvider>().clear();
      context.read<AdminProvider>().clear();
    }
  }

  void _onLogin() {
    if (!mounted) return;
    context.read<AddressProvider>().load(force: true);
    NotificationService.instance.registerForUser(); // login or app open while logged in
  }

  @override
  void dispose() {
    widget.auth.removeListener(_onAuthChanged);
    NotificationService.instance.dispose();
    _router.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: AppConstants.appName,
      debugShowCheckedModeBanner: false,
      scaffoldMessengerKey: NotificationService.instance.messengerKey,
      theme: AppTheme.light,
      routerConfig: _router,
    );
  }
}
