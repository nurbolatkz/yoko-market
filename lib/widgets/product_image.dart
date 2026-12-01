import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class ProductImage extends StatelessWidget {
  const ProductImage({
    super.key,
    required this.imageUrl,
    this.background = const Color(0xFFF6F4FB),
    this.cacheWidth = 400,
    this.padding = const EdgeInsets.all(10),
  });

  final String imageUrl;

  /// Behind the photo (product shots have a white background of their own).
  final Color background;

  /// Decode width in pixels — 400 for cards; larger for a full-width photo.
  final int cacheWidth;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    if (imageUrl.isEmpty) {
      return const ProductImagePlaceholder();
    }

    return ColoredBox(
      color: background,
      child: Padding(
        padding: padding,
        child: imageUrl.startsWith('assets/')
            ? Image.asset(
                imageUrl,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const ProductImagePlaceholder(),
              )
            : Image.network(
                imageUrl,
                fit: BoxFit.contain,
                cacheWidth: cacheWidth,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return const ColoredBox(color: AppColors.peachBottom);
                },
                errorBuilder: (_, _, _) => const ProductImagePlaceholder(),
              ),
      ),
    );
  }
}

class ProductImagePlaceholder extends StatelessWidget {
  const ProductImagePlaceholder({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.peachBottom,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(6),
      child: const FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.photo_outlined, size: 38, color: AppColors.navyMuted),
            SizedBox(height: 6),
            Text(
              'Фото скоро',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.navyMuted,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
