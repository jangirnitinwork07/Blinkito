import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/responsive.dart';
import '../../providers/admin_provider.dart';
import '../../providers/auth_provider.dart';
import 'common_widgets.dart';
import 'order_widgets.dart';

enum AdminSection { dashboard, products, categories, orders }

class _NavItem {
  const _NavItem(this.section, this.label, this.icon, this.route);
  final AdminSection section;
  final String label;
  final IconData icon;
  final String route;
}

const _items = [
  _NavItem(AdminSection.dashboard, 'Dashboard', Icons.dashboard_rounded, Routes.admin),
  _NavItem(AdminSection.products, 'Products', Icons.inventory_2_rounded, Routes.adminProducts),
  _NavItem(AdminSection.categories, 'Categories', Icons.category_rounded, Routes.adminCategories),
  _NavItem(AdminSection.orders, 'Orders', Icons.receipt_long_rounded, Routes.adminOrders),
];

/// Layout for every admin page:
///  - desktop/tablet: fixed sidebar + top bar
///  - phone: app bar + drawer
/// Also opens the live order WebSocket and toasts every new order.
class AdminShell extends StatefulWidget {
  const AdminShell({
    super.key,
    required this.section,
    required this.title,
    required this.child,
    this.actions = const [],
    this.floatingActionButton,
  });

  final AdminSection section;
  final String title;
  final Widget child;
  final List<Widget> actions;
  final Widget? floatingActionButton;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  late final AdminProvider _admin;

  @override
  void initState() {
    super.initState();
    _admin = context.read<AdminProvider>();
    final token = context.read<AuthProvider>().token;
    if (token != null) _admin.connectLive(token);
    _admin.addListener(_onAdminChanged);
  }

  @override
  void dispose() {
    _admin.removeListener(_onAdminChanged);
    super.dispose();
  }

  void _onAdminChanged() {
    final incoming = _admin.takeLatestIncoming();
    if (incoming == null || !mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: AppColors.action,
          duration: const Duration(seconds: 6),
          content: Row(
            children: [
              const Icon(Icons.notifications_active_rounded, color: Colors.white),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'New order #${incoming.orderNumber} · ${Fmt.rupees(incoming.grandTotal)} · '
                  '${incoming.itemCount} items',
                ),
              ),
            ],
          ),
          action: widget.section == AdminSection.orders
              ? null
              : SnackBarAction(
                  label: 'VIEW',
                  textColor: Colors.white,
                  onPressed: () => context.go(Routes.adminOrders),
                ),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.isWide(context);
    final content = Column(
      children: [
        _TopBar(title: widget.title, actions: widget.actions, showMenu: !wide),
        Expanded(child: widget.child),
      ],
    );

