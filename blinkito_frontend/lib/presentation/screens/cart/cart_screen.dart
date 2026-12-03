import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/cart_item_model.dart';
import '../../../providers/address_provider.dart';
import '../../../providers/auth_provider.dart';
import '../../../providers/cart_provider.dart';
import '../../widgets/add_to_cart_button.dart';
import '../../widgets/address_sheet.dart';
import '../../widgets/app_network_image.dart';
import '../../widgets/bill_summary_card.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/custom_app_bar.dart';

class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<CartProvider>().refreshQuote();
      if (context.read<AuthProvider>().isLoggedIn) context.read<AddressProvider>().load();
    });
  }

  void _proceed() {
    final cart = context.read<CartProvider>();
    if (cart.hasProblems) {
      showSnack(context, 'Some items are unavailable. Tap "Update cart" first.', error: true);
      return;
    }
    if (cart.isQuoting || cart.bill == null) {
      showSnack(context, 'Calculating your bill...');
      return;
    }
    context.push(Routes.payment); // router sends guests to login first
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final wide = Responsive.isWide(context);

    if (cart.isEmpty) {
      return CustomerScaffold(
        showCartBar: false,
        mobileAppBar: simpleAppBar(context, 'My Cart'),
        body: EmptyState(
          icon: Icons.shopping_cart_outlined,
          title: 'Your cart is empty',
          message: 'Add fresh groceries and essentials,\ndelivered in 10 minutes.',
          actionLabel: 'Start shopping',
          onAction: () => context.go(Routes.home),
        ),
      );
    }

    final left = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _DeliveryEtaCard(lines: cart.lineCount),
        if (cart.hasProblems) ...[const SizedBox(height: 12), const _ProblemsBanner()],
        const SizedBox(height: 12),
        SectionCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Column(
            children: [
              for (var i = 0; i < cart.items.length; i++) ...[
                if (i > 0) const Divider(),
                _CartLine(item: cart.items[i]),
              ],
            ],
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => context.go(Routes.home),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add more items'),
          ),
        ),
      ],
    );

    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _FreeDeliveryProgress(),
        const _CouponBox(),
        const SizedBox(height: 12),
        if (cart.bill != null)
          BillSummaryCard(bill: cart.bill!, loading: cart.isQuoting)
        else if (cart.quoteError != null)
          SectionCard(
            child: Column(
              children: [
                Text(cart.quoteError!, style: const TextStyle(color: AppColors.error)),
                TextButton(onPressed: cart.refreshQuote, child: const Text('Retry')),
              ],
            ),
          )
        else
          const SectionCard(
            child: SizedBox(height: 160, child: Center(child: CircularProgressIndicator())),
          ),
        const SizedBox(height: 12),
        const _AddressCard(),
        const SizedBox(height: 12),
        const Text(
          'Cancellation policy: orders can be cancelled until they are packed. '
          'Online payments for cancelled orders are refunded to the source.',
          style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
        ),
      ],
    );

    return CustomerScaffold(
      showCartBar: false,
      mobileAppBar: simpleAppBar(context, 'My Cart'),
      bottomBar: _CheckoutBar(onProceed: _proceed),
      body: SingleChildScrollView(
        padding: const EdgeInsets.only(top: 12, bottom: 24),
        child: ResponsiveWrapper(
          maxWidth: 1100,
          padding: Responsive.pagePadding(context),
          child: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 6, child: left),
                    const SizedBox(width: 20),
                    Expanded(flex: 4, child: right),
                  ],
                )
              : Column(children: [left, const SizedBox(height: 4), right]),
        ),
      ),
    );
  }
}

class _DeliveryEtaCard extends StatelessWidget {
  const _DeliveryEtaCard({required this.lines});
  final int lines;

