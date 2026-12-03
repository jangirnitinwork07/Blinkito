import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/order_model.dart';
import '../../../data/models/product_model.dart';
import '../../../providers/cart_provider.dart';
import '../../../providers/order_provider.dart';
import '../../widgets/app_network_image.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/custom_app_bar.dart';
import '../../widgets/floating_cart_bar.dart';
import '../../widgets/order_widgets.dart';

class MyOrdersScreen extends StatefulWidget {
  const MyOrdersScreen({super.key});

  @override
  State<MyOrdersScreen> createState() => _MyOrdersScreenState();
}

class _MyOrdersScreenState extends State<MyOrdersScreen> {
  int? _reorderingId;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<OrderProvider>().loadMyOrders(force: true));
  }

  Future<void> _reorder(OrderModel order) async {
    setState(() => _reorderingId = order.id);
    final orders = context.read<OrderProvider>();
    final cart = context.read<CartProvider>();
    final result = await orders.reorder(order.id);
    if (!mounted) return;
    setState(() => _reorderingId = null);
    if (result == null) {
      showSnack(context, orders.error ?? 'Could not reorder', error: true);
      return;
    }
    final lines = <({ProductModel product, int quantity})>[
      for (final i in result.items)
        if (i.available && i.product != null) (product: i.product!, quantity: i.quantity),
    ];
    if (lines.isEmpty) {
      showSnack(context, 'Sorry, these items are currently unavailable', error: true);
      return;
    }
    cart.addAll(lines);
    final missing = result.items.length - lines.length;
    showSnack(
      context,
      'Added ${lines.length} item${lines.length == 1 ? '' : 's'} to cart'
      '${missing > 0 ? ' · $missing unavailable' : ''}',
    );
    context.push(Routes.cart);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<OrderProvider>();
    final orders = provider.orders.where((o) => !o.isPaymentPending).toList();

    Widget body;
    if (provider.isLoading && orders.isEmpty) {
      body = const Center(child: CircularProgressIndicator());
    } else if (provider.error != null && orders.isEmpty) {
      body = ErrorRetry(message: provider.error!, onRetry: () => provider.loadMyOrders(force: true));
    } else if (orders.isEmpty) {
      body = EmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'No orders yet',
        message: 'Your orders will show up here.',
        actionLabel: 'Start shopping',
        onAction: () => context.go(Routes.home),
      );
    } else {
      body = RefreshIndicator(
        onRefresh: () => provider.loadMyOrders(force: true),
        child: ListView.separated(
          padding: const EdgeInsets.only(top: 12, bottom: kFloatingCartBarSpace + 16),
          itemCount: orders.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, i) => ResponsiveWrapper(
            maxWidth: 860,
            padding: Responsive.pagePadding(context),
            child: _OrderCard(
              order: orders[i],
              reordering: _reorderingId == orders[i].id,
              onReorder: () => _reorder(orders[i]),
            ),
          ),
        ),
      );
    }

    return CustomerScaffold(
      tab: CustomerTab.orders,
      mobileAppBar: AppBar(title: const Text('My Orders'), automaticallyImplyLeading: false),
      body: body,
    );
  }
}

class _OrderCard extends StatelessWidget {
  const _OrderCard({required this.order, required this.reordering, required this.onReorder});

  final OrderModel order;
  final bool reordering;
  final VoidCallback onReorder;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () => context.push(Routes.order(order.id)),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: order.isActive ? AppColors.primaryLight : AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StatusChip(status: order.status),
                  const Spacer(),
                  Text(Fmt.dateTime(order.createdAt),
                      style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  for (final item in order.items.take(4))
                    Container(
                      width: 46,
                      height: 46,
                      margin: const EdgeInsets.only(right: 6),
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.border),
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: AppNetworkImage(url: item.imageUrl, borderRadius: AppRadius.sm - 2),
                    ),
                  if (order.items.length > 4)
                    Container(
                      width: 46,
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppColors.lilac,
                        borderRadius: BorderRadius.circular(AppRadius.sm),
                      ),
                      child: Text('+${order.items.length - 4}',
                          style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.action)),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text(order.itemsPreview, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 2),
              Text(
                '#${order.orderNumber} · ${order.isCod ? 'Cash on Delivery' : 'Paid online'}',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const Padding(padding: EdgeInsets.symmetric(vertical: 10), child: Divider()),
              Row(
                children: [
                  Text(Fmt.rupees(order.grandTotal), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const Spacer(),
                  if (order.isActive) ...[
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(minimumSize: const Size(0, 38)),
                      onPressed: () => context.push(Routes.order(order.id)),
                      child: const Text('Track'),
                    ),
                    const SizedBox(width: 8),
                  ],
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(minimumSize: const Size(0, 38)),
                    onPressed: reordering ? null : onReorder,
                    icon: reordering
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.replay_rounded, size: 18),
                    label: const Text('Reorder'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
