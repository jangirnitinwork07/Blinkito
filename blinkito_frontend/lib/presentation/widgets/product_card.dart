import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../core/router/app_router.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../core/utils/responsive.dart';
import '../../data/models/product_model.dart';
import 'add_to_cart_button.dart';
import 'app_network_image.dart';

/// Fixed card height so grids and horizontal lists line up on every screen size.
const double kProductCardHeight = 268;

class ProductCard extends StatelessWidget {
  const ProductCard({super.key, required this.product});

  final ProductModel product;

  @override
  Widget build(BuildContext context) {
    final soldOut = !product.inStock;
    return Material(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: () => context.push(Routes.product(product.id)),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: AppColors.border),
          ),
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 110,
                width: double.infinity,
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Opacity(
                        opacity: soldOut ? 0.45 : 1,
                        child: AppNetworkImage(
                          url: product.imageUrl,
                          fit: BoxFit.cover,
                          borderRadius: AppRadius.sm,
                        ),
                      ),
                    ),
                    if (product.discountPercent > 0)
                      Positioned(top: 0, left: 0, child: DiscountTag(percent: product.discountPercent)),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              EtaBadge(minutes: product.etaMinutes),
              const SizedBox(height: 6),
              SizedBox(
                height: 36,
                child: Text(
                  product.name,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, height: 1.35),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                product.unit,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const Spacer(),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(child: PriceBlock(price: product.price, mrp: product.mrp)),
                  AddToCartButton(product: product),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "₹42  ₹52" with MRP struck through.
class PriceBlock extends StatelessWidget {
  const PriceBlock({super.key, required this.price, required this.mrp, this.large = false});

  final double price;
  final double mrp;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final showMrp = mrp > price;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          Fmt.rupees(price),
          style: TextStyle(fontSize: large ? 22 : 14, fontWeight: FontWeight.w700),
        ),
        if (showMrp)
          Text(
            large ? 'MRP ${Fmt.rupees(mrp)}' : Fmt.rupees(mrp),
            style: TextStyle(
              fontSize: large ? 14 : 12,
              color: AppColors.textSecondary,
              decoration: TextDecoration.lineThrough,
            ),
          ),
      ],
    );
  }
}

class DiscountTag extends StatelessWidget {
  const DiscountTag({super.key, required this.percent});
  final int percent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: const BoxDecoration(
        color: AppColors.primary,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(AppRadius.sm),
          bottomRight: Radius.circular(AppRadius.sm),
        ),
      ),
      child: Text(
        '$percent% OFF',
        style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class EtaBadge extends StatelessWidget {
  const EtaBadge({super.key, required this.minutes, this.large = false});
  final int minutes;
  final bool large;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(horizontal: large ? 10 : 6, vertical: large ? 5 : 2),
      decoration: BoxDecoration(
        color: AppColors.lilac,
        borderRadius: BorderRadius.circular(AppRadius.sm / 2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.timer_outlined, size: large ? 16 : 11, color: AppColors.action),
          const SizedBox(width: 3),
          Text(
            '$minutes MINS',
            style: TextStyle(
              fontSize: large ? 12 : 9,
              fontWeight: FontWeight.w700,
              color: AppColors.action,
            ),
          ),
        ],
      ),
    );
  }
}

/// Responsive product grid as a sliver (2 columns on phones up to 6 on desktop).
class SliverProductGrid extends StatelessWidget {
  const SliverProductGrid({super.key, required this.products});

  final List<ProductModel> products;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final columns = Responsive.gridColumns(context, availableWidth: constraints.crossAxisExtent);
        return SliverGrid(
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            mainAxisExtent: kProductCardHeight,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, i) => ProductCard(product: products[i]),
            childCount: products.length,
          ),
        );
      },
    );
  }
}

/// Horizontal strip of product cards ("Similar products").
class ProductStrip extends StatelessWidget {
  const ProductStrip({super.key, required this.products, this.cardWidth = 160});

  final List<ProductModel> products;
  final double cardWidth;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: kProductCardHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: products.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, i) => SizedBox(width: cardWidth, child: ProductCard(product: products[i])),
      ),
    );
  }
}

/// Skeleton grid while products load.
class SliverProductGridSkeleton extends StatelessWidget {
  const SliverProductGridSkeleton({super.key, this.count = 8});
  final int count;

  @override
  Widget build(BuildContext context) {
    return SliverLayoutBuilder(
      builder: (context, constraints) => SliverGrid(
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: Responsive.gridColumns(context, availableWidth: constraints.crossAxisExtent),
          mainAxisExtent: kProductCardHeight,
          crossAxisSpacing: 10,
          mainAxisSpacing: 10,
        ),
        delegate: SliverChildBuilderDelegate(
          (_, __) => const ShimmerBox(radius: AppRadius.md),
          childCount: count,
        ),
      ),
    );
  }
}
