import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../core/constants/api_constants.dart';
import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/responsive.dart';
import '../../providers/address_provider.dart';
import '../../providers/auth_provider.dart';
import '../../providers/cart_provider.dart';
import '../../providers/product_provider.dart';
import 'address_sheet.dart';
import 'common_widgets.dart';
import 'floating_cart_bar.dart';

/// Tabs of the customer app.
enum CustomerTab { home, categories, orders, profile }

void goToTab(BuildContext context, CustomerTab tab) {
  switch (tab) {
    case CustomerTab.home:
      context.go(Routes.home);
    case CustomerTab.categories:
      final cats = context.read<ProductProvider>().categories;
      context.go(Routes.category(cats.isNotEmpty ? cats.first.id : 1));
    case CustomerTab.orders:
      context.go(Routes.orders);
    case CustomerTab.profile:
      context.go(Routes.profile);
  }
}

/// Page shell for customer screens:
/// - phones: optional app bar + bottom navigation
/// - tablet/web: sticky top navigation bar, content centred
/// - floating "View Cart" bar whenever the cart has items
class CustomerScaffold extends StatelessWidget {
  const CustomerScaffold({
    super.key,
    required this.body,
    this.tab,
    this.mobileAppBar,
    this.showCartBar = true,
    this.bottomBar,
    this.webSearch,
  });

  final Widget body;
  final CustomerTab? tab; // null = page without bottom nav (details, cart...)
  final PreferredSizeWidget? mobileAppBar;
  final bool showCartBar;
  final Widget? bottomBar; // replaces bottom nav (e.g. checkout button)
  final Widget? webSearch; // search field shown inside the web top bar

  @override
  Widget build(BuildContext context) {
    final wide = Responsive.isWide(context);
    return Scaffold(
      appBar: wide ? WebTopNav(current: tab, search: webSearch) : mobileAppBar,
      body: Stack(
        children: [
          Positioned.fill(child: body),
          if (showCartBar) const Positioned(left: 0, right: 0, bottom: 0, child: FloatingCartBar()),
        ],
      ),
      bottomNavigationBar: bottomBar ?? (!wide && tab != null ? CustomerBottomNav(current: tab!) : null),
    );
  }
}

class CustomerBottomNav extends StatelessWidget {
  const CustomerBottomNav({super.key, required this.current});
  final CustomerTab current;

  @override
  Widget build(BuildContext context) {
    return NavigationBar(
      selectedIndex: current.index,
      height: 64,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      onDestinationSelected: (i) => goToTab(context, CustomerTab.values[i]),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.home_outlined),
          selectedIcon: Icon(Icons.home_rounded, color: AppColors.primary),
          label: 'Home',
        ),
        NavigationDestination(
          icon: Icon(Icons.grid_view_outlined),
          selectedIcon: Icon(Icons.grid_view_rounded, color: AppColors.primary),
          label: 'Categories',
        ),
        NavigationDestination(
          icon: Icon(Icons.receipt_long_outlined),
          selectedIcon: Icon(Icons.receipt_long_rounded, color: AppColors.primary),
          label: 'Orders',
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline_rounded),
          selectedIcon: Icon(Icons.person_rounded, color: AppColors.primary),
          label: 'Profile',
        ),
      ],
    );
  }
}

/// Sticky top bar for tablet / Flutter Web.
class WebTopNav extends StatelessWidget implements PreferredSizeWidget {
  const WebTopNav({super.key, this.current, this.search});

  final CustomerTab? current;
  final Widget? search;

  @override
  Size get preferredSize => const Size.fromHeight(72);

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final desktop = Responsive.isDesktop(context);

