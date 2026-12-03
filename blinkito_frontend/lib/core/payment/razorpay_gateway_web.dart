import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'razorpay_gateway.dart';

RazorpayGateway createGateway() => _WebGateway();

/// Binding for `new Razorpay(options)` from https://checkout.razorpay.com/v1/checkout.js
@JS('Razorpay')
extension type _RazorpayJs._(JSObject _) implements JSObject {
  external _RazorpayJs(JSObject options);
  external void open();
  external void on(String event, JSFunction handler);
}

class _WebGateway implements RazorpayGateway {
  @override
  bool get isSupported => globalContext.has('Razorpay');

  @override
  Future<CheckoutResult> open(Map<String, dynamic> options) {
    if (!isSupported) {
      return Future.value(CheckoutResult.failure('Razorpay script not loaded (check web/index.html)'));
    }
    final completer = Completer<CheckoutResult>();
    void complete(CheckoutResult r) {
      if (!completer.isCompleted) completer.complete(r);
    }

    final opts = options.jsify() as JSObject;
    opts['handler'] = ((JSObject resp) {
      complete(CheckoutResult.success(
        paymentId: _str(resp, 'razorpay_payment_id'),
        orderId: _str(resp, 'razorpay_order_id'),
        signature: _str(resp, 'razorpay_signature'),
      ));
    }).toJS;

    final modal = JSObject();
    modal['ondismiss'] = (() => complete(CheckoutResult.cancelled())).toJS;
    opts['modal'] = modal;

    try {
      final rzp = _RazorpayJs(opts);
      rzp.on(
        'payment.failed',
        ((JSObject resp) {
          final error = resp.getProperty<JSObject?>('error'.toJS);
          final message = error?.getProperty<JSString?>('description'.toJS)?.toDart;
          complete(CheckoutResult.failure(message ?? 'Payment failed'));
        }).toJS,
      );
      rzp.open();
    } catch (e) {
      complete(CheckoutResult.failure('Could not open Razorpay: $e'));
    }
    return completer.future;
  }

  static String _str(JSObject o, String key) => o.getProperty<JSString?>(key.toJS)?.toDart ?? '';

  @override
  void dispose() {}
}
