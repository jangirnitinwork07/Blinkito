import 'json_utils.dart';
import 'order_model.dart';

class PaymentConfig {
  const PaymentConfig({required this.razorpayEnabled, required this.simulationEnabled, this.keyId});

  final bool razorpayEnabled;
  final bool simulationEnabled;
  final String? keyId;

  factory PaymentConfig.fromJson(Map<String, dynamic> j) => PaymentConfig(
        razorpayEnabled: j['razorpay_enabled'] as bool? ?? false,
        simulationEnabled: j['simulation_enabled'] as bool? ?? false,
        keyId: j['key_id'] as String?,
      );
}

/// Response of POST /payment/create-order: everything Razorpay checkout needs.
class PaymentOrder {
  const PaymentOrder({
    required this.orderId,
    required this.orderNumber,
    required this.razorpayOrderId,
    required this.amountPaise,
    required this.currency,
    required this.name,
    required this.description,
    required this.prefill,
    required this.simulated,
    this.keyId,
  });

  final int orderId;
  final String orderNumber;
  final String razorpayOrderId;
  final String? keyId;
  final int amountPaise;
  final String currency;
  final String name;
  final String description;
  final Map<String, dynamic> prefill;
  final bool simulated;

  factory PaymentOrder.fromJson(Map<String, dynamic> j) => PaymentOrder(
        orderId: toInt(j['order_id']),
        orderNumber: j['order_number'] as String? ?? '',
        razorpayOrderId: j['razorpay_order_id'] as String? ?? '',
        keyId: j['key_id'] as String?,
        amountPaise: toInt(j['amount']),
        currency: j['currency'] as String? ?? 'INR',
        name: j['name'] as String? ?? 'Blinkito',
        description: j['description'] as String? ?? '',
        prefill: (j['prefill'] as Map?)?.cast<String, dynamic>() ?? const {},
        simulated: j['simulated'] as bool? ?? false,
      );

  /// Options map for razorpay_flutter's `open()`.
  Map<String, dynamic> toCheckoutOptions() => {
        'key': keyId,
        'amount': amountPaise,
        'currency': currency,
        'name': name,
        'description': description,
        'order_id': razorpayOrderId,
        'prefill': prefill,
        'theme': {'color': '#7C3AED'},
        'retry': {'enabled': true, 'max_count': 2},
        'timeout': 300,
      };
}

class PaymentResult {
  const PaymentResult({required this.success, required this.message, required this.order});

  final bool success;
  final String message;
  final OrderModel order;

  factory PaymentResult.fromJson(Map<String, dynamic> j) => PaymentResult(
        success: j['success'] as bool? ?? false,
        message: j['message'] as String? ?? '',
        order: OrderModel.fromJson(j['order'] as Map<String, dynamic>),
      );
}
