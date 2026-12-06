import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/product_category.dart';
import '../providers/market_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/category_tile.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/error_state.dart';
import '../widgets/ui/pill_search_field.dart';
import '../widgets/ui/skeleton.dart';
import 'category_products_screen.dart';
import 'product_catalog_screen.dart';

/// Root of the Catalog tab (client mockup 17/18.jpg, YO market style):
/// search over the whole catalogue + a 3-column grid of real categories.
class CategoriesScreen extends StatefulWidget {
  const CategoriesScreen({super.key});

  @override
  State<CategoriesScreen> createState() => _CategoriesScreenState();
}

class _CategoriesScreenState extends State<CategoriesScreen> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openSearch(String query) {
    final q = query.trim();
    if (q.isEmpty) return;
    final market = context.read<MarketProvider>()
      ..setSelectedCategory('All')
      ..setSearchQuery(q);
    market.loadProducts();
    _search.clear();
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const ProductCatalogScreen()));
  }

  void _openAll() {
    final market = context.read<MarketProvider>()
      ..setSelectedCategory('All')
      ..setSearchQuery('');
    market.loadProducts();
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const ProductCatalogScreen()));
  }

  void _openCategory(ProductCategory c) => Navigator.of(context).push(
    MaterialPageRoute(builder: (_) => CategoryProductsScreen(category: c)),
  );

  @override
  Widget build(BuildContext context) {
    final market = context.watch<MarketProvider>();
    final categories = market.categoryObjects;
    final loading = market.catalogLoading && categories.isEmpty;
    final error =
        !market.catalogLoading &&
        market.catalogError != null &&
        categories.isEmpty;

    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: DecoratedBox(
        decoration: const BoxDecoration(gradient: AppGradients.homeBackground),
        child: SafeArea(
          bottom: false,
          child: CustomScrollView(
            key: const Key('categories-scroll'),
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
                sliver: SliverList.list(
                  children: [
                    const SizedBox(
                      height: 44,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Каталог',
                          style: TextStyle(
                            color: AppColors.ink,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    PillSearchField(
                      key: const Key('categories-search'),
                      controller: _search,
                      hint: 'Поиск по всем товарам',
                      onSubmitted: _openSearch,
                    ),
                  ],
                ),
              ),
              if (loading)
                const _GridSkeleton()
              else if (error)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: ErrorState(
                      message: market.catalogError,
                      onRetry: market.retryAll,
                    ),
                  ),
                )
              else if (categories.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    illustration: Illustrations.emptySearch,
                    icon: Icon(
                      Icons.category_outlined,
                      size: 48,
                      color: AppColors.navyMuted,
                    ),
                    headline: 'Категорий пока нет',
                    body: 'Загляните позже — каталог обновляется.',
                  ),
                )
              else
                _CategoryGrid(
                  categories: categories,
                  onAll: _openAll,
                  onCategory: _openCategory,
                ),
              const SliverToBoxAdapter(child: SizedBox(height: 24)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Columns and row height follow the text size, so names never clip.
({int columns, double extent}) _gridMetrics(BuildContext context) {
  const pad = 16.0, gap = 10.0;
  final width = MediaQuery.sizeOf(context).width;
  final scaler = MediaQuery.textScalerOf(context);
  final columns = scaler.scale(12.5) / 12.5 > 1.3 ? 2 : 3;
  final tile = (width - 2 * pad - gap * (columns - 1)) / columns;
  final label = scaler.scale(12.5) * 1.2 * 2;
  return (columns: columns, extent: tile + 6 + label + 6);
}

class _CategoryGrid extends StatelessWidget {
  const _CategoryGrid({
    required this.categories,
    required this.onAll,
    required this.onCategory,
  });

  final List<ProductCategory> categories;
  final VoidCallback onAll;
  final ValueChanged<ProductCategory> onCategory;

  @override
  Widget build(BuildContext context) {
    final m = _gridMetrics(context);
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid.builder(
        itemCount: categories.length + 1,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: m.columns,
          crossAxisSpacing: 10,
          mainAxisSpacing: 8,
          mainAxisExtent: m.extent,
        ),
        itemBuilder: (context, i) {
          if (i == 0) {
            return CategoryTile(
              key: const Key('catalog-all-products'),
              label: 'Все товары',
              labelSize: 12.5,
              onTap: onAll,
              child: const AllCategoriesIcon(),
            );
          }
          final c = categories[i - 1];
          return CategoryTile(
            key: Key('catalog-category-${c.name}'),
            label: c.name,
            labelSize: 12.5,
            onTap: () => onCategory(c),
            child: c.imageUrl != null
                ? CategoryTileImage(url: c.imageUrl!)
                : const Icon(
                    Icons.category_outlined,
                    color: AppColors.navyMuted,
                    size: 30,
                  ),
          );
        },
      ),
    );
  }
}

class _GridSkeleton extends StatelessWidget {
  const _GridSkeleton();

  @override
  Widget build(BuildContext context) {
    final m = _gridMetrics(context);
    return SliverPadding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      sliver: SliverGrid.builder(
        itemCount: 9,
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: m.columns,
          crossAxisSpacing: 10,
          mainAxisSpacing: 8,
          mainAxisExtent: m.extent,
        ),
        itemBuilder: (_, _) => const Column(
          children: [
            AspectRatio(
              aspectRatio: 1,
              child: Skeleton(height: double.infinity, radius: AppRadii.image),
            ),
            SizedBox(height: 8),
            Skeleton(height: 12, width: 64, radius: 4),
          ],
        ),
      ),
    );
  }
}
