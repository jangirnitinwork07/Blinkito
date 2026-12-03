import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/order_model.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/order_provider.dart';
import '../../widgets/address_sheet.dart';
import '../../widgets/app_network_image.dart';
import '../../widgets/bill_summary_card.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/custom_app_bar.dart';
import '../../widgets/order_widgets.dart';

/// Order confirmation + live tracking: 10-minute countdown and status steps
/// (Order Placed -> Packing -> Out for Delivery -> Delivered) pushed over WebSocket.
class OrderTrackingScreen extends StatefulWidget {
  const OrderTrackingScreen({super.key, required this.orderId, this.justPlaced = false});

  final int orderId;
  final bool justPlaced;

  @override
  State<OrderTrackingScreen> createState() => _OrderTrackingScreenState();
}

class _OrderTrackingScreenState extends State<OrderTrackingScreen> with SingleTickerProviderStateMixin {
  late final OrderProvider _orders;
  late final AnimationController _successAnim =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 900));
  Timer? _ticker;
  bool _cancelling = false;

  @override
  void initState() {
    super.initState();
    _orders = context.read<OrderProvider>();
    if (widget.justPlaced) _successAnim.forward();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final token = context.read<AuthProvider>().token;
      if (token != null) _orders.startTracking(widget.orderId, token);
    });
    // Re-render every second for the countdown.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _successAnim.dispose();
    _orders.stopTracking(notify: false);
    super.dispose();
  }

  Future<void> _cancel(OrderModel order) async {
    final ok = await confirmDialog(
      context,
      title: 'Cancel order?',
      message: 'Order ${order.orderNumber} will be cancelled.',
      confirmLabel: 'Cancel order',
      destructive: true,
    );
    if (!ok || !mounted) return;
    setState(() => _cancelling = true);
    final error = await _orders.cancelOrder(order.id);
    if (!mounted) return;
    setState(() => _cancelling = false);
    showSnack(context, error ?? 'Order cancelled', error: error != null);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OrderProvider>();
    final order = provider.orderById(widget.orderId);

    Widget body;
    if (order == null) {
      body = provider.error != null && !provider.isLoading
          ? EmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'Order not found',
              message: provider.error,
              actionLabel: 'Go to My Orders',
              onAction: () => context.go(Routes.orders),
            )
          : const Center(child: CircularProgressIndicator());
    } else {
      body = ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          ResponsiveWrapper(
            maxWidth: 760,
            padding: Responsive.pagePadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (widget.justPlaced) _SuccessHero(animation: _successAnim, order: order),
                _EtaCard(order: order, live: provider.isLive),
                const SizedBox(height: 14),
                if (order.statusStep >= 0)
                  SectionCard(
                    padding: const EdgeInsets.fromLTRB(14, 16, 14, 16),
                    child: OrderStatusStepper(currentStep: order.statusStep),
                  ),
                const SizedBox(height: 14),
                _AddressSection(order: order),
                const SizedBox(height: 14),
                _ItemsSection(order: order),
                const SizedBox(height: 14),
                _PaymentSection(order: order),
                const SizedBox(height: 20),
                if (order.canCancel)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      side: const BorderSide(color: AppColors.error),
                    ),
                    onPressed: _cancelling ? null : () => _cancel(order),
                    icon: const Icon(Icons.close_rounded),
                    label: const Text('Cancel order'),
                  ),
                const SizedBox(height: 10),
                ElevatedButton(onPressed: () => context.go(Routes.home), child: const Text('Continue shopping')),
                TextButton(onPressed: () => context.go(Routes.orders), child: const Text('View all orders')),
              ],
            ),
          ),
        ],
      );
    }

    return CustomerScaffold(
      showCartBar: false,
      mobileAppBar: simpleAppBar(
        context,
        order != null ? 'Order #${order.orderNumber}' : 'Track order',
      ),
      body: body,
    );
  }
}

