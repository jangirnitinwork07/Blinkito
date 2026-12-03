import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/network/api_client.dart';
import '../../../core/payment/razorpay_gateway.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/order_model.dart';
import '../../../data/models/payment_model.dart';
import '../../../providers/address_provider.dart';
import '../../../providers/cart_provider.dart';
import '../../../providers/order_provider.dart';
import '../../widgets/address_sheet.dart';
import '../../widgets/bill_summary_card.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/custom_app_bar.dart';

/// Payment options: Razorpay (UPI / cards / netbanking) or Cash on Delivery.
///
/// Online flow: POST /orders (Payment Pending) -> POST /payment/create-order
/// -> Razorpay checkout (native SDK on Android/iOS, checkout.js on web)
/// -> POST /payment/verify -> tracking screen.
/// Without Razorpay keys (or on desktop) a simulated checkout dialog is used instead.
class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  static const _online = 'RAZORPAY';
  static const _cod = 'COD';

  String _method = _online;
  bool _busy = false;
  String _busyLabel = '';
  late final RazorpayGateway _gateway = RazorpayGateway();

  // Re-use the unpaid order if the user retries payment with the same cart.
  OrderModel? _pendingOrder;
  String? _pendingSignature;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<CartProvider>().refreshQuote();
      context.read<OrderProvider>().loadPaymentConfig();
      context.read<AddressProvider>().load();
    });
  }

  @override
  void dispose() {
    _gateway.dispose();
    super.dispose();
  }

  String _signature(CartProvider cart, int? addressId) =>
      '${cart.items.map((i) => '${i.productId}x${i.quantity}').join(',')}|${cart.couponCode}|$addressId';

  void _setBusy(bool busy, [String label = '']) {
    if (!mounted) return;
    setState(() {
      _busy = busy;
      _busyLabel = label;
    });
  }

  Future<void> _pay() async {
    final cart = context.read<CartProvider>();
    final orders = context.read<OrderProvider>();
    final address = context.read<AddressProvider>().selected;

    if (address == null) {
      await showAddressForm(context);
      return;
    }
    if (cart.bill == null || cart.hasProblems) {
      showSnack(context, 'Please review your cart before paying', error: true);
      return;
    }

    try {
      final signature = _signature(cart, address.id);
      final couponCode = (cart.bill?.couponApplied ?? false) ? cart.couponCode : null;

      // 1. Create (or reuse) the order
      OrderModel order;
      if (_method == _online && _pendingOrder != null && _pendingSignature == signature) {
        order = _pendingOrder!;
      } else {
        _setBusy(true, 'Placing your order...');
        order = await orders.placeOrder(
          items: cart.items,
          paymentMethod: _method,
          addressId: address.id,
          couponCode: couponCode,
        );
      }

      if (_method == _cod) {
        _finish(order);
        return;
      }
      _pendingOrder = order;
      _pendingSignature = signature;

      // 2. Razorpay order
      _setBusy(true, 'Connecting to Razorpay...');
      final payment = await orders.createPaymentOrder(order.id);

      // 3. Checkout (real or simulated)
      PaymentResult result;
      if (payment.simulated || !_gateway.isSupported) {
        final config = orders.paymentConfig;
        if (!payment.simulated && !(config?.simulationEnabled ?? false)) {
          _setBusy(false);
          if (mounted) {
            showSnack(context, 'Online payment is not supported on this device. Please choose Cash on Delivery.',
                error: true);
          }
          return;
        }
        _setBusy(false);
        if (!mounted) return;
        final success = await _showSimulatedCheckout(payment);
        if (success == null) {
          if (mounted) showSnack(context, 'Payment cancelled. Your order is saved, tap Pay to retry.');
          return;
        }
        _setBusy(true, 'Confirming payment...');
        result = await orders.simulatePayment(order.id, success: success);
      } else {
        _setBusy(false);
        final checkout = await _gateway.open(payment.toCheckoutOptions());
        if (checkout.cancelled) {
          if (mounted) showSnack(context, 'Payment cancelled. Your order is saved, tap Pay to retry.');
          return;
        }
        if (!checkout.success) {
          if (mounted) showSnack(context, checkout.errorMessage ?? 'Payment failed', error: true);
          return;
        }
        _setBusy(true, 'Verifying payment...');
        result = await orders.verifyPayment(
          orderId: order.id,
          razorpayOrderId: (checkout.orderId?.isNotEmpty ?? false) ? checkout.orderId! : payment.razorpayOrderId,
          razorpayPaymentId: checkout.paymentId ?? '',
          razorpaySignature: checkout.signature ?? '',
        );
      }

      if (result.success) {
        _finish(result.order);
      } else if (mounted) {
        showSnack(context, result.message, error: true);
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.isConflict) {
        // Stock changed since the cart was priced
        await cart.refreshQuote();
        if (!mounted) return;
        showSnack(context, e.message, error: true);
        context.canPop() ? context.pop() : context.go(Routes.cart);
      } else {
        showSnack(context, e.message, error: true);
      }
    } finally {
      _setBusy(false);
    }
  }

  void _finish(OrderModel order) {
    _pendingOrder = null;
    context.read<CartProvider>().clear();
    if (mounted) context.go(Routes.order(order.id, justPlaced: true));
  }

  /// Razorpay-styled dialog used when real checkout is unavailable (no keys / desktop).
  Future<bool?> _showSimulatedCheckout(PaymentOrder payment) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        titlePadding: EdgeInsets.zero,
        title: Container(
          padding: const EdgeInsets.all(18),
          decoration: const BoxDecoration(
            gradient: AppColors.splashGradient,
            borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
          ),
          child: Row(
            children: [
              const Icon(Icons.bolt_rounded, color: Colors.white),
              const SizedBox(width: 8),
              const Expanded(
                child: Text('Blinkito · Razorpay', style: TextStyle(color: Colors.white, fontSize: 16)),
              ),
              Text(
                Fmt.rupees(payment.amountPaise / 100),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 18),
              ),
            ],
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: AppColors.warningBg, borderRadius: BorderRadius.circular(AppRadius.sm)),
              child: const Text(
                'TEST MODE · simulated payment. Add Razorpay test keys to the backend .env '
                'to use the real checkout.',
                style: TextStyle(fontSize: 12.5),
              ),
            ),
            const SizedBox(height: 14),
            Text('Order ${payment.orderNumber}', style: const TextStyle(fontWeight: FontWeight.w600)),
            Text('Razorpay order: ${payment.razorpayOrderId}',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.error,
              side: const BorderSide(color: AppColors.error),
            ),
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Fail'),
          ),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Pay now')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final config = context.watch<OrderProvider>().paymentConfig;
    final bill = cart.bill;

    if (cart.isEmpty) {
      return CustomerScaffold(
        showCartBar: false,
        mobileAppBar: simpleAppBar(context, 'Payment'),
        body: EmptyState(
          icon: Icons.shopping_cart_outlined,
          title: 'Your cart is empty',
          actionLabel: 'Start shopping',
          onAction: () => context.go(Routes.home),
        ),
      );
    }

    final total = bill?.grandTotal ?? cart.localItemTotal;
    final testMode = config != null && !config.razorpayEnabled;

    return Stack(
      children: [
        CustomerScaffold(
          showCartBar: false,
          mobileAppBar: simpleAppBar(context, 'Payment'),
          bottomBar: _PayBar(
            total: total,
            label: _method == _cod ? 'Place Order' : 'Pay ${Fmt.rupees(total)}',
            enabled: !_busy && bill != null && !cart.isQuoting,
            onPressed: _pay,
          ),
          body: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: ResponsiveWrapper(
              maxWidth: 760,
              padding: Responsive.pagePadding(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const _DeliverTo(),
                  const SectionHeader(title: 'Choose payment method'),
                  _MethodTile(
                    selected: _method == _online,
                    icon: Icons.account_balance_wallet_rounded,
                    title: 'Pay Online via Razorpay',
                    subtitle: 'UPI · Credit/Debit Cards · Netbanking · Wallets',
                    badges: const ['UPI', 'VISA', 'RuPay', 'Mastercard'],
                    note: testMode ? 'Test mode: payments are simulated' : null,
                    onTap: () => setState(() => _method = _online),
                  ),
                  const SizedBox(height: 10),
                  _MethodTile(
                    selected: _method == _cod,
                    icon: Icons.payments_rounded,
                    title: 'Cash on Delivery',
                    subtitle: 'Pay with cash or UPI when your order arrives',
                    onTap: () => setState(() => _method = _cod),
                  ),
                  const SizedBox(height: 16),
                  if (bill != null)
                    BillSummaryCard(bill: bill, loading: cart.isQuoting)
                  else
                    const SectionCard(child: SizedBox(height: 120, child: Center(child: CircularProgressIndicator()))),
                  const SizedBox(height: 14),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.verified_user_rounded, size: 16, color: AppColors.success),
                      SizedBox(width: 6),
                      Text('100% secure payments powered by Razorpay',
                          style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_busy)
          Positioned.fill(
            child: ColoredBox(
              color: Colors.black.withValues(alpha: 0.35),
              child: Center(
                child: Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 22),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircularProgressIndicator(),
                        const SizedBox(height: 14),
                        Text(_busyLabel, style: const TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _DeliverTo extends StatelessWidget {
  const _DeliverTo();

  @override
  Widget build(BuildContext context) {
    final selected = context.watch<AddressProvider>().selected;
    return SectionCard(
      child: Row(
        children: [
          Icon(selected != null ? addressIcon(selected.label) : Icons.location_off_outlined, color: AppColors.action),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  selected == null ? 'Add a delivery address' : 'Delivering to ${selected.label}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (selected != null)
                  Text(selected.fullAddress,
                      style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
              ],
            ),
          ),
          TextButton(
            onPressed: () => selected == null ? showAddressForm(context) : showAddressPicker(context),
            child: Text(selected == null ? 'Add' : 'Change'),
          ),
        ],
      ),
    );
  }
}

class _MethodTile extends StatelessWidget {
  const _MethodTile({
    required this.selected,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.badges = const [],
    this.note,
  });

  final bool selected;
  final IconData icon;
  final String title;
  final String subtitle;
  final List<String> badges;
  final String? note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: selected ? AppColors.lilac : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: selected ? AppColors.primary : AppColors.border, width: selected ? 1.6 : 1),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: selected ? AppColors.primary : AppColors.lilac,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(icon, color: selected ? Colors.white : AppColors.action),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                  if (badges.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final b in badges)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.surface,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Text(b, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                          ),
                      ],
                    ),
                  ],
                  if (note != null) ...[
                    const SizedBox(height: 6),
                    Text(note!, style: const TextStyle(fontSize: 11.5, color: AppColors.warning, fontWeight: FontWeight.w600)),
                  ],
                ],
              ),
            ),
            Icon(
              selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
              color: selected ? AppColors.primary : AppColors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class _PayBar extends StatelessWidget {
  const _PayBar({required this.total, required this.label, required this.enabled, required this.onPressed});

  final double total;
  final String label;
  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 12, offset: const Offset(0, -2))],
      ),
      child: SafeArea(
        top: false,
        child: ResponsiveWrapper(
          maxWidth: 760,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(Fmt.rupees(total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  const Text('TO PAY', style: TextStyle(fontSize: 11, color: AppColors.textSecondary, letterSpacing: 1)),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: ElevatedButton(
                  onPressed: enabled ? onPressed : null,
                  child: Text(label),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
