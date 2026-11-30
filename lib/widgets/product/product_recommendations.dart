import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/product.dart';
import '../../providers/market_provider.dart';
import '../../theme/app_theme.dart';
import '../connected_product_card.dart';
import '../ui/skeleton.dart';

/// «Вас могут заинтересовать» (client mockup): other products of the same
/// category in popularity order, as a horizontal row of product cards.
/// Hidden when there is nothing to show or loading fails — it is a bonus
/// section, not something the shopper came for.
class ProductRecommendations extends StatefulWidget {
  const ProductRecommendations({super.key, required this.product});

  final Product product;

  @override
  State<ProductRecommendations> createState() => _ProductRecommendationsState();
}

class _ProductRecommendationsState extends State<ProductRecommendations> {
  List<Product>? _items;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final p = widget.product;
    if (p.category.isEmpty) {
      setState(() => _items = const []);
      return;
    }
    try {
      final all = await context.read<MarketProvider>().fetchCategoryProducts(
        p.category,
      );
      if (!mounted) return;
      // Same line first, then the rest of the category.
      final others = all.where((x) => x.id != p.id).toList();
      final sameLine = others
          .where(
            (x) => p.subcategory.isNotEmpty && x.subcategory == p.subcategory,
          )
          .toList();
      final rest = others.where((x) => !sameLine.contains(x));
      setState(() => _items = [...sameLine, ...rest].take(8).toList());
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (_failed || (items != null && items.isEmpty)) {
      return const SizedBox.shrink();
    }
    final width = (MediaQuery.sizeOf(context).width - 16 * 2 - 12) / 2.3;
    final scale = MediaQuery.textScalerOf(context).scale(13) / 13;
    final height = width / 0.6 + (scale - 1) * 80;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Вас могут заинтересовать',
            style: TextStyle(
              color: AppColors.ink,
              fontSize: 19,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        SizedBox(
          height: height,
          child: ListView.separated(
            key: const Key('detail-recommendations'),
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: items?.length ?? 3,
            separatorBuilder: (_, _) => const SizedBox(width: 12),
            itemBuilder: (_, i) => SizedBox(
              width: width,
              child: items == null
                  ? const Skeleton(
                      height: double.infinity,
                      radius: AppRadii.card,
                    )
                  : ConnectedProductCard(
                      product: items[i],
                      imageKeyPrefix: 'detail-rec',
                    ),
            ),
          ),
        ),
      ],
    );
  }
}
