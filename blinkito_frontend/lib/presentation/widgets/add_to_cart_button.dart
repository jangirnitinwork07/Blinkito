import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/product_model.dart';
import '../../providers/cart_provider.dart';

/// Blinkit-style "ADD" button that turns into a [- 1 +] stepper.
class AddToCartButton extends StatelessWidget {
  const AddToCartButton({super.key, required this.product, this.large = false});

  final ProductModel product;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final qty = context.select<CartProvider, int>((c) => c.quantityOf(product.id));
    final width = large ? 140.0 : 80.0;
    final height = large ? 46.0 : 34.0;

    Widget child;
    if (!product.inStock && qty == 0) {
      child = Container(
        key: const ValueKey('oos'),
        width: width,
        height: height,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: Text(
          large ? 'Out of stock' : 'Sold out',
          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12, fontWeight: FontWeight.w600),
        ),
      );
    } else if (qty == 0) {
      child = SizedBox(
        key: const ValueKey('add'),
        width: width,
        height: height,
        child: Material(
          color: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            side: const BorderSide(color: AppColors.action, width: 1.2),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            onTap: () => addToCart(context, product),
            child: Center(
              child: Text(
                'ADD',
                style: TextStyle(
                  color: AppColors.action,
                  fontWeight: FontWeight.w700,
                  fontSize: large ? 15 : 13,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
        ),
      );
    } else {
      child = Container(
        key: const ValueKey('stepper'),
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: AppColors.action,
          borderRadius: BorderRadius.circular(AppRadius.sm),
        ),
        child: QuantityStepper(
          quantity: qty,
          large: large,
          onDecrement: () => context.read<CartProvider>().decrement(product.id),
          onIncrement: () => incrementInCart(context, product.id),
        ),
      );
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      transitionBuilder: (c, anim) => ScaleTransition(scale: anim, child: c),
      child: child,
    );
  }
}

/// White-on-purple "- n +" control (also used in the cart list).
class QuantityStepper extends StatelessWidget {
  const QuantityStepper({
    super.key,
    required this.quantity,
    required this.onDecrement,
    required this.onIncrement,
    this.large = false,
  });

  final int quantity;
  final VoidCallback onDecrement;
  final VoidCallback onIncrement;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final iconSize = large ? 20.0 : 16.0;
    return Row(
      children: [
        _tap(Icons.remove_rounded, iconSize, onDecrement),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 150),
            transitionBuilder: (c, a) => FadeTransition(opacity: a, child: c),
            child: Text(
              '$quantity',
              key: ValueKey(quantity),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
                fontSize: large ? 16 : 13,
              ),
            ),
          ),
        ),
        _tap(Icons.add_rounded, iconSize, onIncrement),
      ],
    );
  }

  Widget _tap(IconData icon, double size, VoidCallback onTap) => InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.sm),
        child: Padding(
          padding: EdgeInsets.symmetric(horizontal: large ? 12 : 6, vertical: 4),
          child: Icon(icon, color: Colors.white, size: size),
        ),
      );
}

/// Adds one unit and shows the provider's notice (stock limit etc.) when it fails.
void addToCart(BuildContext context, ProductModel product) {
  final cart = context.read<CartProvider>();
  if (!cart.add(product)) _showNotice(context, cart);
}

void incrementInCart(BuildContext context, int productId) {
  final cart = context.read<CartProvider>();
  if (!cart.increment(productId)) _showNotice(context, cart);
}

void _showNotice(BuildContext context, CartProvider cart) {
  final notice = cart.takeNotice();
  if (notice == null) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(notice), duration: const Duration(seconds: 2)));
}
