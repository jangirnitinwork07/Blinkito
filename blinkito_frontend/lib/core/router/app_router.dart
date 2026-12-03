import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../presentation/screens/admin/admin_dashboard_screen.dart';
import '../../presentation/screens/admin/manage_categories_screen.dart';
import '../../presentation/screens/admin/manage_orders_screen.dart';
import '../../presentation/screens/admin/manage_products_screen.dart';
import '../../presentation/screens/admin/product_form_screen.dart';
import '../../presentation/screens/auth/login_screen.dart';
import '../../presentation/screens/cart/cart_screen.dart';
import '../../presentation/screens/category/category_screen.dart';
import '../../presentation/screens/details/product_details_screen.dart';
import '../../presentation/screens/home/home_screen.dart';
import '../../presentation/screens/orders/my_orders_screen.dart';
import '../../presentation/screens/orders/order_tracking_screen.dart';
import '../../presentation/screens/payment/payment_screen.dart';
import '../../presentation/screens/profile/profile_screen.dart';
import '../../presentation/screens/splash/splash_screen.dart';
import '../../providers/auth_provider.dart';

/// Route names/paths in one place.
class Routes {
  Routes._();

  static const splash = '/splash';
  static const home = '/';
  static const login = '/login';
  static const cart = '/cart';
  static const payment = '/payment';
  static const orders = '/orders';
  static const profile = '/profile';
  static String category(int id) => '/category/$id';
  static String product(int id) => '/product/$id';
  static String order(int id, {bool justPlaced = false}) => '/order/$id${justPlaced ? '?new=1' : ''}';

  static const admin = '/admin';
  static const adminLogin = '/admin/login';
  static const adminProducts = '/admin/products';
  static const adminNewProduct = '/admin/products/new';
  static String adminEditProduct(int id) => '/admin/products/$id/edit';
  static const adminCategories = '/admin/categories';
  static const adminOrders = '/admin/orders';

  /// Customer pages that need a login.
  static const _protected = [payment, orders, profile, '/order/'];

  static bool isProtected(String path) => _protected.any((p) => path == p || path.startsWith(p));
}

GoRouter createRouter(AuthProvider auth) {
  return GoRouter(
    initialLocation: Routes.splash,
    refreshListenable: auth,
    debugLogDiagnostics: false,
    redirect: (context, state) {
      final path = state.uri.path;
      final loggedIn = auth.isLoggedIn;

      // ---- Admin area
      if (path.startsWith(Routes.admin)) {
        final isAdminLogin = path == Routes.adminLogin;
        if (!loggedIn) return isAdminLogin ? null : Routes.adminLogin;
        if (!auth.isAdmin) return isAdminLogin ? null : Routes.adminLogin;
        if (isAdminLogin) return Routes.admin;
        return null;
      }

      // ---- Customer login page
      if (path == Routes.login) {
        if (!loggedIn) return null;
        final from = state.uri.queryParameters['from'];
        return (from != null && from.startsWith('/') && from != Routes.login) ? from : Routes.home;
      }

      // ---- Protected customer pages
      if (!loggedIn && Routes.isProtected(path)) {
        return Uri(path: Routes.login, queryParameters: {'from': state.uri.toString()}).toString();
      }
      return null;
    },
    routes: [
      GoRoute(path: Routes.splash, builder: (_, __) => const SplashScreen()),
      GoRoute(path: Routes.home, builder: (_, __) => const HomeScreen()),
      GoRoute(
        path: Routes.login,
        builder: (_, state) => LoginScreen(redirectTo: state.uri.queryParameters['from']),
      ),
      GoRoute(
        path: '/category/:id',
        builder: (_, state) => CategoryScreen(categoryId: _id(state)),
      ),
      GoRoute(
        path: '/product/:id',
        builder: (_, state) => ProductDetailsScreen(productId: _id(state)),
      ),
      GoRoute(path: Routes.cart, builder: (_, __) => const CartScreen()),
      GoRoute(path: Routes.payment, builder: (_, __) => const PaymentScreen()),
      GoRoute(path: Routes.orders, builder: (_, __) => const MyOrdersScreen()),
      GoRoute(
        path: '/order/:id',
        builder: (_, state) => OrderTrackingScreen(
          orderId: _id(state),
          justPlaced: state.uri.queryParameters['new'] == '1',
        ),
      ),
      GoRoute(path: Routes.profile, builder: (_, __) => const ProfileScreen()),

      // ---- Admin (web/desktop optimised)
      GoRoute(path: Routes.adminLogin, builder: (_, __) => const LoginScreen(adminMode: true)),
      GoRoute(path: Routes.admin, builder: (_, __) => const AdminDashboardScreen()),
      GoRoute(path: Routes.adminProducts, builder: (_, __) => const ManageProductsScreen()),
      GoRoute(path: Routes.adminNewProduct, builder: (_, __) => const ProductFormScreen()),
      GoRoute(
        path: '/admin/products/:id/edit',
        builder: (_, state) => ProductFormScreen(productId: _id(state)),
      ),
      GoRoute(path: Routes.adminCategories, builder: (_, __) => const ManageCategoriesScreen()),
      GoRoute(path: Routes.adminOrders, builder: (_, __) => const ManageOrdersScreen()),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.search_off_rounded, size: 56),
            const SizedBox(height: 12),
            Text('Page not found: ${state.uri.path}'),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: () => context.go(Routes.home), child: const Text('Go home')),
          ],
        ),
      ),
    ),
  );
}

int _id(GoRouterState state) => int.tryParse(state.pathParameters['id'] ?? '') ?? 0;
