import 'json_utils.dart';

class QuoteLine {
  const QuoteLine({
    required this.productId,
    required this.name,
    required this.unit,
    required this.price,
    required this.mrp,
    required this.quantity,
    required this.lineTotal,
    this.imageUrl,
  });

  final int productId;
  final String name;
  final String unit;
  final String? imageUrl;
  final double price;
  final double mrp;
  final int quantity;
  final double lineTotal;

  factory QuoteLine.fromJson(Map<String, dynamic> j) => QuoteLine(
        productId: toInt(j['product_id']),
        name: j['name'] as String? ?? '',
        unit: j['unit'] as String? ?? '',
        imageUrl: j['image_url'] as String?,
        price: toDouble(j['price']),
        mrp: toDouble(j['mrp']),
        quantity: toInt(j['quantity']),
        lineTotal: toDouble(j['line_total']),
      );
}

class QuoteProblem {
  const QuoteProblem({required this.productId, required this.reason, this.name, this.availableStock = 0});

  final int productId;
  final String? name;
  final String reason;
  final int availableStock;

  factory QuoteProblem.fromJson(Map<String, dynamic> j) => QuoteProblem(
        productId: toInt(j['product_id']),
        name: j['name'] as String?,
        reason: j['reason'] as String? ?? 'Unavailable',
        availableStock: toInt(j['available_stock']),
      );
}

class BillSummary {
  const BillSummary({
    required this.itemTotal,
    required this.mrpTotal,
    required this.savings,
    required this.deliveryFee,
    required this.handlingCharge,
    required this.discount,
    required this.grandTotal,
    required this.freeDeliveryThreshold,
    required this.amountForFreeDelivery,
    this.couponCode,
    this.couponApplied = false,
    this.couponMessage,
  });

  final double itemTotal;
  final double mrpTotal;
  final double savings; // MRP - selling price
  final double deliveryFee;
  final double handlingCharge;
  final double discount; // coupon
  final String? couponCode;
  final bool couponApplied;
  final String? couponMessage;
  final double freeDeliveryThreshold;
  final double amountForFreeDelivery;
  final double grandTotal;

  bool get isFreeDelivery => deliveryFee == 0 && itemTotal > 0;
  double get totalSavings => savings + discount;

  factory BillSummary.fromJson(Map<String, dynamic> j) => BillSummary(
        itemTotal: toDouble(j['item_total']),
        mrpTotal: toDouble(j['mrp_total']),
        savings: toDouble(j['savings']),
        deliveryFee: toDouble(j['delivery_fee']),
        handlingCharge: toDouble(j['handling_charge']),
        discount: toDouble(j['discount']),
        couponCode: j['coupon_code'] as String?,
        couponApplied: j['coupon_applied'] as bool? ?? false,
        couponMessage: j['coupon_message'] as String?,
        freeDeliveryThreshold: toDouble(j['free_delivery_threshold'], 199),
        amountForFreeDelivery: toDouble(j['amount_for_free_delivery']),
        grandTotal: toDouble(j['grand_total']),
      );
}

class QuoteResponse {
  const QuoteResponse({required this.lines, required this.bill, this.problems = const []});

  final List<QuoteLine> lines;
  final BillSummary bill;
  final List<QuoteProblem> problems;

  bool get hasProblems => problems.isNotEmpty;

  factory QuoteResponse.fromJson(Map<String, dynamic> j) => QuoteResponse(
        lines: toList(j['lines'], QuoteLine.fromJson),
        bill: BillSummary.fromJson(j['bill'] as Map<String, dynamic>),
        problems: toList(j['problems'], QuoteProblem.fromJson),
      );
}

class CouponModel {
  const CouponModel({
    required this.code,
    required this.description,
    required this.flatDiscount,
    required this.minOrder,
  });

  final String code;
  final String description;
  final double flatDiscount;
  final double minOrder;

  factory CouponModel.fromJson(Map<String, dynamic> j) => CouponModel(
        code: j['code'] as String? ?? '',
        description: j['description'] as String? ?? '',
        flatDiscount: toDouble(j['flat_discount']),
        minOrder: toDouble(j['min_order']),
      );
}
