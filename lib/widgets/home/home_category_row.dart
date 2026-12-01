import 'package:flutter/material.dart';

import '../../models/product_category.dart';
import '../../theme/app_theme.dart';
import '../category_tile.dart';

/// Home categories (HIG › Collections): a horizontal list of equal tiles —
/// same image container for every category, product photo shown whole
/// (`BoxFit.contain`), name on up to two lines below, the whole tile
/// tappable. «Все категории» closes the list.
class HomeCategoryRow extends StatelessWidget {
  const HomeCategoryRow({
    super.key,
    required this.categories,
    required this.onSelected,
    required this.onSeeAll,
  });

  static const maxTiles = 8;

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
          labelSize: _labelSize,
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
        labelSize: _labelSize,
        onTap: onSeeAll,
        child: const AllCategoriesIcon(),
      ),
    ];
    const gap = AppSpacing.sm;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaler = MediaQuery.textScalerOf(context);
        // Five tiles across a phone (the client mockup), 64–84 pt — but
        // never narrower than the longest single word of any label, so
        // «Подгузники» is never broken mid-word at any text size.
        final fitted = (constraints.maxWidth - gap * 4) / 5;
        final base = fitted.clamp(64.0, 84.0);
        final style = DefaultTextStyle.of(context).style.merge(
          const TextStyle(fontSize: _labelSize, fontWeight: FontWeight.w500),
        );
        var longestWord = 0.0;
        for (final label in [...visible.map((c) => c.name), 'категории']) {
          for (final word in label.split(RegExp(r'\s+'))) {
            final tp = TextPainter(
              text: TextSpan(text: word, style: style),
              textScaler: scaler,
              textDirection: Directionality.of(context),
              maxLines: 1,
            )..layout();
            if (tp.width > longestWord) longestWord = tp.width;
            tp.dispose();
          }
        }
        final side = longestWord + 6 > base
            ? (longestWord + 6).clamp(base, 160.0)
            : base;
        final labelHeight = scaler.scale(_labelSize) * 1.2 * 2;
        return SizedBox(
          height: side + 6 + labelHeight + 4,
          child: ListView.separated(
            key: const Key('home-categories'),
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: tiles.length,
            separatorBuilder: (_, _) => const SizedBox(width: gap),
            itemBuilder: (_, i) => SizedBox(width: side, child: tiles[i]),
          ),
        );
      },
    );
  }
}

const double _labelSize = 12;
