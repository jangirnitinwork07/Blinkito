import 'razorpay_gateway_stub.dart'
    if (dart.library.io) 'razorpay_gateway_mobile.dart'
    if (dart.library.js_interop) 'razorpay_gateway_web.dart' as impl;

/// Outcome of the Razorpay checkout sheet.
class CheckoutResult {
  const CheckoutResult._({
    required this.success,
    this.cancelled = false,
    this.paymentId,
    this.orderId,
    this.signature,
    this.errorMessage,
  });

  factory CheckoutResult.success({
    required String paymentId,
    required String orderId,
    required String signature,
  }) =>
      CheckoutResult._(success: true, paymentId: paymentId, orderId: orderId, signature: signature);

  factory CheckoutResult.failure(String message) => CheckoutResult._(success: false, errorMessage: message);

  factory CheckoutResult.cancelled() =>
      const CheckoutResult._(success: false, cancelled: true, errorMessage: 'Payment cancelled');

  final bool success;
  final bool cancelled;
  final String? paymentId;
  final String? orderId;
  final String? signature;
  final String? errorMessage;
}

/// Platform-neutral Razorpay checkout.
///  - Android / iOS: razorpay_flutter SDK
///  - Web: Razorpay Checkout JS (script tag in web/index.html)
///  - Other platforms: unsupported -> the app uses the simulated payment flow
abstract class RazorpayGateway {
  factory RazorpayGateway() => impl.createGateway();

  bool get isSupported;

  /// [options] = PaymentOrder.toCheckoutOptions()
  Future<CheckoutResult> open(Map<String, dynamic> options);

  void dispose();
}
