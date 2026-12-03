import '../../core/constants/api_constants.dart';
import '../../core/network/api_client.dart';
import '../models/dashboard_model.dart';
import '../models/order_model.dart';
import '../models/product_model.dart';

class AdminRepository {
  AdminRepository(this._api);
  final ApiClient _api;

  Future<DashboardStats> stats() async =>
      DashboardStats.fromJson(await _api.get(ApiConstants.adminStats) as Map<String, dynamic>);

  // ---- products
  Future<List<ProductModel>> products({String? search, int? categoryId, bool lowStockOnly = false}) async {
    final data = await _api.get(ApiConstants.adminProducts, query: {
      'search': search,
      'category_id': categoryId,
      if (lowStockOnly) 'low_stock_only': true,
    }) as List;
    return data.map((e) => ProductModel.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<ProductModel> createProduct(ProductModel p) async => ProductModel.fromJson(
      await _api.post(ApiConstants.adminProducts, data: p.toRequest()) as Map<String, dynamic>);

  Future<ProductModel> updateProduct(int id, Map<String, dynamic> changes) async => ProductModel.fromJson(
      await _api.put('${ApiConstants.adminProducts}/$id', data: changes) as Map<String, dynamic>);

  Future<ProductModel> toggleProduct(int id) async => ProductModel.fromJson(
      await _api.patch('${ApiConstants.adminProducts}/$id/toggle') as Map<String, dynamic>);

  Future<ProductModel> updateStock(int id, int stock) async => ProductModel.fromJson(
      await _api.patch('${ApiConstants.adminProducts}/$id/stock', data: {'stock': stock}) as Map<String, dynamic>);

  Future<void> deleteProduct(int id) => _api.delete('${ApiConstants.adminProducts}/$id');

  // ---- categories
  Future<List<CategoryModel>> categories() async {
    final data = await _api.get(ApiConstants.adminCategories) as List;
    return data.map((e) => CategoryModel.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<CategoryModel> createCategory(CategoryModel c) async => CategoryModel.fromJson(
      await _api.post(ApiConstants.adminCategories, data: c.toRequest()) as Map<String, dynamic>);

  Future<CategoryModel> updateCategory(int id, Map<String, dynamic> changes) async => CategoryModel.fromJson(
      await _api.put('${ApiConstants.adminCategories}/$id', data: changes) as Map<String, dynamic>);

  Future<void> deleteCategory(int id) => _api.delete('${ApiConstants.adminCategories}/$id');

  // ---- orders
  Future<List<OrderModel>> orders({String? status, String? search, int limit = 100}) async {
    final data = await _api.get(ApiConstants.adminOrders, query: {
      'status': status,
      'search': search,
      'limit': limit,
    }) as List;
    return data.map((e) => OrderModel.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<OrderModel> updateOrderStatus(int id, String status) async => OrderModel.fromJson(
      await _api.patch('${ApiConstants.adminOrders}/$id/status', data: {'status': status}) as Map<String, dynamic>);
}