    return Material(
      color: AppColors.surface,
      elevation: 0,
      child: Container(
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.border))),
        child: SafeArea(
          bottom: false,
          child: ResponsiveWrapper(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: SizedBox(
              height: 72,
              child: Row(
                children: [
                  InkWell(onTap: () => context.go(Routes.home), child: BlinkitoLogo(size: desktop ? 22 : 18)),
                  SizedBox(width: desktop ? 20 : 12),
                  const SizedBox(width: 1, height: 36, child: VerticalDivider()),
                  SizedBox(width: desktop ? 16 : 10),
                  LocationSelector(compact: true, maxWidth: desktop ? 240 : 150),
                  const SizedBox(width: 16),
                  Expanded(child: search ?? const SizedBox()),
                  const SizedBox(width: 12),
                  if (Responsive.width(context) >= 1200) ...[
                    _NavLink('Home', CustomerTab.home, current),
                    _NavLink('Categories', CustomerTab.categories, current),
                    _NavLink('Orders', CustomerTab.orders, current),
                  ],
                  IconButton(
                    tooltip: 'Profile',
                    onPressed: () => goToTab(context, CustomerTab.profile),
                    icon: Icon(
                      current == CustomerTab.profile ? Icons.person_rounded : Icons.person_outline_rounded,
                      color: current == CustomerTab.profile ? AppColors.primary : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (desktop)
                    ElevatedButton.icon(
                      onPressed: () => context.push(Routes.cart),
                      icon: const Icon(Icons.shopping_cart_outlined, size: 20),
                      label: Text(
                        cart.isEmpty ? 'My Cart' : '${cart.itemCount} items · ${Fmt.rupees(cart.displayTotal)}',
                      ),
                    )
                  else
                    IconButton.filled(
                      tooltip: 'Cart',
                      style: IconButton.styleFrom(backgroundColor: AppColors.action),
                      onPressed: () => context.push(Routes.cart),
                      icon: Badge(
                        isLabelVisible: cart.isNotEmpty,
                        label: Text('${cart.itemCount}'),
                        child: const Icon(Icons.shopping_cart_outlined, color: Colors.white),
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

class _NavLink extends StatelessWidget {
  const _NavLink(this.label, this.tab, this.current);
  final String label;
  final CustomerTab tab;
  final CustomerTab? current;

  @override
  Widget build(BuildContext context) {
    final active = tab == current;
    return TextButton(
      onPressed: () => goToTab(context, tab),
      style: TextButton.styleFrom(foregroundColor: active ? AppColors.primary : AppColors.textPrimary),
      child: Text(label, style: TextStyle(fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
    );
  }
}

/// "Delivering in 10 mins · to Home ▾"
class LocationSelector extends StatelessWidget {
  const LocationSelector({super.key, this.compact = false, this.onDark = false, this.maxWidth});

  final bool compact;
  final bool onDark;
  final double? maxWidth;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final addresses = context.watch<AddressProvider>();
    final selected = addresses.selected;
    final titleColor = onDark ? Colors.white : AppColors.textPrimary;
    final subColor = onDark ? Colors.white70 : AppColors.textSecondary;

    final where = !auth.isLoggedIn
        ? 'Login to set address'
        : selected == null
            ? 'Add delivery address'
            : '${selected.label} - ${selected.shortAddress}';

    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      onTap: () => showAddressPicker(context),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth ?? (compact ? 240 : 320)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Delivering in ${AppConstants.deliveryEtaMinutes} mins',
              style: TextStyle(fontSize: compact ? 15 : 18, fontWeight: FontWeight.w800, color: titleColor),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    where,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12.5, color: subColor, fontWeight: FontWeight.w500),
                  ),
                ),
                Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: titleColor),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Round avatar button with the user's initial (or a person icon for guests).
class ProfileAvatarButton extends StatelessWidget {
  const ProfileAvatarButton({super.key});

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user;
    final initial = (user?.name?.trim().isNotEmpty ?? false) ? user!.name!.trim()[0].toUpperCase() : null;
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: () => goToTab(context, CustomerTab.profile),
      child: CircleAvatar(
        radius: 20,
        backgroundColor: Colors.white,
        child: initial != null
            ? Text(initial, style: const TextStyle(color: AppColors.action, fontWeight: FontWeight.w700))
            : const Icon(Icons.person_rounded, color: AppColors.action),
      ),
    );
  }
}

/// Simple mobile app bar used by inner pages (cart, payment, details...).
PreferredSizeWidget simpleAppBar(BuildContext context, String title, {List<Widget>? actions}) {
  return AppBar(
    title: Text(title),
    leading: IconButton(
      icon: const Icon(Icons.arrow_back_rounded),
      onPressed: () => context.canPop() ? context.pop() : context.go(Routes.home),
    ),
    actions: actions,
  );
}
