import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../core/constants/api_constants.dart';
import '../core/network/api_client.dart';
import '../core/storage/local_storage.dart';
import '../data/models/bill_model.dart';
import '../data/models/cart_item_model.dart';
import '../data/models/product_model.dart';
import '../data/repositories/order_repository.dart';

/// Cart lines (persisted), coupon and the server-calculated bill.
class CartProvider extends ChangeNotifier {
  CartProvider({required OrderRepository repository, required LocalStorage storage})
      : _repo = repository,
        _storage = storage {
    _restore();
  }

  final OrderRepository _repo;
  final LocalStorage _storage;

  final LinkedHashMap<int, CartItemModel> _items = LinkedHashMap();
  String? _couponCode;

  QuoteResponse? _quote;
  bool _quoting = false;
  String? _quoteError;
  Timer? _quoteDebounce;
  int _quoteSeq = 0;

  /// Last "can't add more" style message for a SnackBar.
  String? _notice;

  // ------------------------------------------------------------------ getters
  List<CartItemModel> get items => _items.values.toList(growable: false);
  bool get isEmpty => _items.isEmpty;
  bool get isNotEmpty => _items.isNotEmpty;

  /// Total units (shown on the floating cart bar).
  int get itemCount => _items.values.fold(0, (sum, i) => sum + i.quantity);
  int get lineCount => _items.length;

  /// Instant local totals (shown before the server quote arrives).
  double get localItemTotal => _items.values.fold(0.0, (sum, i) => sum + i.lineTotal);
  double get localMrpTotal => _items.values.fold(0.0, (sum, i) => sum + i.lineMrp);

  /// Best available total for the floating cart bar.
  double get displayTotal => _quote?.bill.itemTotal ?? localItemTotal;

  String? get couponCode => _couponCode;
  QuoteResponse? get quote => _quote;
  BillSummary? get bill => _quote?.bill;
  bool get isQuoting => _quoting;
  String? get quoteError => _quoteError;
  bool get hasProblems => _quote?.hasProblems ?? false;

  int quantityOf(int productId) => _items[productId]?.quantity ?? 0;
  bool contains(int productId) => _items.containsKey(productId);

  String? takeNotice() {
    final n = _notice;
    _notice = null;
    return n;
  }

  int _maxFor(int stock) => math.min(stock, AppConstants.maxQuantityPerItem);

  // ------------------------------------------------------------------ mutations
  /// Adds one unit (the ADD button). Returns false if the stock limit was hit.
  bool add(ProductModel product) {
    if (!product.inStock) {
      _notice = '${product.name} is out of stock';
      notifyListeners();
      return false;
    }
    final existing = _items[product.id];
    if (existing != null) {
      existing.updateFrom(product);
      return increment(product.id);
    }
    _items[product.id] = CartItemModel.fromProduct(product);
    _changed();
    return true;
  }

  bool increment(int productId) {
    final item = _items[productId];
    if (item == null) return false;
    final max = _maxFor(item.stock);
    if (item.quantity >= max) {
      _notice = max < AppConstants.maxQuantityPerItem
          ? 'Only ${item.stock} ${item.name} available'
          : 'You can add up to $max of this item';
      notifyListeners();
      return false;
    }
    item.quantity++;
    _changed();
    return true;
  }

  void decrement(int productId) {
    final item = _items[productId];
    if (item == null) return;
    if (item.quantity <= 1) {
      _items.remove(productId);
    } else {
      item.quantity--;
    }
    _changed();
  }

  void setQuantity(int productId, int quantity) {
    final item = _items[productId];
    if (item == null) return;
    if (quantity <= 0) {
      _items.remove(productId);
    } else {
      item.quantity = math.min(quantity, _maxFor(item.stock));
    }
    _changed();
  }

  void remove(int productId) {
    if (_items.remove(productId) != null) _changed();
  }

  void clear() {
    _items.clear();
    _couponCode = null;
    _quote = null;
    _quoteError = null;
    _storage.saveCoupon(null);
    _persist();
    notifyListeners();
  }

