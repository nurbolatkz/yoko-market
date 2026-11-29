import 'package:flutter/material.dart';

import '../../models/product_category.dart';
import '../../theme/app_theme.dart';
import '../category_tile.dart';

/// Home categories: up to 4 photo tiles + «Все категории» (client mockup).
class HomeCategoryRow extends StatelessWidget {
  const HomeCategoryRow({
    super.key,
    required this.categories,
    required this.onSelected,
    required this.onSeeAll,
  });

  static const maxTiles = 4;

  final List<ProductCategory> categories;
  final ValueChanged<String> onSelected;
  final VoidCallback onSeeAll;

  @override
  Widget build(BuildContext context) {
    if (categories.isEmpty) return const SizedBox.shrink();
    final visible = categories.take(maxTiles).toList();
    final tiles = <Widget>[
      for (final cat in visible)
        CategoryTile(
          key: Key('home-category-${cat.name}'),
          label: cat.name,
          onTap: () => onSelected(cat.name),
          child: cat.imageUrl != null
              ? CategoryTileImage(url: cat.imageUrl!)
              : const Icon(
                  Icons.category_outlined,
                  color: AppColors.navyMuted,
                  size: 28,
                ),
        ),
      CategoryTile(
        key: const Key('home-category-all'),
        label: 'Все категории',
        onTap: onSeeAll,
        child: const AllCategoriesIcon(),
      ),
    ];
    const gap = AppSpacing.sm;
    return LayoutBuilder(
      builder: (context, constraints) {
        // A label line must fit «Подгузники» without breaking the word;
        // at large text sizes the row scrolls instead of squeezing.
        final scale = MediaQuery.textScalerOf(context).scale(11) / 11;
        final minTile = 66.0 * scale;
        final fitted =
            (constraints.maxWidth - gap * (tiles.length - 1)) / tiles.length;
        if (fitted >= minTile) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(width: gap),
                Expanded(child: tiles[i]),
              ],
            ],
          );
        }
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          clipBehavior: Clip.none,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(width: gap),
                SizedBox(width: minTile, child: tiles[i]),
              ],
            ],
          ),
        );
      },
    );
  }
}
