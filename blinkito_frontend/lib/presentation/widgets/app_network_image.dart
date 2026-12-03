import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../../core/theme/app_theme.dart';

/// Network image with a shimmer while loading and a friendly fallback when the URL is
/// missing or broken (some seed images may 404).
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    super.key,
    required this.url,
    this.fit = BoxFit.cover,
    this.width,
    this.height,
    this.borderRadius = 0,
    this.fallbackIcon = Icons.shopping_basket_outlined,
  });

  final String? url;
  final BoxFit fit;
  final double? width;
  final double? height;
  final double borderRadius;
  final IconData fallbackIcon;

  @override
  Widget build(BuildContext context) {
    final Widget image = (url == null || url!.isEmpty)
        ? _fallback()
        : CachedNetworkImage(
            imageUrl: url!,
            fit: fit,
            width: width,
            height: height,
            fadeInDuration: const Duration(milliseconds: 200),
            placeholder: (context, _) => ShimmerBox(width: width, height: height),
            errorWidget: (context, _, __) => _fallback(),
          );
    if (borderRadius == 0) return image;
    return ClipRRect(borderRadius: BorderRadius.circular(borderRadius), child: image);
  }

  Widget _fallback() => Container(
        width: width,
        height: height,
        color: AppColors.lilac,
        alignment: Alignment.center,
        child: Icon(fallbackIcon, color: AppColors.primaryLight, size: 32),
      );
}

/// Lavender shimmer rectangle used for loading skeletons.
class ShimmerBox extends StatelessWidget {
  const ShimmerBox({super.key, this.width, this.height, this.radius = 0});

  final double? width;
  final double? height;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: AppColors.lilac,
      highlightColor: Colors.white,
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: AppColors.lilac,
          borderRadius: BorderRadius.circular(radius),
        ),
      ),
    );
  }
}
