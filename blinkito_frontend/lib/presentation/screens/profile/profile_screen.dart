import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/user_model.dart';
import '../../../providers/address_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/order_provider.dart';
import '../../widgets/address_sheet.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/custom_app_bar.dart';
import '../../widgets/floating_cart_bar.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<AddressProvider>().load();
      context.read<OrderProvider>().loadMyOrders();
    });
  }

  Future<void> _editProfile(UserModel user) async {
    final name = TextEditingController(text: user.name ?? '');
    final email = TextEditingController(text: user.email ?? '');
    final save = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit profile'),
        content: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Name'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email (optional)'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
        ],
      ),
    );
    if (save == true && mounted) {
      final auth = context.read<AuthProvider>();
      final ok = await auth.updateProfile(name: name.text.trim(), email: email.text.trim());
      if (mounted) showSnack(context, ok ? 'Profile updated' : (auth.error ?? 'Could not update'), error: !ok);
    }
    name.dispose();
    email.dispose();
  }

  Future<void> _logout() async {
    final ok = await confirmDialog(context, title: 'Log out?', message: 'You can log back in with your phone number.',
        confirmLabel: 'Log out');
    if (!ok || !mounted) return;
    final auth = context.read<AuthProvider>();
    context.go(Routes.home);
    await auth.logout();
  }

  Future<void> _addressAction(String action, AddressModel a) async {
    final provider = context.read<AddressProvider>();
    switch (action) {
      case 'edit':
        await showAddressForm(context, existing: a);
      case 'default':
        await provider.makeDefault(a.id!);
      case 'delete':
        final ok = await confirmDialog(context,
            title: 'Delete address?', message: a.fullAddress, confirmLabel: 'Delete', destructive: true);
        if (ok) await provider.remove(a.id!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final addresses = context.watch<AddressProvider>();
    final orders = context.watch<OrderProvider>();
    final user = auth.user;

    if (user == null) {
      return CustomerScaffold(
        tab: CustomerTab.profile,
        body: EmptyState(
          icon: Icons.person_outline_rounded,
          title: 'You are not logged in',
          actionLabel: 'Log in',
          onAction: () => context.push(Routes.login),
        ),
      );
    }

    final activeCount = orders.activeOrders.length;

    return CustomerScaffold(
      tab: CustomerTab.profile,
      mobileAppBar: AppBar(title: const Text('My Account'), automaticallyImplyLeading: false),
      body: ListView(
        padding: const EdgeInsets.only(top: 16, bottom: kFloatingCartBarSpace + 16),
        children: [
          ResponsiveWrapper(
            maxWidth: 760,
            padding: Responsive.pagePadding(context),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    gradient: AppColors.splashGradient,
                    borderRadius: BorderRadius.circular(AppRadius.xl),
                  ),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 30,
                        backgroundColor: Colors.white,
                        child: Text(
                          user.displayName[0].toUpperCase(),
                          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.action),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(user.displayName,
                                style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w800)),
                            Text(Fmt.maskPhone(user.phone), style: const TextStyle(color: Colors.white70)),
                            if (user.email != null && user.email!.isNotEmpty)
                              Text(user.email!, style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'Edit profile',
                        onPressed: () => _editProfile(user),
                        icon: const Icon(Icons.edit_rounded, color: Colors.white),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _QuickTile(
                      icon: Icons.receipt_long_rounded,
                      label: 'Orders',
                      value: activeCount > 0 ? '$activeCount active' : '${orders.orders.length}',
                      onTap: () => goToTab(context, CustomerTab.orders),
                    ),
                    const SizedBox(width: 10),
                    _QuickTile(
                      icon: Icons.location_on_rounded,
                      label: 'Addresses',
                      value: '${addresses.addresses.length}',
                      onTap: () => showAddressForm(context),
                    ),
                    const SizedBox(width: 10),
                    _QuickTile(
                      icon: Icons.support_agent_rounded,
                      label: 'Support',
                      value: '24×7',
                      onTap: () => showSnack(context, 'Support: help@blinkito.app'),
                    ),
                  ],
                ),
                SectionHeader(
                  title: 'Saved addresses',
                  actionLabel: '+ Add new',
                  onAction: () => showAddressForm(context),
                ),
                if (addresses.isLoading && addresses.addresses.isEmpty)
                  const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
                else if (addresses.addresses.isEmpty)
                  SectionCard(
                    child: Row(
                      children: [
                        const Icon(Icons.add_location_alt_outlined, color: AppColors.action),
                        const SizedBox(width: 10),
                        const Expanded(child: Text('No saved addresses yet')),
                        TextButton(onPressed: () => showAddressForm(context), child: const Text('Add')),
                      ],
                    ),
                  )
                else
                  for (final a in addresses.addresses)
                    SectionCard(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(addressIcon(a.label), color: AppColors.action),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(a.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                                    if (a.isDefault) ...[
                                      const SizedBox(width: 6),
                                      const Text('· Default',
                                          style: TextStyle(color: AppColors.primary, fontSize: 12, fontWeight: FontWeight.w600)),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(a.fullAddress, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                              ],
                            ),
                          ),
                          PopupMenuButton<String>(
                            onSelected: (v) => _addressAction(v, a),
                            itemBuilder: (_) => [
                              const PopupMenuItem(value: 'edit', child: Text('Edit')),
                              if (!a.isDefault) const PopupMenuItem(value: 'default', child: Text('Make default')),
                              const PopupMenuItem(value: 'delete', child: Text('Delete')),
                            ],
                          ),
                        ],
                      ),
                    ),
                const SizedBox(height: 16),
                SectionCard(
                  padding: EdgeInsets.zero,
                  child: Column(
                    children: [
                      if (auth.isAdmin) ...[
                        ListTile(
                          leading: const Icon(Icons.admin_panel_settings_rounded, color: AppColors.action),
                          title: const Text('Admin Panel', style: TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: const Text('Products, stock and live orders'),
                          trailing: const Icon(Icons.chevron_right_rounded),
                          onTap: () => context.go(Routes.admin),
                        ),
                        const Divider(),
                      ],
                      ListTile(
                        leading: const Icon(Icons.receipt_long_outlined),
                        title: const Text('Order history'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () => goToTab(context, CustomerTab.orders),
                      ),
                      const Divider(),
                      ListTile(
                        leading: const Icon(Icons.logout_rounded, color: AppColors.error),
                        title: const Text('Log out', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w600)),
                        onTap: _logout,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                const Center(
                  child: Text('Blinkito v1.0.0', style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickTile extends StatelessWidget {
  const _QuickTile({required this.icon, required this.label, required this.value, required this.onTap});

  final IconData icon;
  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                Icon(icon, color: AppColors.action),
                const SizedBox(height: 6),
                Text(label, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                Text(value, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
