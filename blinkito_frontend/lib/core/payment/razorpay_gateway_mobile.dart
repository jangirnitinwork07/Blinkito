import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:razorpay_flutter/razorpay_flutter.dart';

import 'razorpay_gateway.dart';

RazorpayGateway createGateway() => _MobileGateway();

class _MobileGateway implements RazorpayGateway {
  Razorpay? _razorpay;
  Completer<CheckoutResult>? _pending;

  @override
  bool get isSupported =>
      defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Future<CheckoutResult> open(Map<String, dynamic> options) {
    if (!isSupported) {
      return Future.value(CheckoutResult.failure('Razorpay checkout is not supported on this device'));
    }
    _razorpay ??= Razorpay()
      ..on(Razorpay.EVENT_PAYMENT_SUCCESS, _onSuccess)
      ..on(Razorpay.EVENT_PAYMENT_ERROR, _onError)
      ..on(Razorpay.EVENT_EXTERNAL_WALLET, _onExternalWallet);

    _pending = Completer<CheckoutResult>();
    try {
      _razorpay!.open(options);
    } catch (e) {
      _complete(CheckoutResult.failure('Could not open Razorpay: $e'));
    }
    return _pending!.future;
  }

  void _onSuccess(PaymentSuccessResponse r) => _complete(CheckoutResult.success(
        paymentId: r.paymentId ?? '',
        orderId: r.orderId ?? '',
        signature: r.signature ?? '',
      ));

  void _onError(PaymentFailureResponse r) {
    // code 2 = user closed the sheet (Razorpay.PAYMENT_CANCELLED)
    if (r.code == 2) {
      _complete(CheckoutResult.cancelled());
    } else {
      _complete(CheckoutResult.failure(r.message ?? 'Payment failed'));
    }
  }

  void _onExternalWallet(ExternalWalletResponse r) => _complete(
        CheckoutResult.failure('${r.walletName ?? 'External wallet'} is not supported, please use UPI or card'),
      );

  void _complete(CheckoutResult result) {
    final p = _pending;
    if (p != null && !p.isCompleted) p.complete(result);
  }

  @override
  void dispose() {
    _razorpay?.clear();
    _razorpay = null;
    _complete(CheckoutResult.cancelled());
  }
}
