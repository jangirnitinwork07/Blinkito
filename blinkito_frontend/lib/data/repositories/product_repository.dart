import '../../core/constants/api_constants.dart';
import '../../core/network/api_client.dart';
import '../models/bill_model.dart';
import '../models/product_model.dart';

class ProductRepository {
  ProductRepository(this._api);
  final ApiClient _api;

  Future<List<CategoryModel>> categories() async {
    final data = await _api.get(ApiConstants.categories) as List;
    return data.map((e) => CategoryModel.fromJson(e as Map<String, dynamic>)).toList();
  }

  /// sort: relevance | price_asc | price_desc | discount | newest
  Future<ProductPage> products({
    String? search,
    int? categoryId,
    String sort = 'relevance',
    int skip = 0,
    int limit = 50,
  }) async {
    final data = await _api.get(ApiConstants.products, query: {
      'search': search,
      'category_id': categoryId,
      'sort': sort,
      'skip': skip,
      'limit': limit,
    });
    return ProductPage.fromJson(data as Map<String, dynamic>);
  }

  Future<ProductModel> product(int id) async =>
      ProductModel.fromJson(await _api.get('${ApiConstants.products}/$id') as Map<String, dynamic>);

  Future<List<ProductModel>> similar(int id, {int limit = 10}) async {
    final data = await _api.get('${ApiConstants.products}/$id/similar', query: {'limit': limit}) as List;
    return data.map((e) => ProductModel.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<BannerModel>> banners() async {
    final data = await _api.get(ApiConstants.banners) as List;
    return data.map((e) => BannerModel.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<CouponModel>> coupons() async {
    final data = await _api.get(ApiConstants.coupons) as List;
    return data.map((e) => CouponModel.fromJson(e as Map<String, dynamic>)).toList();
  }
}
