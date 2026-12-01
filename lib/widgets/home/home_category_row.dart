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
          maxLines: null,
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
        maxLines: null,
        onTap: onSeeAll,
        child: const AllCategoriesIcon(),
      ),
    ];
    const gap = 10.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scaler = MediaQuery.textScalerOf(context);
        final dir = Directionality.of(context);
        final style = DefaultTextStyle.of(context).style.merge(
          const TextStyle(fontSize: _labelSize, fontWeight: FontWeight.w500),
        );
        double measure(String text, {double? maxWidth}) {
          final tp = TextPainter(
            text: TextSpan(text: text, style: style.copyWith(height: 1.2)),
            textScaler: scaler,
            textDirection: dir,
            textAlign: TextAlign.center,
          )..layout(maxWidth: maxWidth ?? double.infinity);
          final v = maxWidth == null ? tp.width : tp.height;
          tp.dispose();
          return v;
        }

        // 76–88 pt tiles (prominent photos), scrolling horizontally — not
        // squeezed into five columns. A tile is never narrower than the
        // longest single word, so no word is split at any text size.
        final labels = [...visible.map((c) => c.name), 'Все категории'];
        final base = (constraints.maxWidth / 4.6).clamp(76.0, 88.0);
        var longestWord = 0.0;
        for (final label in labels) {
          for (final word in label.split(RegExp(r'\s+'))) {
            final w = measure(word);
            if (w > longestWord) longestWord = w;
          }
        }
        final side = (longestWord + 8 > base ? longestWord + 8 : base).clamp(
          76.0,
          180.0,
        );
        // Row height from the tallest real label (natural wrapping).
        var labelHeight = 0.0;
        for (final label in labels) {
          final h = measure(label, maxWidth: side);
          if (h > labelHeight) labelHeight = h;
        }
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
