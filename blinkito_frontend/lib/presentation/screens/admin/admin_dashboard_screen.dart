import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/dashboard_model.dart';
import '../../../providers/admin_provider.dart';
import '../../widgets/admin_shell.dart';
import '../../widgets/admin_widgets.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/order_widgets.dart';

/// Overview: revenue, orders, active products, low-stock alerts, status breakdown, recent orders.
/// Refreshes automatically when orders arrive over the live socket.
class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => context.read<AdminProvider>().loadStats());
  }

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminProvider>();
    final stats = admin.stats;

    Widget body;
    if (stats == null && admin.isStatsLoading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (stats == null) {
      body = ErrorRetry(message: admin.error ?? 'Could not load dashboard', onRetry: admin.loadStats);
    } else {
      body = RefreshIndicator(
        onRefresh: admin.loadStats,
        child: _DashboardBody(stats: stats),
      );
    }

    return AdminShell(
      section: AdminSection.dashboard,
      title: 'Dashboard',
      actions: [
        IconButton(tooltip: 'Refresh', onPressed: admin.loadStats, icon: const Icon(Icons.refresh_rounded)),
      ],
      child: body,
    );
  }
}

class _DashboardBody extends StatelessWidget {
  const _DashboardBody({required this.stats});
  final DashboardStats stats;

  @override
  Widget build(BuildContext context) {
    final desktop = Responsive.isDesktop(context);
    final pad = Responsive.value<double>(context, mobile: 12, tablet: 20, desktop: 24);

    final cards = [
      StatCard(
        label: 'Total Revenue',
        value: Fmt.rupees(stats.totalRevenue),
        caption: 'Today ${Fmt.rupees(stats.todaysRevenue)}',
        icon: Icons.currency_rupee_rounded,
        color: AppColors.success,
        background: AppColors.successBg,
      ),
      StatCard(
        label: 'Total Orders',
        value: '${stats.totalOrders}',
        caption: '${stats.todaysOrders} today · ${stats.pendingOrders} in progress',
        icon: Icons.receipt_long_rounded,
        color: AppColors.primary,
        background: AppColors.lilac,
        onTap: () => context.go(Routes.adminOrders),
      ),
      StatCard(
        label: 'Active Products',
        value: '${stats.activeProducts}',
        caption: 'Available in store',
        icon: Icons.inventory_2_rounded,
        color: AppColors.discount,
        background: const Color(0xFFDBEAFE),
        onTap: () => context.go(Routes.adminProducts),
      ),
      StatCard(
        label: 'Low-Stock Alerts',
        value: '${stats.lowStockCount}',
        caption: stats.lowStockCount == 0 ? 'All stocked up' : 'Needs restocking',
        icon: Icons.warning_amber_rounded,
        color: stats.lowStockCount == 0 ? AppColors.success : AppColors.warning,
        background: stats.lowStockCount == 0 ? AppColors.successBg : AppColors.warningBg,
      ),
    ];

    final lowStock = _LowStockCard(stats: stats);
    final breakdown = _StatusBreakdown(stats: stats);
    final recent = _RecentOrders(stats: stats);

    return ListView(
      padding: EdgeInsets.all(pad),
      children: [
        LayoutBuilder(
          builder: (context, c) {
            final columns = c.maxWidth >= 1000 ? 4 : (c.maxWidth >= 520 ? 2 : 1);
            const gap = 14.0;
            final w = (c.maxWidth - gap * (columns - 1)) / columns;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [for (final card in cards) SizedBox(width: w, child: card)],
            );
          },
        ),
        const SizedBox(height: 18),
        if (desktop)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: recent),
              const SizedBox(width: 18),
              Expanded(
                flex: 2,
                child: Column(children: [breakdown, const SizedBox(height: 18), lowStock]),
              ),
            ],
          )
        else ...[
          lowStock,
          const SizedBox(height: 14),
          breakdown,
          const SizedBox(height: 14),
          recent,
        ],
      ],
    );
  }
}

class _StatusBreakdown extends StatelessWidget {
  const _StatusBreakdown({required this.stats});
  final DashboardStats stats;

  @override
  Widget build(BuildContext context) {
    const statuses = [...AppConstants.orderStatuses, AppConstants.statusCancelled];
    final total = statuses.fold<int>(0, (sum, s) => sum + (stats.ordersByStatus[s] ?? 0));
    return AdminCard(
      title: 'Orders by status',
      child: Column(
        children: [
          for (final s in statuses)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(StatusStyle.of(s).icon, size: 18, color: StatusStyle.of(s).color),
                  const SizedBox(width: 8),
                  SizedBox(width: 120, child: Text(s, style: const TextStyle(fontSize: 13))),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: total == 0 ? 0 : (stats.ordersByStatus[s] ?? 0) / total,
                        minHeight: 8,
                        color: StatusStyle.of(s).color,
                        backgroundColor: StatusStyle.of(s).background,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 32,
                    child: Text('${stats.ordersByStatus[s] ?? 0}',
                        textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _LowStockCard extends StatelessWidget {
  const _LowStockCard({required this.stats});
  final DashboardStats stats;

  @override
  Widget build(BuildContext context) {
    return AdminCard(
      title: 'Low-stock alerts',
      trailing: TextButton(onPressed: () => context.go(Routes.adminProducts), child: const Text('All products')),
      child: stats.lowStockProducts.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Icon(Icons.check_circle_rounded, color: AppColors.success),
                  SizedBox(width: 8),
                  Text('Every product is well stocked'),
                ],
              ),
            )
          : Column(
              children: [
                for (final p in stats.lowStockProducts)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        ProductThumb(url: p.imageUrl, size: 40),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5)),
                              Text(p.unit, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                            ],
                          ),
                        ),
                        StockBadge(stock: p.stock),
                        const SizedBox(width: 6),
                        IconButton(
                          tooltip: 'Restock',
                          icon: const Icon(Icons.add_box_rounded, color: AppColors.action),
                          onPressed: () => showStockDialog(context, p),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

class _RecentOrders extends StatelessWidget {
  const _RecentOrders({required this.stats});
  final DashboardStats stats;

  @override
  Widget build(BuildContext context) {
    final orders = stats.recentOrders;
    return AdminCard(
      title: 'Recent orders',
      trailing: TextButton(onPressed: () => context.go(Routes.adminOrders), child: const Text('Manage orders')),
      child: orders.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: Text('No orders yet. New orders appear here live.',
                    style: TextStyle(color: AppColors.textSecondary)),
              ),
            )
          : Column(
              children: [
                for (var i = 0; i < orders.length; i++) ...[
                  if (i > 0) const Divider(),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('#${orders[i].orderNumber}', style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text(
                                '${orders[i].customerName ?? Fmt.maskPhone(orders[i].customerPhone ?? '')} · '
                                '${orders[i].itemCount} items · ${timeAgo(orders[i].createdAt)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        Text(Fmt.rupees(orders[i].grandTotal), style: const TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(width: 12),
                        StatusChip(status: orders[i].status),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}
