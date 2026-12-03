import 'razorpay_gateway.dart';

RazorpayGateway createGateway() => _UnsupportedGateway();

class _UnsupportedGateway implements RazorpayGateway {
  @override
  bool get isSupported => false;

  @override
  Future<CheckoutResult> open(Map<String, dynamic> options) async =>
      CheckoutResult.failure('Razorpay checkout is not available on this platform');

  @override
  void dispose() {}
}