  /// Refills the cart from a previous order (Reorder).
  void addAll(List<({ProductModel product, int quantity})> lines, {bool replace = false}) {
    if (replace) _items.clear();
    for (final line in lines) {
      if (!line.product.inStock) continue;
      final existing = _items[line.product.id];
      final qty = math.min((existing?.quantity ?? 0) + line.quantity, _maxFor(line.product.stock));
      _items[line.product.id] = CartItemModel.fromProduct(line.product, quantity: qty);
    }
    _changed();
  }

  /// Fixes the cart after the server reported stock problems.
  void applyProblems() {
    final problems = _quote?.problems ?? const <QuoteProblem>[];
    for (final p in problems) {
      if (p.availableStock > 0) {
        final item = _items[p.productId];
        if (item != null) {
          item.stock = p.availableStock;
          item.quantity = math.min(item.quantity, p.availableStock);
        }
      } else {
        _items.remove(p.productId);
      }
    }
    _changed();
  }

  // ------------------------------------------------------------------ coupon
  /// Applies a coupon; returns the server's message (success or reason it failed).
  Future<String?> applyCoupon(String code) async {
    final cleaned = code.trim().toUpperCase();
    if (cleaned.isEmpty) return 'Enter a coupon code';
    final previous = _couponCode;
    _couponCode = cleaned;
    await refreshQuote();
    final bill = _quote?.bill;
    if (bill == null) {
      _couponCode = previous;
      return _quoteError ?? 'Could not apply coupon';
    }
    if (!bill.couponApplied) {
      _couponCode = previous;
      final message = bill.couponMessage;
      await refreshQuote(); // recalc without the rejected coupon
      return message ?? 'Coupon not applicable';
    }
    await _storage.saveCoupon(cleaned);
    return bill.couponMessage;
  }

  Future<void> removeCoupon() async {
    _couponCode = null;
    await _storage.saveCoupon(null);
    await refreshQuote();
  }

  // ------------------------------------------------------------------ quote
  /// Fetches the bill from POST /orders/quote. The cart screen calls this on open;
  /// every change afterwards re-quotes automatically (debounced).
  Future<void> refreshQuote() async {
    _quoteDebounce?.cancel();
    if (_items.isEmpty) {
      _quote = null;
      _quoteError = null;
      notifyListeners();
      return;
    }
    final seq = ++_quoteSeq;
    _quoting = true;
    notifyListeners();
    try {
      final result = await _repo.quote(items, couponCode: _couponCode);
      if (seq != _quoteSeq) return;
      _quote = result;
      _quoteError = null;
      _syncFromQuote(result);
    } on ApiException catch (e) {
      if (seq == _quoteSeq) _quoteError = e.message;
    } finally {
      if (seq == _quoteSeq) {
        _quoting = false;
        notifyListeners();
      }
    }
  }

  /// Keeps local snapshot prices in line with the server.
  void _syncFromQuote(QuoteResponse q) {
    var changed = false;
    for (final line in q.lines) {
      final item = _items[line.productId];
      if (item != null && (item.price != line.price || item.mrp != line.mrp)) {
        item
          ..price = line.price
          ..mrp = line.mrp;
        changed = true;
      }
    }
    if (changed) _persist();
  }

  void _changed() {
    _persist();
    notifyListeners();
    if (_quote != null || _quoting) {
      // The cart screen is (or was) showing a bill: keep it fresh.
      _quoteDebounce?.cancel();
      _quoteDebounce = Timer(const Duration(milliseconds: 400), refreshQuote);
    }
  }

  void _persist() => _storage.saveCart(_items.values.map((e) => e.toJson()).toList());

  void _restore() {
    for (final raw in _storage.cart) {
      if (raw is Map<String, dynamic>) {
        final item = CartItemModel.fromJson(raw);
        if (item.productId > 0 && item.quantity > 0) _items[item.productId] = item;
      }
    }
    _couponCode = _storage.coupon;
  }

  @override
  void dispose() {
    _quoteDebounce?.cancel();
    super.dispose();
  }
}
