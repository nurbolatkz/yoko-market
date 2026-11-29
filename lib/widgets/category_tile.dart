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
    required this.child,
  });

  final String label;
  final VoidCallback onTap;
  final Widget child;

  /// 11 on the Home row, 12.5 in the Catalog grid.
  final double labelSize;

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
                    color: AppColors.brandOrange.withValues(alpha: 0.10),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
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
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.ink,
              fontSize: labelSize,
              height: 1.2,
              letterSpacing: -0.1,
              fontWeight: FontWeight.w600,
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
    // Catalog photos are 602×602 on white with the product taking 67–87 %
    // of the frame and ≥6.8 % white margin on every side. A uniform 1.12
    // zoom trims only white margin, so every product keeps its full shape
    // and the tiles read at one visual scale.
    return LayoutBuilder(
      builder: (context, c) => Transform.scale(
        scale: 1.12,
        child: Image(
          image: appImageProviderSized(
            url,
            (c.maxWidth * MediaQuery.devicePixelRatioOf(context)).ceil().clamp(
              64,
              512,
            ),
          ),
          fit: BoxFit.cover,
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
