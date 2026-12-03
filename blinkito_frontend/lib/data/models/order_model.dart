import '../../core/constants/api_constants.dart';
import 'json_utils.dart';
import 'product_model.dart';
import 'user_model.dart';

class OrderItemModel {
  const OrderItemModel({
    required this.id,
    required this.name,
    required this.unit,
    required this.price,
    required this.mrp,
    required this.quantity,
    required this.lineTotal,
    this.productId,
    this.imageUrl,
  });

  final int id;
  final int? productId;
  final String name;
  final String unit;
  final String? imageUrl;
  final double price;
  final double mrp;
  final int quantity;
  final double lineTotal;

  factory OrderItemModel.fromJson(Map<String, dynamic> j) => OrderItemModel(
        id: toInt(j['id']),
        productId: j['product_id'] == null ? null : toInt(j['product_id']),
        name: j['name'] as String? ?? '',
        unit: j['unit'] as String? ?? '',
        imageUrl: j['image_url'] as String?,
        price: toDouble(j['price']),
        mrp: toDouble(j['mrp']),
        quantity: toInt(j['quantity']),
        lineTotal: toDouble(j['line_total']),
      );
}

class OrderModel {
  const OrderModel({
    required this.id,
    required this.orderNumber,
    required this.status,
    required this.paymentMethod,
    required this.paymentStatus,
    required this.itemTotal,
    required this.deliveryFee,
    required this.handlingCharge,
    required this.discount,
    required this.grandTotal,
    required this.deliveryAddress,
    required this.itemCount,
    required this.items,
    required this.createdAt,
    this.razorpayOrderId,
    this.couponCode,
    this.customerName,
    this.customerPhone,
    this.updatedAt,
    this.placedAt,
    this.deliveredAt,
    this.estimatedDeliveryAt,
  });

  final int id;
  final String orderNumber;
  final String status;
  final String paymentMethod; // COD | RAZORPAY
  final String paymentStatus; // pending | paid | failed
  final String? razorpayOrderId;
  final double itemTotal;
  final double deliveryFee;
  final double handlingCharge;
  final double discount;
  final String? couponCode;
  final double grandTotal;
  final AddressModel deliveryAddress;
  final String? customerName;
  final String? customerPhone;
  final int itemCount;
  final List<OrderItemModel> items;
  final DateTime createdAt;
  final DateTime? updatedAt;
  final DateTime? placedAt;
  final DateTime? deliveredAt;
  final DateTime? estimatedDeliveryAt;

  bool get isCod => paymentMethod == 'COD';
  bool get isPaid => paymentStatus == 'paid';
  bool get isDelivered => status == 'Delivered';
  bool get isCancelled => status == AppConstants.statusCancelled;
  bool get isPaymentPending => status == AppConstants.statusPaymentPending;
  bool get isActive => !isDelivered && !isCancelled && !isPaymentPending;
  bool get canCancel => status == 'Order Placed' || isPaymentPending;

  /// 0..3 position in Order Placed -> Packing -> Out for Delivery -> Delivered (-1 otherwise).
  int get statusStep => AppConstants.orderStatuses.indexOf(status);

  Duration get timeLeft {
    final eta = estimatedDeliveryAt;
    if (eta == null) return Duration.zero;
    final left = eta.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  String get itemsPreview {
    if (items.isEmpty) return '';
    final first = items.take(2).map((i) => i.name).join(', ');
    return items.length > 2 ? '$first +${items.length - 2} more' : first;
  }

  factory OrderModel.fromJson(Map<String, dynamic> j) => OrderModel(
        id: toInt(j['id']),
        orderNumber: j['order_number'] as String? ?? '',
        status: j['status'] as String? ?? '',
        paymentMethod: j['payment_method'] as String? ?? 'COD',
        paymentStatus: j['payment_status'] as String? ?? 'pending',
        razorpayOrderId: j['razorpay_order_id'] as String?,
        itemTotal: toDouble(j['item_total']),
        deliveryFee: toDouble(j['delivery_fee']),
        handlingCharge: toDouble(j['handling_charge']),
        discount: toDouble(j['discount']),
        couponCode: j['coupon_code'] as String?,
        grandTotal: toDouble(j['grand_total']),
        deliveryAddress: j['delivery_address'] is Map<String, dynamic>
            ? AddressModel.fromJson(j['delivery_address'] as Map<String, dynamic>)
            : const AddressModel(line1: '', city: '', pincode: ''),
        customerName: j['customer_name'] as String?,
        customerPhone: j['customer_phone'] as String?,
        itemCount: toInt(j['item_count']),
        items: toList(j['items'], OrderItemModel.fromJson),
        createdAt: toDate(j['created_at']) ?? DateTime.now(),
        updatedAt: toDate(j['updated_at']),
        placedAt: toDate(j['placed_at']),
        deliveredAt: toDate(j['delivered_at']),
        estimatedDeliveryAt: toDate(j['estimated_delivery_at']),
      );
}

class ReorderItem {
  const ReorderItem({
    required this.name,
    required this.quantity,
    required this.available,
    this.product,
    this.productId,
    this.message,
  });

  final ProductModel? product;
  final int? productId;
  final String name;
  final int quantity;
  final bool available;
  final String? message;

  factory ReorderItem.fromJson(Map<String, dynamic> j) => ReorderItem(
        product: j['product'] is Map<String, dynamic>
            ? ProductModel.fromJson(j['product'] as Map<String, dynamic>)
            : null,
        productId: j['product_id'] == null ? null : toInt(j['product_id']),
        name: j['name'] as String? ?? '',
        quantity: toInt(j['quantity'], 1),
        available: j['available'] as bool? ?? false,
        message: j['message'] as String?,
      );
}

class ReorderResponse {
  const ReorderResponse({required this.items, required this.allAvailable});

  final List<ReorderItem> items;
  final bool allAvailable;

  factory ReorderResponse.fromJson(Map<String, dynamic> j) => ReorderResponse(
        items: toList(j['items'], ReorderItem.fromJson),
        allAvailable: j['all_available'] as bool? ?? false,
      );
}
