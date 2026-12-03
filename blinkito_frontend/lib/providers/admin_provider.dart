import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';
import '../core/network/socket_service.dart';
import '../data/models/dashboard_model.dart';
import '../data/models/order_model.dart';
import '../data/models/product_model.dart';
import '../data/repositories/admin_repository.dart';

/// Admin panel state: dashboard, products, categories, orders + live order feed.
class AdminProvider extends ChangeNotifier {
  AdminProvider({required AdminRepository repository}) : _repo = repository;

  final AdminRepository _repo;

  DashboardStats? _stats;
  List<ProductModel> _products = [];
  List<CategoryModel> _categories = [];
  List<OrderModel> _orders = [];
  String? _orderStatusFilter; // null = all
  String _productSearch = '';
  int? _productCategoryFilter;

  bool _statsLoading = false;
  bool _productsLoading = false;
  bool _categoriesLoading = false;
  bool _ordersLoading = false;
  bool _saving = false;
  String? _error;

  LiveSocket? _socket;
  int _newOrders = 0;
  OrderModel? _latestIncoming;
  Timer? _statsDebounce;
  final Set<int> _updatingOrderIds = {};

  // ------------------------------------------------------------------ getters
  DashboardStats? get stats => _stats;
  List<ProductModel> get products => _products;
  List<CategoryModel> get categories => _categories;
  List<OrderModel> get orders => _orders;
  String? get orderStatusFilter => _orderStatusFilter;
  String get productSearch => _productSearch;
  int? get productCategoryFilter => _productCategoryFilter;
  bool get isStatsLoading => _statsLoading;
  bool get isProductsLoading => _productsLoading;
  bool get isCategoriesLoading => _categoriesLoading;
  bool get isOrdersLoading => _ordersLoading;
  bool get isSaving => _saving;
  String? get error => _error;
  bool get isLive => _socket?.connected.value ?? false;
  int get newOrdersCount => _newOrders;
  bool isUpdatingOrder(int id) => _updatingOrderIds.contains(id);

  /// Set when a new order arrives over the socket; read it once to show a toast.
  OrderModel? takeLatestIncoming() {
    final o = _latestIncoming;
    _latestIncoming = null;
    return o;
  }

  String categoryName(int id) {
    for (final c in _categories) {
      if (c.id == id) return c.name;
    }
    return '';
  }

  // ------------------------------------------------------------------ dashboard
  Future<void> loadStats({bool silent = false}) async {
    if (!silent) {
      _statsLoading = true;
      notifyListeners();
    }
    try {
      _stats = await _repo.stats();
      _error = null;
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      _statsLoading = false;
      notifyListeners();
    }
  }

  // ------------------------------------------------------------------ products
  Future<void> loadProducts({String? search, int? categoryId, bool keepFilters = false}) async {
    if (!keepFilters) {
      _productSearch = search ?? '';
      _productCategoryFilter = categoryId;
    }
    _productsLoading = true;
    notifyListeners();
    try {
      _products = await _repo.products(
        search: _productSearch.isEmpty ? null : _productSearch,
        categoryId: _productCategoryFilter,
      );
      _error = null;
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      _productsLoading = false;
      notifyListeners();
    }
  }

  /// Create when [id] is null, otherwise update. Returns an error message or null.
  Future<String?> saveProduct(ProductModel product, {int? id}) => _guardSave(() async {
        final saved = id == null
            ? await _repo.createProduct(product)
            : await _repo.updateProduct(id, product.toRequest());
        _upsertProduct(saved);
        _scheduleStatsRefresh();
      });

  Future<String?> toggleProduct(int id) => _guardSave(() async {
        _upsertProduct(await _repo.toggleProduct(id));
        _scheduleStatsRefresh();
      });

  Future<String?> updateStock(int id, int stock) => _guardSave(() async {
        _upsertProduct(await _repo.updateStock(id, stock));
        _scheduleStatsRefresh();
      });

  Future<String?> deleteProduct(int id) => _guardSave(() async {
        await _repo.deleteProduct(id);
        _products = _products.where((p) => p.id != id).toList();
        _scheduleStatsRefresh();
      });