  @override
  Widget build(BuildContext context) {
    return SectionCard(
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(color: AppColors.lilac, borderRadius: BorderRadius.circular(AppRadius.md)),
            child: const Icon(Icons.timer_outlined, color: AppColors.action),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Delivery in 10 minutes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                Text(
                  'Shipment of $lines item${lines == 1 ? '' : 's'}',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 13),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CartLine extends StatelessWidget {
  const _CartLine({required this.item});
  final CartItemModel item;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          InkWell(
            onTap: () => context.push(Routes.product(item.productId)),
            child: Container(
              width: 60,
              height: 60,
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.border),
                borderRadius: BorderRadius.circular(AppRadius.sm),
              ),
              padding: const EdgeInsets.all(3),
              child: AppNetworkImage(url: item.imageUrl, borderRadius: AppRadius.sm - 2),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                ),
                Text(item.unit, style: const TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(Fmt.rupees(item.lineTotal), style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (item.mrp > item.price) ...[
                      const SizedBox(width: 6),
                      Text(
                        Fmt.rupees(item.lineMrp),
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 84,
            height: 34,
            decoration: BoxDecoration(color: AppColors.action, borderRadius: BorderRadius.circular(AppRadius.sm)),
            child: QuantityStepper(
              quantity: item.quantity,
              onDecrement: () => context.read<CartProvider>().decrement(item.productId),
              onIncrement: () => incrementInCart(context, item.productId),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProblemsBanner extends StatelessWidget {
  const _ProblemsBanner();

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final problems = cart.quote?.problems ?? const [];
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warningBg,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: AppColors.warning),
              SizedBox(width: 8),
              Text('Some items need attention', style: TextStyle(fontWeight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 6),
          for (final p in problems)
            Text('• ${p.name ?? 'Item'}: ${p.reason}', style: const TextStyle(fontSize: 13)),
          const SizedBox(height: 6),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton(onPressed: cart.applyProblems, child: const Text('Update cart')),
          ),
        ],
      ),
    );
  }
}

class _FreeDeliveryProgress extends StatelessWidget {
  const _FreeDeliveryProgress();

  @override
  Widget build(BuildContext context) {
    final bill = context.watch<CartProvider>().bill;
    if (bill == null) return const SizedBox.shrink();
    final free = bill.isFreeDelivery;
    final progress = (bill.itemTotal / bill.freeDeliveryThreshold).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SectionCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  free ? Icons.celebration_rounded : Icons.delivery_dining_rounded,
                  color: free ? AppColors.success : AppColors.action,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    free
                        ? 'Yay! You get FREE delivery'
                        : 'Add ${Fmt.rupees(bill.amountForFreeDelivery)} more for FREE delivery',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: free ? AppColors.success : AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            if (!free) ...[
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 6,
                  backgroundColor: AppColors.lilac,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CouponBox extends StatefulWidget {
  const _CouponBox();

  @override
  State<_CouponBox> createState() => _CouponBoxState();
}

class _CouponBoxState extends State<_CouponBox> {
  final _controller = TextEditingController();
  bool _applying = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _apply([String? code]) async {
    final value = code ?? _controller.text;
    if (value.trim().isEmpty) return;
    FocusScope.of(context).unfocus();
    setState(() => _applying = true);
    final cart = context.read<CartProvider>();
    final message = await cart.applyCoupon(value);
    if (!mounted) return;
    setState(() => _applying = false);
    final applied = cart.bill?.couponApplied ?? false;
    if (applied) _controller.clear();
    if (message != null) showSnack(context, message, error: !applied);
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final bill = cart.bill;
    final applied = bill?.couponApplied ?? false;

    return SectionCard(
      child: applied
          ? Row(
              children: [
                const Icon(Icons.local_offer_rounded, color: AppColors.success),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text("'${bill!.couponCode}' applied",
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(
                        bill.couponMessage ?? 'You saved ${Fmt.rupees(bill.discount)}',
                        style: const TextStyle(color: AppColors.success, fontSize: 12.5),
                      ),
                    ],
                  ),
                ),
                TextButton(onPressed: cart.removeCoupon, child: const Text('Remove')),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Row(
                  children: [
                    Icon(Icons.local_offer_outlined, color: AppColors.action, size: 20),
                    SizedBox(width: 8),
                    Text('Apply coupon', style: TextStyle(fontWeight: FontWeight.w700)),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        textCapitalization: TextCapitalization.characters,
                        decoration: const InputDecoration(hintText: 'Enter coupon code', isDense: true),
                        onSubmitted: (_) => _apply(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 44,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(minimumSize: const Size(80, 44)),
                        onPressed: _applying ? null : () => _apply(),
                        child: _applying
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Text('Apply'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                InkWell(
                  onTap: _applying ? null : () => _apply('BLINKITO50'),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.lilac,
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                      border: Border.all(color: AppColors.lilacDark),
                    ),
                    child: const Row(
                      children: [
                        Text('BLINKITO50',
                            style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.action, letterSpacing: 1)),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text('Flat ₹50 off above ₹149',
                              style: TextStyle(fontSize: 12, color: AppColors.textSecondary)),
                        ),
                        Text('TAP TO APPLY',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.action)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _AddressCard extends StatelessWidget {
  const _AddressCard();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final addresses = context.watch<AddressProvider>();
    final selected = addresses.selected;

    return SectionCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(color: AppColors.lilac, borderRadius: BorderRadius.circular(AppRadius.sm)),
            child: Icon(selected != null ? addressIcon(selected.label) : Icons.location_on_outlined,
                color: AppColors.action),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  !auth.isLoggedIn
                      ? 'Delivery address'
                      : selected == null
                          ? 'No address selected'
                          : 'Delivering to ${selected.label}',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  !auth.isLoggedIn
                      ? 'Log in to choose where we deliver'
                      : selected?.fullAddress ?? 'Add an address to place your order',
                  style: const TextStyle(fontSize: 13, color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: () async {
              if (auth.isLoggedIn && selected == null) {
                await showAddressForm(context);
              } else {
                await showAddressPicker(context);
              }
            },
            child: Text(!auth.isLoggedIn ? 'Login' : (selected == null ? 'Add' : 'Change')),
          ),
        ],
      ),
    );
  }
}

class _CheckoutBar extends StatelessWidget {
  const _CheckoutBar({required this.onProceed});
  final VoidCallback onProceed;

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<CartProvider>();
    final loggedIn = context.select<AuthProvider, bool>((a) => a.isLoggedIn);
    final total = cart.bill?.grandTotal;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 12, offset: const Offset(0, -2)),
        ],
      ),
      child: SafeArea(
        top: false,
        child: ResponsiveWrapper(
          maxWidth: 1100,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    total != null ? Fmt.rupees(total) : Fmt.rupees(cart.localItemTotal),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  const Text('TOTAL', style: TextStyle(fontSize: 11, color: AppColors.textSecondary, letterSpacing: 1)),
                ],
              ),
              const SizedBox(width: 16),
              Expanded(
                child: ElevatedButton(
                  onPressed: cart.isQuoting ? null : onProceed,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(loggedIn ? 'Proceed to Pay' : 'Login to Proceed'),
                      const SizedBox(width: 4),
                      const Icon(Icons.chevron_right_rounded),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
