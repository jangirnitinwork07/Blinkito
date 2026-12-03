import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../data/models/order_model.dart';
import '../../data/models/product_model.dart';
import '../../providers/admin_provider.dart';
import 'app_network_image.dart';
import 'common_widgets.dart';
import 'order_widgets.dart';

/// KPI tile for the dashboard.
class StatCard extends StatelessWidget {
  const StatCard({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
    required this.background,
    this.caption,
    this.onTap,
  });

  final String label;
  final String value;
  final IconData icon;
  final Color color;
  final Color background;
  final String? caption;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: AppColors.border),
            boxShadow: AppShadows.card,
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: background, borderRadius: BorderRadius.circular(AppRadius.md)),
                child: Icon(icon, color: color, size: 26),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(label, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                    ),
                    if (caption != null)
                      Text(caption!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dropdown to move an order through Order Placed -> Packing -> Out for Delivery -> Delivered.
class OrderStatusDropdown extends StatelessWidget {
  const OrderStatusDropdown({super.key, required this.order});
  final OrderModel order;

  static const _all = [...AppConstants.orderStatuses, AppConstants.statusCancelled];

  Future<void> _change(BuildContext context, String? status) async {
    if (status == null || status == order.status) return;
    if (status == AppConstants.statusCancelled) {
      final ok = await confirmDialog(
        context,
        title: 'Cancel order #${order.orderNumber}?',
        message: 'Stock will be returned to inventory.',
        confirmLabel: 'Cancel order',
        destructive: true,
      );
      if (!ok || !context.mounted) return;
    }
    final error = await context.read<AdminProvider>().updateOrderStatus(order.id, status);
    if (!context.mounted) return;
    showSnack(context, error ?? 'Order #${order.orderNumber} → $status', error: error != null);
  }

  @override
  Widget build(BuildContext context) {
    final updating = context.select<AdminProvider, bool>((a) => a.isUpdatingOrder(order.id));
    final locked = order.isDelivered || order.isCancelled;
    final style = StatusStyle.of(order.status);

    if (updating) {
      return const SizedBox(
        width: 170,
        height: 40,
        child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
      );
    }

    return Container(
      height: 40,
      padding: const EdgeInsets.only(left: 10, right: 4),
      decoration: BoxDecoration(
        color: style.background,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        border: Border.all(color: style.color.withValues(alpha: 0.4)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: _all.contains(order.status) ? order.status : null,
          isDense: true,
          borderRadius: BorderRadius.circular(AppRadius.md),
          icon: Icon(Icons.expand_more_rounded, color: locked ? Colors.transparent : style.color),
          onChanged: locked ? null : (v) => _change(context, v),
          selectedItemBuilder: (_) => [
            for (final s in _all)
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(StatusStyle.of(s).icon, size: 16, color: StatusStyle.of(s).color),
                  const SizedBox(width: 6),
                  Text(
                    s,
                    style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13, color: StatusStyle.of(s).color),
                  ),
                ],
              ),
          ],
          items: [
            for (final s in _all)
              DropdownMenuItem(
                value: s,
                // Moving backwards is allowed (fix mistakes); cancelling is confirmed.
                child: Row(
                  children: [
                    Icon(StatusStyle.of(s).icon, size: 18, color: StatusStyle.of(s).color),
                    const SizedBox(width: 8),
                    Text(s),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// One-tap button that advances an order to the next status.
class NextStatusButton extends StatelessWidget {
  const NextStatusButton({super.key, required this.order});
  final OrderModel order;

  @override
  Widget build(BuildContext context) {
    final step = order.statusStep;
    if (step < 0 || step >= AppConstants.orderStatuses.length - 1 || order.isCancelled) {
      return const SizedBox.shrink();
    }
    final next = AppConstants.orderStatuses[step + 1];
    final updating = context.select<AdminProvider, bool>((a) => a.isUpdatingOrder(order.id));
    return TextButton.icon(
      onPressed: updating
          ? null
          : () async {
              final error = await context.read<AdminProvider>().updateOrderStatus(order.id, next);
              if (context.mounted) showSnack(context, error ?? 'Moved to $next', error: error != null);
            },
      icon: Icon(StatusStyle.of(next).icon, size: 18),
      label: Text('Mark $next'),
    );
  }
}

/// Dialog to set a product's stock quickly (restock from low-stock alerts).
Future<void> showStockDialog(BuildContext context, ProductModel product) async {
  final controller = TextEditingController(text: '${product.stock}');
  final value = await showDialog<int>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Update stock · ${product.name}'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Current stock: ${product.stock} · ${product.unit}',
                style: const TextStyle(color: AppColors.textSecondary)),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'New stock quantity'),
              onSubmitted: (v) => Navigator.pop(ctx, int.tryParse(v)),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                for (final add in const [10, 25, 50, 100])
                  ActionChip(
                    label: Text('+$add'),
                    onPressed: () {
                      final current = int.tryParse(controller.text) ?? 0;
                      controller.text = '${current + add}';
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, int.tryParse(controller.text)),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  controller.dispose();
  if (value == null || !context.mounted) return;
  final error = await context.read<AdminProvider>().updateStock(product.id, value);
  if (context.mounted) {
    showSnack(context, error ?? '${product.name}: stock set to $value', error: error != null);
  }
}

/// Small product thumbnail with border.
class ProductThumb extends StatelessWidget {
  const ProductThumb({super.key, required this.url, this.size = 44});
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(AppRadius.sm),
        color: AppColors.surface,
      ),
      child: AppNetworkImage(url: url, borderRadius: AppRadius.sm - 2),
    );
  }
}

/// Stock indicator: red when out, amber when low.
class StockBadge extends StatelessWidget {
  const StockBadge({super.key, required this.stock, this.lowThreshold = 10});
  final int stock;
  final int lowThreshold;

  @override
  Widget build(BuildContext context) {
    final (Color fg, Color bg, String text) = stock == 0
        ? (AppColors.error, AppColors.errorBg, 'Out of stock')
        : stock <= lowThreshold
            ? (AppColors.warning, AppColors.warningBg, '$stock · Low')
            : (AppColors.success, AppColors.successBg, '$stock in stock');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Text(text, style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w700)),
    );
  }
}

/// Relative time like "2 min ago".
String timeAgo(DateTime dt) {
  final diff = DateTime.now().difference(dt.toLocal());
  if (diff.inSeconds < 60) return 'just now';
  if (diff.inMinutes < 60) return '${diff.inMinutes} min ago';
  if (diff.inHours < 24) return '${diff.inHours} h ago';
  return Fmt.date(dt);
}