class _SuccessHero extends StatelessWidget {
  const _SuccessHero({required this.animation, required this.order});
  final Animation<double> animation;
  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    final scale = CurvedAnimation(parent: animation, curve: Curves.elasticOut);
    final fade = CurvedAnimation(parent: animation, curve: const Interval(0.3, 1));
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        children: [
          ScaleTransition(
            scale: scale,
            child: Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.success,
                boxShadow: [
                  BoxShadow(color: AppColors.success.withValues(alpha: 0.35), blurRadius: 24, spreadRadius: 4),
                ],
              ),
              child: const Icon(Icons.check_rounded, color: Colors.white, size: 52),
            ),
          ),
          const SizedBox(height: 12),
          FadeTransition(
            opacity: fade,
            child: Column(
              children: [
                const Text('Order placed successfully!', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(
                  order.isCod
                      ? 'Pay ${Fmt.rupees(order.grandTotal)} in cash or UPI on delivery'
                      : 'Payment of ${Fmt.rupees(order.grandTotal)} received',
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EtaCard extends StatelessWidget {
  const _EtaCard({required this.order, required this.live});
  final OrderModel order;
  final bool live;

  @override
  Widget build(BuildContext context) {
    String title;
    String big;
    String subtitle;
    double? progress;

    if (order.isCancelled) {
      title = 'Order cancelled';
      big = '✕';
      subtitle = 'This order was cancelled';
    } else if (order.isPaymentPending) {
      title = 'Awaiting payment';
      big = '…';
      subtitle = 'Complete the payment to confirm this order';
    } else if (order.isDelivered) {
      title = 'Delivered';
      big = '✓';
      subtitle = order.deliveredAt != null ? 'Delivered at ${Fmt.time(order.deliveredAt!)}' : 'Enjoy your order!';
      progress = 1;
    } else {
      final left = order.timeLeft;
      const total = Duration(minutes: AppConstants.deliveryEtaMinutes);
      title = left == Duration.zero ? 'Arriving any moment' : 'Arriving in';
      big = Fmt.countdown(left);
      subtitle = order.status;
      progress = 1 - left.inSeconds / total.inSeconds;
    }

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: order.isCancelled
            ? const LinearGradient(colors: [Color(0xFF9CA3AF), Color(0xFF6B7280)])
            : AppColors.splashGradient,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: AppShadows.floating,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(title, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w600)),
              const Spacer(),
              if (order.isActive)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20)),
                  child: LiveBadge(live: live),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                big,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 46,
                  fontWeight: FontWeight.w800,
                  height: 1,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              if (order.isActive) ...[
                const SizedBox(width: 8),
                const Padding(
                  padding: EdgeInsets.only(bottom: 6),
                  child: Text('mins', style: TextStyle(color: Colors.white70, fontSize: 14)),
                ),
              ],
              const Spacer(),
              Icon(StatusStyle.of(order.status).icon, color: Colors.white, size: 40),
            ],
          ),
          const SizedBox(height: 8),
          Text(subtitle, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          if (progress != null) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress.clamp(0.0, 1.0),
                minHeight: 6,
                color: Colors.white,
                backgroundColor: Colors.white24,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _AddressSection extends StatelessWidget {
  const _AddressSection({required this.order});
  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    final a = order.deliveryAddress;
    return SectionCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(addressIcon(a.label), color: AppColors.action),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Delivering to ${a.label}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(a.fullAddress, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                if (a.receiverName != null)
                  Text(a.receiverName!, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ItemsSection extends StatelessWidget {
  const _ItemsSection({required this.order});
  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('${order.itemCount} item${order.itemCount == 1 ? '' : 's'} in this order',
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final item in order.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: AppNetworkImage(url: item.imageUrl, borderRadius: AppRadius.sm),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                        Text('${item.unit} × ${item.quantity}',
                            style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                      ],
                    ),
                  ),
                  Text(Fmt.rupees(item.lineTotal), style: const TextStyle(fontWeight: FontWeight.w600)),
                ],
              ),
            ),
          const Padding(padding: EdgeInsets.symmetric(vertical: 8), child: Divider()),
          BillRow(label: 'Items total', value: Fmt.rupees(order.itemTotal)),
          BillRow(
            label: 'Delivery charge',
            value: order.deliveryFee == 0 ? 'FREE' : Fmt.rupees(order.deliveryFee),
            valueColor: order.deliveryFee == 0 ? AppColors.success : null,
          ),
          BillRow(label: 'Handling charge', value: Fmt.rupees(order.handlingCharge)),
          if (order.discount > 0)
            BillRow(
              label: 'Coupon (${order.couponCode ?? ''})',
              value: '- ${Fmt.rupees(order.discount)}',
              valueColor: AppColors.success,
            ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Text('Grand total', style: TextStyle(fontWeight: FontWeight.w800)),
              const Spacer(),
              Text(Fmt.rupees(order.grandTotal), style: const TextStyle(fontWeight: FontWeight.w800)),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaymentSection extends StatelessWidget {
  const _PaymentSection({required this.order});
  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    final paid = order.isPaid;
    return SectionCard(
      child: Row(
        children: [
          Icon(order.isCod ? Icons.payments_rounded : Icons.account_balance_wallet_rounded, color: AppColors.action),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(order.isCod ? 'Cash on Delivery' : 'Paid online via Razorpay',
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('Placed ${Fmt.dateTime(order.createdAt)}',
                    style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: paid ? AppColors.successBg : AppColors.warningBg,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              paid ? 'PAID' : (order.paymentStatus == 'failed' ? 'FAILED' : 'PENDING'),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: paid ? AppColors.success : AppColors.warning,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
