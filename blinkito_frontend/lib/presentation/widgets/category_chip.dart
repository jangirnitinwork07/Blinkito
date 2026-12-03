import 'package:flutter/material.dart';

import '../../core/theme/app_theme.dart';
import '../../data/models/product_model.dart';
import 'app_network_image.dart';

/// Square image tile + name, used in the Home "Shop by category" grid.
class CategoryTile extends StatelessWidget {
  const CategoryTile({super.key, required this.category, required this.onTap});

  final CategoryModel category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppRadius.md),
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              decoration: BoxDecoration(
                gradient: AppColors.softGradient,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppColors.border),
              ),
              padding: const EdgeInsets.all(6),
              child: AppNetworkImage(url: category.imageUrl, borderRadius: AppRadius.sm),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            category.name,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.25),
          ),
        ],
      ),
    );
  }
}

/// Pill filter chip ("All", "Dairy, Bread & Eggs" ...).
class CategoryChip extends StatelessWidget {
  const CategoryChip({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: Material(
        color: selected ? AppColors.primary : AppColors.surface,
        shape: StadiumBorder(
          side: BorderSide(color: selected ? AppColors.primary : AppColors.border),
        ),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : AppColors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Vertical rail item for the Category screen (Blinkit-style left sidebar).
class CategoryRailItem extends StatelessWidget {
  const CategoryRailItem({
    super.key,
    required this.category,
    required this.selected,
    required this.onTap,
    this.compact = true,
  });

  final CategoryModel category;
  final bool selected;
  final VoidCallback onTap;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        decoration: BoxDecoration(
          color: selected ? AppColors.lilac : Colors.transparent,
          border: Border(
            right: BorderSide(color: selected ? AppColors.primary : Colors.transparent, width: 3),
          ),
        ),
        padding: EdgeInsets.symmetric(vertical: 10, horizontal: compact ? 6 : 12),
        child: compact
            ? Column(
                children: [
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: AppNetworkImage(url: category.imageUrl, borderRadius: 24),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    category.name,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.2,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                      color: selected ? AppColors.action : AppColors.textPrimary,
                    ),
                  ),
                ],
              )
            : Row(
                children: [
                  SizedBox(
                    width: 40,
                    height: 40,
                    child: AppNetworkImage(url: category.imageUrl, borderRadius: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      category.name,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                        color: selected ? AppColors.action : AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}
