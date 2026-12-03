import '../../core/constants/api_constants.dart';
import '../../core/network/api_client.dart';
import '../models/bill_model.dart';
import '../models/cart_item_model.dart';
import '../models/order_model.dart';
import '../models/payment_model.dart';
import '../models/user_model.dart';

class OrderRepository {
  OrderRepository(this._api);
  final ApiClient _api;

  /// Server-side bill for the cart (no login needed).
  Future<QuoteResponse> quote(List<CartItemModel> items, {String? couponCode}) async {
    final data = await _api.post(ApiConstants.quote, data: {
      'items': items.map((e) => e.toRequest()).toList(),
      if (couponCode != null && couponCode.isNotEmpty) 'coupon_code': couponCode,
    });
    return QuoteResponse.fromJson(data as Map<String, dynamic>);
  }

  /// paymentMethod: "COD" | "RAZORPAY"
  Future<OrderModel> placeOrder({
    required List<CartItemModel> items,
    required String paymentMethod,
    int? addressId,
    AddressModel? inlineAddress,
    String? couponCode,
  }) async {
    final data = await _api.post(ApiConstants.orders, data: {
      'items': items.map((e) => e.toRequest()).toList(),
      'payment_method': paymentMethod,
      if (addressId != null) 'address_id': addressId,
      if (addressId == null && inlineAddress != null)
        'address': inlineAddress.toRequest(includeDefault: false),
      if (couponCode != null && couponCode.isNotEmpty) 'coupon_code': couponCode,
    });
    return OrderModel.fromJson(data as Map<String, dynamic>);
  }

  Future<List<OrderModel>> myOrders({int skip = 0, int limit = 20}) async {
    final data = await _api.get(ApiConstants.myOrders, query: {'skip': skip, 'limit': limit}) as List;
    return data.map((e) => OrderModel.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<OrderModel> order(int id) async =>
      OrderModel.fromJson(await _api.get('${ApiConstants.orders}/$id') as Map<String, dynamic>);

  Future<OrderModel> cancel(int id) async => OrderModel.fromJson(
      await _api.post('${ApiConstants.orders}/$id/cancel') as Map<String, dynamic>);

  Future<ReorderResponse> reorder(int id) async => ReorderResponse.fromJson(
      await _api.post('${ApiConstants.orders}/$id/reorder') as Map<String, dynamic>);

  /// Path for LiveSocket (live tracking).
  String trackingSocketPath(int orderId) => '${ApiConstants.orders}/$orderId/ws';

  // ---- payment
  Future<PaymentConfig> paymentConfig() async =>
      PaymentConfig.fromJson(await _api.get(ApiConstants.paymentConfig) as Map<String, dynamic>);

  Future<PaymentOrder> createPaymentOrder(int orderId) async => PaymentOrder.fromJson(
      await _api.post(ApiConstants.paymentCreateOrder, data: {'order_id': orderId}) as Map<String, dynamic>);

  Future<PaymentResult> verifyPayment({
    required int orderId,
    required String razorpayOrderId,
    required String razorpayPaymentId,
    required String razorpaySignature,
  }) async {
    final data = await _api.post(ApiConstants.paymentVerify, data: {
      'order_id': orderId,
      'razorpay_order_id': razorpayOrderId,
      'razorpay_payment_id': razorpayPaymentId,
      'razorpay_signature': razorpaySignature,
    });
    return PaymentResult.fromJson(data as Map<String, dynamic>);
  }

  Future<PaymentResult> simulatePayment(int orderId, {bool success = true}) async {
    final data = await _api.post(ApiConstants.paymentSimulate, data: {'order_id': orderId, 'success': success});
    return PaymentResult.fromJson(data as Map<String, dynamic>);
  }
}
