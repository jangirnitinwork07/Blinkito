import 'dart:async';

import 'package:flutter/foundation.dart';

import '../core/network/api_client.dart';
import '../data/models/product_model.dart';
import '../data/repositories/product_repository.dart';

/// Home catalogue: categories, banners, product grid, live search and product details.
class ProductProvider extends ChangeNotifier {
  ProductProvider({required ProductRepository repository}) : _repo = repository;

  final ProductRepository _repo;

  List<CategoryModel> _categories = [];
  List<BannerModel> _banners = [];
  List<ProductModel> _products = [];
  int? _selectedCategoryId;
  String _sort = 'relevance';
  bool _homeLoading = false;
  bool _productsLoading = false;
  String? _error;

  // Search
  String _query = '';
  List<ProductModel> _searchResults = [];
  bool _searching = false;
  Timer? _debounce;
  int _searchSeq = 0;

  // Detail caches
  final Map<int, ProductModel> _cache = {};
  final Map<int, List<ProductModel>> _similar = {};

  List<CategoryModel> get categories => _categories;
  List<BannerModel> get banners => _banners;
  List<ProductModel> get products => _products;
  int? get selectedCategoryId => _selectedCategoryId;
  String get sort => _sort;
  bool get isHomeLoading => _homeLoading;
  bool get isProductsLoading => _productsLoading;
  String? get error => _error;
  bool get hasHomeData => _categories.isNotEmpty || _products.isNotEmpty;

  String get query => _query;
  bool get isSearchActive => _query.trim().isNotEmpty;
  bool get isSearching => _searching;
  List<ProductModel> get searchResults => _searchResults;

  CategoryModel? get selectedCategory {
    for (final c in _categories) {
      if (c.id == _selectedCategoryId) return c;
    }
    return null;
  }

  CategoryModel? categoryById(int id) {
    for (final c in _categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  ProductModel? cached(int id) => _cache[id];
  List<ProductModel>? cachedSimilar(int id) => _similar[id];

  /// Products of one category from what is already loaded (for category rows on Home).
  List<ProductModel> productsInCategory(int categoryId) =>
      _products.where((p) => p.categoryId == categoryId).toList();

  /// Loads categories, banners and products in parallel.
  Future<void> loadHome({bool force = false}) async {
    if (_homeLoading || (hasHomeData && !force)) return;
    _homeLoading = true;
    _error = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        _repo.categories(),
        _repo.banners(),
        _repo.products(categoryId: _selectedCategoryId, sort: _sort, limit: 100),
      ]);
      _categories = results[0] as List<CategoryModel>;
      _banners = results[1] as List<BannerModel>;
      _setProducts((results[2] as ProductPage).items);
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      _homeLoading = false;
      notifyListeners();
    }
  }

  Future<void> refresh() => loadHome(force: true);

  /// null = "All".
  Future<void> selectCategory(int? categoryId) async {
    if (_selectedCategoryId == categoryId) return;
    _selectedCategoryId = categoryId;
    await _loadProducts();
  }

  Future<void> setSort(String sort) async {
    if (_sort == sort) return;
    _sort = sort;
    await _loadProducts();
  }

  Future<void> _loadProducts() async {
    _productsLoading = true;
    notifyListeners();
    try {
      final page = await _repo.products(categoryId: _selectedCategoryId, sort: _sort, limit: 100);
      _setProducts(page.items);
      _error = null;
    } on ApiException catch (e) {
      _error = e.message;
    } finally {
      _productsLoading = false;
      notifyListeners();
    }
  }

  /// Fetches products of a category without touching the Home grid (Category screen).
  Future<List<ProductModel>> fetchCategoryProducts(int categoryId, {String sort = 'relevance'}) async {
    final page = await _repo.products(categoryId: categoryId, sort: sort, limit: 100);
    for (final p in page.items) {
      _cache[p.id] = p;
    }
    return page.items;
  }

  // ------------------------------------------------------------------ search
  /// Instant filtering: local match immediately, server results after 300 ms.
  void search(String text) {
    _query = text;
    _debounce?.cancel();
    final q = text.trim().toLowerCase();
    if (q.isEmpty) {
      _searchResults = [];
      _searching = false;
      notifyListeners();
      return;
    }
    _searchResults = _products
        .where((p) =>
            p.name.toLowerCase().contains(q) || (p.categoryName ?? '').toLowerCase().contains(q))
        .toList();
    _searching = true;
    notifyListeners();
    _debounce = Timer(const Duration(milliseconds: 300), () => _remoteSearch(text.trim()));
  }

  Future<void> _remoteSearch(String text) async {
    final seq = ++_searchSeq;
    try {
      final page = await _repo.products(search: text, limit: 50);
      if (seq != _searchSeq || _query.trim() != text) return; // a newer search started
      _searchResults = page.items;
      for (final p in page.items) {
        _cache[p.id] = p;
      }
    } on ApiException catch (e) {
      if (seq == _searchSeq) _error = e.message;
    } finally {
      if (seq == _searchSeq) {
        _searching = false;
        notifyListeners();
      }
    }
  }

  void clearSearch() => search('');

  // ------------------------------------------------------------------ details
  Future<ProductModel?> loadProduct(int id, {bool force = false}) async {
    if (!force && _cache.containsKey(id)) {
      _refreshProductSilently(id);
      return _cache[id];
    }
    try {
      final p = await _repo.product(id);
      _cache[id] = p;
      notifyListeners();
      return p;
    } on ApiException catch (e) {
      _error = e.message;
      notifyListeners();
      return null;
    }
  }

  Future<void> _refreshProductSilently(int id) async {
    try {
      final p = await _repo.product(id);
      _cache[id] = p;
      _replaceInLists(p);
      notifyListeners();
    } catch (_) {}
  }

  Future<List<ProductModel>> loadSimilar(int id) async {
    if (_similar.containsKey(id)) return _similar[id]!;
    try {
      final list = await _repo.similar(id);
      _similar[id] = list;
      for (final p in list) {
        _cache[p.id] = p;
      }
      notifyListeners();
      return list;
    } on ApiException {
      return const [];
    }
  }

  void _setProducts(List<ProductModel> items) {
    _products = items;
    for (final p in items) {
      _cache[p.id] = p;
    }
  }

  void _replaceInLists(ProductModel p) {
    final i = _products.indexWhere((e) => e.id == p.id);
    if (i != -1) _products[i] = p;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }
}
