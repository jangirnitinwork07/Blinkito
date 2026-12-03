import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/responsive.dart';
import '../../../data/models/product_model.dart';
import '../../../providers/product_provider.dart';
import '../../widgets/add_to_cart_button.dart';
import '../../widgets/app_network_image.dart';
import '../../widgets/common_widgets.dart';
import '../../widgets/custom_app_bar.dart';
import '../../widgets/floating_cart_bar.dart';
import '../../widgets/product_card.dart';

class ProductDetailsScreen extends StatefulWidget {
  const ProductDetailsScreen({super.key, required this.productId});
  final int productId;

  @override
  State<ProductDetailsScreen> createState() => _ProductDetailsScreenState();
}

class _ProductDetailsScreenState extends State<ProductDetailsScreen> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void didUpdateWidget(ProductDetailsScreen old) {
    super.didUpdateWidget(old);
    if (old.productId != widget.productId) _load();
  }

  Future<void> _load() async {
    final provider = context.read<ProductProvider>();
    setState(() => _loading = provider.cached(widget.productId) == null);
    await Future.wait([provider.loadProduct(widget.productId), provider.loadSimilar(widget.productId)]);
    if (mounted) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ProductProvider>();
    final product = provider.cached(widget.productId);
    final similar = provider.cachedSimilar(widget.productId) ?? const <ProductModel>[];
    final wide = Responsive.isWide(context);

    Widget body;
    if (product == null && _loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (product == null) {
      body = EmptyState(
        icon: Icons.search_off_rounded,
        title: 'Product not found',
        message: provider.error,
        actionLabel: 'Back to Home',
        onAction: () => context.go(Routes.home),
      );
    } else {
      body = ListView(
        padding: const EdgeInsets.only(bottom: kFloatingCartBarSpace + 24),
        children: [
          ResponsiveWrapper(
            padding: Responsive.pagePadding(context).copyWith(top: wide ? 24 : 0),
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 5, child: _ImagePanel(product: product)),
                      const SizedBox(width: 32),
                      Expanded(flex: 6, child: _InfoPanel(product: product)),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _ImagePanel(product: product),
                      const SizedBox(height: 16),
                      _InfoPanel(product: product),
                    ],
                  ),
          ),
          if (similar.isNotEmpty)
            ResponsiveWrapper(
              padding: Responsive.pagePadding(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SectionHeader(title: 'Similar products'),
                  ProductStrip(products: similar, cardWidth: wide ? 190 : 160),
                ],
              ),
            ),
        ],
      );
    }

    return CustomerScaffold(
      mobileAppBar: simpleAppBar(
        context,
        product?.categoryName ?? '',
        actions: [
          IconButton(
            icon: const Icon(Icons.search_rounded),
            onPressed: () => context.go(Routes.home),
          ),
        ],
      ),
      body: body,
    );
  }
}

class _ImagePanel extends StatelessWidget {
  const _ImagePanel({required this.product});
  final ProductModel product;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.border),
      ),
      padding: const EdgeInsets.all(12),
      child: Stack(
        children: [
          AspectRatio(
            aspectRatio: 1.1,
            child: AppNetworkImage(
              url: product.imageUrl?.replaceFirst('w=400', 'w=900'), // higher-res for details
              borderRadius: AppRadius.md,
            ),
          ),
          if (product.discountPercent > 0)
            Positioned(top: 0, left: 0, child: DiscountTag(percent: product.discountPercent)),
          if (!product.inStock)
            Positioned.fill(
              child: Container(
                alignment: Alignment.center,
                color: Colors.white.withValues(alpha: 0.6),
                child: const Text(
                  'Out of stock',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700, color: AppColors.textSecondary),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _InfoPanel extends StatelessWidget {
  const _InfoPanel({required this.product});
  final ProductModel product;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            EtaBadge(minutes: product.etaMinutes, large: true),
            const SizedBox(width: 8),
            if (product.categoryName != null)
              Flexible(
                child: InkWell(
                  onTap: () => context.push(Routes.category(product.categoryId)),
                  child: Text(
                    product.categoryName!,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w600, fontSize: 13),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text(product.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, height: 1.2)),
        const SizedBox(height: 4),
        Text(product.unit, style: const TextStyle(fontSize: 15, color: AppColors.textSecondary)),
        const SizedBox(height: 16),
        SectionCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(Fmt.rupees(product.price),
                            style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
                        if (product.hasDiscount) ...[
                          const SizedBox(width: 8),
                          Text(
                            'MRP ${Fmt.rupees(product.mrp)}',
                            style: const TextStyle(
                              color: AppColors.textSecondary,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      product.hasDiscount
                          ? 'You save ${Fmt.rupees(product.savings)} (${product.discountPercent}% off)'
                          : '(Inclusive of all taxes)',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: product.hasDiscount ? AppColors.success : AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              AddToCartButton(product: product, large: true),
            ],
          ),
        ),
        if (product.inStock && product.stock <= 10) ...[
          const SizedBox(height: 10),
          Text(
            'Hurry, only ${product.stock} left!',
            style: const TextStyle(color: AppColors.warning, fontWeight: FontWeight.w700),
          ),
        ],
        const SizedBox(height: 16),
        const _Promises(),
        if (product.highlights.isNotEmpty) ...[
          const SectionHeader(title: 'Highlights'),
          SectionCard(
            child: Column(
              children: [
                for (final h in product.highlights)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.check_circle_rounded, size: 18, color: AppColors.primary),
                        const SizedBox(width: 8),
                        Expanded(child: Text(h)),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
        if ((product.description ?? '').isNotEmpty) ...[
          const SectionHeader(title: 'Product details'),
          Text(product.description!, style: const TextStyle(height: 1.5, color: AppColors.textPrimary)),
        ],
      ],
    );
  }
}

class _Promises extends StatelessWidget {
  const _Promises();

  @override
  Widget build(BuildContext context) {
    const items = [
      (Icons.bolt_rounded, 'Superfast delivery', 'At your door in minutes'),
      (Icons.verified_rounded, 'Best prices', 'Directly from brands'),
      (Icons.autorenew_rounded, 'Easy returns', 'No questions asked'),
    ];
    return Row(
      children: [
        for (final (icon, title, sub) in items)
          Expanded(
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: AppColors.lilac,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Column(
                children: [
                  Icon(icon, color: AppColors.action),
                  const SizedBox(height: 4),
                  Text(title,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                  Text(sub,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary)),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