    if (wide) {
      return Scaffold(
        backgroundColor: AppColors.scaffold,
        floatingActionButton: widget.floatingActionButton,
        body: Row(
          children: [
            _Sidebar(current: widget.section, compact: !Responsive.isDesktop(context)),
            Expanded(child: content),
          ],
        ),
      );
    }
    return Scaffold(
      backgroundColor: AppColors.scaffold,
      drawer: Drawer(child: _Sidebar(current: widget.section, compact: false, inDrawer: true)),
      floatingActionButton: widget.floatingActionButton,
      body: content,
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.title, required this.actions, required this.showMenu});

  final String title;
  final List<Widget> actions;
  final bool showMenu;

  @override
  Widget build(BuildContext context) {
    final live = context.select<AdminProvider, bool>((a) => a.isLive);
    final user = context.select<AuthProvider, String?>((a) => a.user?.phone);
    final wide = Responsive.isWide(context);

    return Material(
      color: AppColors.surface,
      child: Container(
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.border))),
        child: SafeArea(
          bottom: false,
          child: SizedBox(
            height: 64,
            child: Row(
              children: [
                const SizedBox(width: 8),
                if (showMenu)
                  Builder(
                    builder: (ctx) => IconButton(
                      icon: const Icon(Icons.menu_rounded),
                      onPressed: () => Scaffold.of(ctx).openDrawer(),
                    ),
                  )
                else
                  const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    title,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: wide ? 22 : 18, fontWeight: FontWeight.w800),
                  ),
                ),
                ...actions,
                const SizedBox(width: 8),
                Tooltip(
                  message: live ? 'Live order feed connected' : 'Reconnecting to live feed...',
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: live ? AppColors.successBg : const Color(0xFFF3F4F6),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: LiveBadge(live: live),
                  ),
                ),
                if (wide && user != null) ...[
                  const SizedBox(width: 12),
                  const CircleAvatar(
                    radius: 17,
                    backgroundColor: AppColors.lilac,
                    child: Icon(Icons.admin_panel_settings_rounded, size: 18, color: AppColors.action),
                  ),
                  const SizedBox(width: 8),
                  Text(Fmt.maskPhone(user), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                ],
                const SizedBox(width: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({required this.current, required this.compact, this.inDrawer = false});

  final AdminSection current;
  final bool compact; // icon-only rail on tablets
  final bool inDrawer;

  @override
  Widget build(BuildContext context) {
    final newOrders = context.select<AdminProvider, int>((a) => a.newOrdersCount);

    void go(String route) {
      if (inDrawer) Navigator.of(context).pop();
      context.go(route);
    }

    return Container(
      width: compact ? 84 : 248,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(right: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(compact ? 0 : 20, 20, compact ? 0 : 20, 8),
              child: compact
                  ? const Center(child: Icon(Icons.bolt_rounded, color: AppColors.primary, size: 32))
                  : const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        BlinkitoLogo(size: 22),
                        SizedBox(height: 4),
                        Text('Admin Panel',
                            style: TextStyle(fontSize: 12, color: AppColors.textSecondary, letterSpacing: 0.5)),
                      ],
                    ),
            ),
            const SizedBox(height: 12),
            for (final item in _items)
              _SideButton(
                icon: item.icon,
                label: item.label,
                compact: compact,
                selected: item.section == current,
                badge: item.section == AdminSection.orders && newOrders > 0 ? '$newOrders' : null,
                onTap: () => go(item.route),
              ),
            const Spacer(),
            const Divider(),
            _SideButton(
              icon: Icons.storefront_rounded,
              label: 'View store',
              compact: compact,
              selected: false,
              onTap: () => go(Routes.home),
            ),
            _SideButton(
              icon: Icons.logout_rounded,
              label: 'Log out',
              compact: compact,
              selected: false,
              color: AppColors.error,
              onTap: () async {
                final ok = await confirmDialog(context, title: 'Log out?', message: 'You will leave the admin panel.',
                    confirmLabel: 'Log out');
                if (!ok || !context.mounted) return;
                await context.read<AuthProvider>().logout();
              },
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }
}

class _SideButton extends StatelessWidget {
  const _SideButton({
    required this.icon,
    required this.label,
    required this.compact,
    required this.selected,
    required this.onTap,
    this.badge,
    this.color,
  });

  final IconData icon;
  final String label;
  final bool compact;
  final bool selected;
  final VoidCallback onTap;
  final String? badge;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final fg = color ?? (selected ? AppColors.action : AppColors.textPrimary);
    final iconWidget = Badge(
      isLabelVisible: badge != null,
      label: Text(badge ?? ''),
      backgroundColor: AppColors.error,
      child: Icon(icon, color: fg),
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Tooltip(
        message: compact ? label : '',
        child: Material(
          color: selected ? AppColors.lilac : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: compact ? 0 : 14, vertical: 12),
              child: compact
                  ? Center(child: iconWidget)
                  : Row(
                      children: [
                        iconWidget,
                        const SizedBox(width: 12),
                        Text(
                          label,
                          style: TextStyle(
                            color: fg,
                            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}

/// White card used across admin pages.
class AdminCard extends StatelessWidget {
  const AdminCard({super.key, required this.child, this.padding = const EdgeInsets.all(16), this.title, this.trailing});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final String? title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
        boxShadow: AppShadows.card,
      ),
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (title != null) ...[
            Row(
              children: [
                Expanded(child: Text(title!, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
  }
}
