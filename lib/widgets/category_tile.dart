import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../utils/app_image.dart';
import 'ui/pressable_scale.dart';

/// Category tile used on Home and in the Catalog grid: white square with the
/// catalog photo at one visual scale, name below (2 lines max).
class CategoryTile extends StatelessWidget {
  const CategoryTile({
    super.key,
    required this.label,
    required this.onTap,
    this.labelSize = 11,
    this.maxLines = 2,
    required this.child,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;

  /// 12 on the Home row, 12.5 in the Catalog grid.
  final double labelSize;

  /// 2 in the fixed-height Catalog grid; null on Home, where the row is
  /// measured to fit every label in full.
  final int? maxLines;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      semanticLabel: label,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              // White matches the white backdrop of the catalog photos.
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadii.imageBorder,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.brandOrange.withValues(alpha: 0.06),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              alignment: Alignment.center,
              child: child,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: maxLines,
            overflow: maxLines == null ? null : TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.ink,
              fontSize: labelSize,
              height: 1.2,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class CategoryTileImage extends StatelessWidget {
  const CategoryTileImage({super.key, required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    // Product photos are shown whole (BoxFit.contain) with a small inset,
    // so no product is cropped and every tile reads at the same scale.
    return LayoutBuilder(
      builder: (context, c) => Padding(
        padding: EdgeInsets.all(c.maxWidth * 0.04),
        child: Image(
          image: appImageProviderSized(
            url,
            (c.maxWidth * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(
              64,
              512,
            ),
          ),
          fit: BoxFit.contain,
          width: double.infinity,
          height: double.infinity,
          excludeFromSemantics: true,
          errorBuilder: (_, _, _) => const Icon(
            Icons.category_outlined,
            color: AppColors.navyMuted,
            size: 28,
          ),
        ),
      ),
    );
  }
}

/// Four rounded squares in the brand gradient (mockup «Все категории»).
class AllCategoriesIcon extends StatelessWidget {
  const AllCategoriesIcon({super.key});

  @override
  Widget build(BuildContext context) {
    Widget square() => Container(
      decoration: const BoxDecoration(
        gradient: AppGradients.brand,
        borderRadius: BorderRadius.all(Radius.circular(6)),
      ),
    );
    return FractionallySizedBox(
      widthFactor: 0.56,
      heightFactor: 0.56,
      child: GridView.count(
        crossAxisCount: 2,
        mainAxisSpacing: 4,
        crossAxisSpacing: 4,
        physics: const NeverScrollableScrollPhysics(),
        padding: EdgeInsets.zero,
        children: [square(), square(), square(), square()],
      ),
    );
  }
}
