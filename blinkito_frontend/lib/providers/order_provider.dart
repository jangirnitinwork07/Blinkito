import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/network/api_client.dart';
import '../core/network/socket_service.dart';
import '../data/models/cart_item_model.dart';
import '../data/models/order_model.dart';
import '../data/models/payment_model.dart';
import '../data/models/user_model.dart';
import '../data/repositories/order_repository.dart';

/// Placing orders, payments, My Orders and live order tracking.
class OrderProvider extends ChangeNotifier {
  OrderProvider({required OrderRepository repository}) : _repo = repository;

  final OrderRepository _repo;

  // My orders
  List<OrderModel> _orders = [];
  bool _loading = false;
  bool _loaded = false;
  String? _error;

  // Checkout
  bool _placing = false;
  PaymentConfig? _paymentConfig;

  // Live tracking
  OrderModel? _tracked;
  LiveSocket? _socket;
  Timer? _pollTimer;

  List<OrderModel> get orders => _orders;
  List<OrderModel> get activeOrders => _orders.where((o) => o.isActive).toList();
  bool get isLoading => _loading;
  bool get isLoaded => _loaded;
  bool get isPlacing => _placing;
  String? get error => _error;
  PaymentConfig? get paymentConfig => _paymentConfig;
  OrderModel? get trackedOrder => _tracked;
  bool get isLive => _socket?.connected.value ?? false;

  OrderModel? orderById(int id) {
    if (_tracked?.id == id) return _tracked;
    for (final o in _orders) {
      if (o.id == id) return o;
    }
    return null;
  }

  // ------------------------------------------------------------------ my orders
  Future<void> loadMyOrders({bool force = false}) async {
    if (_loading || (_loaded && !force)) return;
    _loading = true;
    notifyListeners();
    try {
      _orders = await _repo.myOrders(limit: 50);
      _loaded = true;
      _error = null;
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<OrderModel?> fetchOrder(int id) async {
    try {
      final order = await _repo.order(id);
      _upsert(order);
      return order;
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return null;
    }
  }

  Future<String?> cancelOrder(int id) async {
    try {
      _upsert(await _repo.cancel(id));
      return null;
    } on ApiException catch (e) {
      return e.message;
    }
  }

  Future<ReorderResponse?> reorder(int id) async {
    try {
      return await _repo.reorder(id);
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return null;
    }
  }

  // ------------------------------------------------------------------ checkout
  Future<PaymentConfig?> loadPaymentConfig() async {
    if (_paymentConfig != null) return _paymentConfig;
    try {
      _paymentConfig = await _repo.paymentConfig();
      notifyListeners();
    } on ApiException {
      // UI falls back to COD only
    }
    return _paymentConfig;
  }

  /// Creates the order. Throws [ApiException] (409 = stock problems) so the UI can react.
  Future<OrderModel> placeOrder({
    required List<CartItemModel> items,
    required String paymentMethod,
    int? addressId,
    AddressModel? inlineAddress,
    String? couponCode,
  }) async {
    _placing = true;
    notifyListeners();
    try {
      final order = await _repo.placeOrder(
        items: items,
        paymentMethod: paymentMethod,
        addressId: addressId,
        inlineAddress: inlineAddress,
        couponCode: couponCode,
      );
      if (!order.isPaymentPending) _upsert(order);
      return order;
    } finally {
      _placing = false;
      notifyListeners();
    }
  }

  Future<PaymentOrder> createPaymentOrder(int orderId) => _repo.createPaymentOrder(orderId);

  Future<PaymentResult> verifyPayment({
    required int orderId,
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
  }) async {
    final result = await _repo.verifyPayment(
      orderId: orderId,
      razorpayOrderId: razorpayOrderId,
      razorpayPaymentId: razorpayPaymentId,
      razorpaySignature: razorpaySignature,
    );
    _upsert(result.order);
    return result;
  }

  Future<PaymentResult> simulatePayment(int orderId, {bool success = true}) async {
    final result = await _repo.simulatePayment(orderId, success: success);
    _upsert(result.order);
    return result;
  }

  // ------------------------------------------------------------------ live tracking
  /// Loads the order and subscribes to its status changes over WebSocket,
  /// with a 20 s polling fallback while the socket is down.
  Future<void> startTracking(int orderId, String token) async {
    if (_tracked?.id == orderId && _socket != null) return;
    stopTracking(notify: false);
    _tracked = orderById(orderId);
    notifyListeners();

    final fresh = await fetchOrder(orderId);
    if (fresh != null) _tracked = fresh;
    notifyListeners();
    if (_tracked == null || !_tracked!.isActive) return;

    _socket = LiveSocket(
      path: _repo.trackingSocketPath(orderId),
      token: token,
      onEvent: (event, data) {
        if (data.isEmpty) return;
        final order = OrderModel.fromJson(data);
        if (order.id != orderId) return;
        _tracked = order;
        _upsert(order);
        if (!order.isActive) stopTracking(notify: false);
        notifyListeners();
      },
    )..connect();
    _socket!.connected.addListener(notifyListeners);

    _pollTimer = Timer.periodic(const Duration(seconds: 20), (_) async {
      if (isLive || _tracked == null) return;
      final o = await fetchOrder(orderId);
      if (o != null) {
        _tracked = o;
        if (!o.isActive) stopTracking(notify: false);
        notifyListeners();
      }
    });
  }

  void stopTracking({bool notify = true}) {
    _pollTimer?.cancel();
    _pollTimer = null;
    _socket?.connected.removeListener(notifyListeners);
    _socket?.dispose();
    _socket = null;
    if (notify) notifyListeners();
  }

  /// Called on logout.
  void clear() {
    stopTracking(notify: false);
    _orders = [];
    _tracked = null;
    _loaded = false;
    _error = null;
    notifyListeners();
  }

  void _upsert(OrderModel order) {
    final i = _orders.indexWhere((o) => o.id == order.id);
    if (i == -1) {
      _orders = [order, ..._orders];
    } else {
      _orders = List.of(_orders)..[i] = order;
    }
    if (_tracked?.id == order.id) _tracked = order;
    notifyListeners();
  }

  @override
  void dispose() {
    stopTracking(notify: false);
    super.dispose();
  }
}