  ProductModel? productById(int id) {
    for (final p in _products) {
      if (p.id == id) return p;
    }
    return null;
  }

  // ------------------------------------------------------------------ categories
  Future<void> loadCategories() async {
    _categoriesLoading = true;
    notifyListeners();
    try {
      _categories = await _repo.categories();
      _error = null;
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      _categoriesLoading = false;
      notifyListeners();
    }
  }

  Future<String?> saveCategory(CategoryModel category, {int? id}) => _guardSave(() async {
        if (id == null) {
          await _repo.createCategory(category);
        } else {
          await _repo.updateCategory(id, category.toRequest());
        }
        await loadCategories(); // refresh counts and ordering
      });

  Future<String?> deleteCategory(int id) => _guardSave(() async {
        await _repo.deleteCategory(id);
        _categories = _categories.where((c) => c.id != id).toList();
      });

  // ------------------------------------------------------------------ orders
  Future<void> loadOrders({String? status}) async {
    _orderStatusFilter = status;
    _ordersLoading = true;
    notifyListeners();
    try {
      _orders = await _repo.orders(status: status);
      _error = null;
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      _ordersLoading = false;
      notifyListeners();
    }
  }

  Future<String?> updateOrderStatus(int orderId, String status) async {
    _updatingOrderIds.add(orderId);
    notifyListeners();
    try {
      final updated = await _repo.updateOrderStatus(orderId, status);
      _upsertOrder(updated);
      _scheduleStatsRefresh();
      return null;
    } on ApiException catch (e) {
      return e.message;
    } finally {
      _updatingOrderIds.remove(orderId);
      notifyListeners();
    }
  }

  void clearNewOrders() {
    if (_newOrders == 0) return;
    _newOrders = 0;
    notifyListeners();
  }

  // ------------------------------------------------------------------ live feed
  void connectLive(String token) {
    if (_socket != null) return;
    _socket = LiveSocket(
      path: ApiConstants.adminSocket,
      token: token,
      onEvent: (event, data) {
        if (data.isEmpty || data['id'] == null) return;
        final order = OrderModel.fromJson(data);
        if (event == 'order_created') {
          _newOrders++;
          _latestIncoming = order;
        }
        _upsertOrder(order, insertIfMissing: true);
        _scheduleStatsRefresh();
      },
    )..connect();
    _socket!.connected.addListener(notifyListeners);
  }

  void disconnectLive() {
    _socket?.connected.removeListener(notifyListeners);
    _socket?.dispose();
    _socket = null;
  }

  /// Called on logout.
  void clear() {
    disconnectLive();
    _statsDebounce?.cancel();
    _stats = null;
    _products = [];
    _categories = [];
    _orders = [];
    _newOrders = 0;
    _error = null;
    notifyListeners();
  }

  // ------------------------------------------------------------------ helpers
  Future<String?> _guardSave(Future<void> Function() action) async {
    _saving = true;
    notifyListeners();
    try {
      await action();
      _error = null;
      return null;
    } on ApiException catch (e) {
      return e.message;
    } finally {
      _saving = false;
      notifyListeners();
    }
  }

  void _upsertProduct(ProductModel p) {
    final i = _products.indexWhere((e) => e.id == p.id);
    if (i == -1) {
      _products = [p, ..._products];
    } else {
      _products = List.of(_products)..[i] = p;
    }
  }

  void _upsertOrder(OrderModel order, {bool insertIfMissing = false}) {
    final matchesFilter = _orderStatusFilter == null || _orderStatusFilter == order.status;
    final i = _orders.indexWhere((o) => o.id == order.id);
    if (i != -1) {
      _orders = List.of(_orders);
      if (matchesFilter) {
        _orders[i] = order;
      } else {
        _orders.removeAt(i);
      }
    } else if (insertIfMissing && matchesFilter) {
      _orders = [order, ..._orders];
    }
    notifyListeners();
  }

  void _scheduleStatsRefresh() {
    _statsDebounce?.cancel();
    _statsDebounce = Timer(const Duration(milliseconds: 800), () => loadStats(silent: true));
  }

  @override
  void dispose() {
    _statsDebounce?.cancel();
    disconnectLive();
    super.dispose();
  }
}
