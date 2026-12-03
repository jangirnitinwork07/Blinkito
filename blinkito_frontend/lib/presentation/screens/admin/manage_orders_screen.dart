import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/order_model.dart';
import '../../../providers/admin_provider.dart';
import '../../widgets/admin_shell.dart';
import '../../widgets/admin_widgets.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/order_widgets.dart';

/// All customer orders in real time (WebSocket), with status filter, search and
/// a status dropdown per order (Order Placed -> Packing -> Out for Delivery -> Delivered).
class ManageOrdersScreen extends StatefulWidget {
  const ManageOrdersScreen({super.key});

  @override
  State<ManageOrdersScreen> createState() => _ManageOrdersScreenState();
}

class _ManageOrdersScreenState extends State<ManageOrdersScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  String _query = '';
  late final DateTime _openedAt = DateTime.now();

  static const _filters = <String?>[null, ...AppConstants.orderStatuses, AppConstants.statusCancelled];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final admin = context.read<AdminProvider>();
      admin.clearNewOrders();
      admin.loadOrders(status: admin.orderStatusFilter);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () => setState(() => _query = v.trim().toLowerCase()));
  }

  bool _matches(OrderModel o) {
    if (_query.isEmpty) return true;
    return o.orderNumber.toLowerCase().contains(_query) ||
        (o.customerPhone ?? '').contains(_query) ||
        (o.customerName ?? '').toLowerCase().contains(_query);
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final wide = Responsive.isWide(context);
    final pad = Responsive.value<double>(context, mobile: 12, tablet: 20, desktop: 24);
    final orders = admin.orders.where(_matches).toList();

    // Keep the badge at zero while this screen is open.
    if (admin.newOrdersCount > 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) context.read<AdminProvider>().clearNewOrders();
      });
    }

    final filters = SizedBox(
      height: 40,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          for (final f in _filters)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                showCheckmark: false,
                avatar: f == null
                    ? null
                    : Icon(StatusStyle.of(f).icon,
                        size: 16, color: admin.orderStatusFilter == f ? Colors.white : StatusStyle.of(f).color),
                label: Text(f ?? 'All orders'),
                selected: admin.orderStatusFilter == f,
                labelStyle: TextStyle(
                  color: admin.orderStatusFilter == f ? Colors.white : AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
                onSelected: (_) => admin.loadOrders(status: f),
              ),
            ),
        ],
      ),
    );

    Widget list;
    if (admin.isOrdersLoading && admin.orders.isEmpty) {
      list = const Center(child: Padding(padding: EdgeInsets.all(40), child: CircularProgressIndicator()));
    } else if (orders.isEmpty) {
      list = EmptyState(
        icon: Icons.receipt_long_outlined,
        title: admin.orderStatusFilter == null ? 'No orders yet' : 'No "${admin.orderStatusFilter}" orders',
        message: 'New orders appear here instantly.',
      );
    } else {
      list = Column(
        children: [
          for (final o in orders)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _OrderTile(
                key: ValueKey(o.id),
                order: o,
                wide: wide,
                isNew: o.createdAt.isAfter(_openedAt),
              ),
            ),
        ],
      );
    }

    return AdminShell(
      section: AdminSection.orders,
      title: 'Orders',
      actions: [
        IconButton(
          tooltip: 'Refresh',
          onPressed: () => admin.loadOrders(status: admin.orderStatusFilter),
          icon: const Icon(Icons.refresh_rounded),
        ),
      ],
      child: RefreshIndicator(
        onRefresh: () => admin.loadOrders(status: admin.orderStatusFilter),
        child: ListView(
          padding: EdgeInsets.fromLTRB(pad, pad, pad, 40),
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 10,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: wide ? 320 : double.infinity,
                  child: TextField(
                    controller: _search,
                    onChanged: _onSearch,
                    decoration: const InputDecoration(
                      isDense: true,
                      hintText: 'Search order no., phone or name',
                      prefixIcon: Icon(Icons.search_rounded),
                    ),
                  ),
                ),
                Text('${orders.length} orders', style: const TextStyle(color: AppColors.textSecondary)),
              ],
            ),
            const SizedBox(height: 12),
            filters,
            const SizedBox(height: 14),
            list,
          ],
        ),
      ),
    );
  }
}

class _OrderTile extends StatelessWidget {
  const _OrderTile({super.key, required this.order, required this.wide, required this.isNew});

  final OrderModel order;
  final bool wide;
  final bool isNew;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final header = Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text('#${o.orderNumber}',
                        overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                  ),
                  if (isNew) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(color: AppColors.error, borderRadius: BorderRadius.circular(4)),
                      child: const Text('NEW',
                          style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w800)),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 2),
              Text(
                '${o.customerName ?? 'Customer'} · ${Fmt.maskPhone(o.customerPhone ?? '')}',
                style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
              ),
              Text(
                '${timeAgo(o.createdAt)} · ${Fmt.time(o.createdAt)}',
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        if (wide) ...[
          SizedBox(
            width: 220,
            child: Text(
              '${o.itemCount} items · ${o.itemsPreview}',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          const SizedBox(width: 16),
        ],
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text(Fmt.rupees(o.grandTotal), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 2),
            _PaymentPill(order: o),
          ],
        ),
        if (wide) ...[
          const SizedBox(width: 16),
          OrderStatusDropdown(order: o),
        ],
      ],
    );

    return AnimatedContainer(
      duration: const Duration(milliseconds: 400),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: isNew ? AppColors.primaryLight : AppColors.border, width: isNew ? 1.5 : 1),
        boxShadow: AppShadows.card,
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          shape: const RoundedRectangleBorder(),
          collapsedShape: const RoundedRectangleBorder(),
          title: header,
          subtitle: wide
              ? null
              : Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Row(
                    children: [
                      OrderStatusDropdown(order: o),
                    ],
                  ),
                ),
          children: [_OrderDetails(order: o, wide: wide)],
        ),
      ),
    );
  }
}

class _PaymentPill extends StatelessWidget {
  const _PaymentPill({required this.order});
  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    final paid = order.isPaid;
    final text = '${order.isCod ? 'COD' : 'ONLINE'} · ${paid ? 'PAID' : 'DUE'}';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: paid ? AppColors.successBg : AppColors.warningBg,
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: paid ? AppColors.success : AppColors.warning,
        ),
      ),
    );
  }
}

class _OrderDetails extends StatelessWidget {
  const _OrderDetails({required this.order, required this.wide});
  final OrderModel order;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final o = order;
    final items = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Items', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        for (final i in o.items)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              children: [
                ProductThumb(url: i.imageUrl, size: 36),
                const SizedBox(width: 10),
                Expanded(child: Text('${i.name} (${i.unit})', style: const TextStyle(fontSize: 13))),
                Text('× ${i.quantity}', style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(width: 12),
                SizedBox(
                  width: 70,
                  child: Text(Fmt.rupees(i.lineTotal), textAlign: TextAlign.end, style: const TextStyle(fontSize: 13)),
                ),
              ],
            ),
          ),
      ],
    );

    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('Deliver to', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        Text('${o.deliveryAddress.label}: ${o.deliveryAddress.fullAddress}', style: const TextStyle(fontSize: 13)),
        if (o.deliveryAddress.receiverName != null)
          Text(o.deliveryAddress.receiverName!, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
        const SizedBox(height: 12),
        const Text('Bill', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        _line('Items total', Fmt.rupees(o.itemTotal)),
        _line('Delivery', o.deliveryFee == 0 ? 'FREE' : Fmt.rupees(o.deliveryFee)),
        _line('Handling', Fmt.rupees(o.handlingCharge)),
        if (o.discount > 0) _line('Coupon ${o.couponCode ?? ''}', '- ${Fmt.rupees(o.discount)}'),
        _line('Grand total', Fmt.rupees(o.grandTotal), bold: true),
        if (o.razorpayOrderId != null) ...[
          const SizedBox(height: 6),
          SelectableText('Razorpay: ${o.razorpayOrderId}',
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSecondary)),
        ],
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(),
        const SizedBox(height: 8),
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: items),
              const SizedBox(width: 24),
              Expanded(flex: 2, child: info),
            ],
          )
        else ...[
          items,
          const SizedBox(height: 12),
          info,
        ],
        const SizedBox(height: 8),
        Align(alignment: Alignment.centerRight, child: NextStatusButton(order: o)),
      ],
    );
  }

  Widget _line(String label, String value, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(child: Text(label, style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.w800 : null))),
            Text(value, style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.w800 : FontWeight.w600)),
          ],
        ),
      );
}
