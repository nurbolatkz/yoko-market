import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/catalog_query.dart';
import '../models/product.dart';
import '../models/product_category.dart';
import '../providers/market_provider.dart';
import '../theme/app_theme.dart';
import '../utils/dio_error.dart';
import '../utils/format.dart';
import '../widgets/catalog/catalog_filter_sheet.dart';
import '../widgets/catalog/catalog_sort_button.dart';
import '../widgets/connected_product_card.dart';
import '../widgets/ui/app_product_card.dart';
import '../widgets/ui/brand_chip.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/error_state.dart';
import '../widgets/ui/pill_search_field.dart';
import '../widgets/ui/skeleton.dart';

/// Products of one category (client mockup «Подгузники и Трусики», YO
/// market style): product-line chips, sort menu, filter sheet, search inside
/// the category.
///
/// Sorting and filtering run on the client over the category's products
/// (`/products?category=`) until the API offers sort/filter parameters and
/// `/products/facets` — see API_CONTRACT.md.
class CategoryProductsScreen extends StatefulWidget {
  const CategoryProductsScreen({super.key, required this.category});

  final ProductCategory category;

  @override
  State<CategoryProductsScreen> createState() => _CategoryProductsScreenState();
}

class _CategoryProductsScreenState extends State<CategoryProductsScreen> {
  List<Product>? _all;
  String? _error;
  bool _loading = true;
  CatalogQuery _q = const CatalogQuery();
  bool _searching = false;
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final products = await context
          .read<MarketProvider>()
          .fetchCategoryProducts(widget.category.name);
      if (!mounted) return;
      setState(() {
        _all = products;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = networkErrorMessage(e);
        _loading = false;
      });
    }
  }

  CatalogFacets get _facets => CatalogFacets.from(
    _all ?? const [],
    categoryOrder: widget.category.subcategories,
  );

  void _setQuery(CatalogQuery q) => setState(() => _q = q);

  Future<void> _openFilter() async {
    final all = _all ?? const <Product>[];
    final next = await showCatalogFilterSheet(
      context,
      query: _q,
      facets: _facets,
      countFor: (q) => q.apply(all).length,
    );
    if (next != null) _setQuery(next);
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) {
        _search.clear();
        _q = _q.copyWith(search: '');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.category.name;
    final all = _all;
    final visible = all == null ? const <Product>[] : _q.apply(all);
    final facets = _facets;

    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Header: back · title / search · search toggle ──────────
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
              child: SizedBox(
                height: 52,
                child: Row(
                  children: [
                    IconButton(
                      tooltip: 'Назад',
                      icon: const Icon(Icons.arrow_back_ios_new_rounded),
                      color: AppColors.ink,
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                    Expanded(
                      child: _searching
                          ? PillSearchField(
                              key: const Key('category-search'),
                              controller: _search,
                              autofocus: true,
                              hint: 'Поиск в «$name»',
                              onChanged: (v) =>
                                  _setQuery(_q.copyWith(search: v)),
                            )
                          : Text(
                              name,
                              key: const Key('category-title'),
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: AppColors.ink,
                                fontSize: 19,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                    ),
                    IconButton(
                      key: const Key('category-search-toggle'),
                      tooltip: _searching
                          ? 'Закрыть поиск'
                          : 'Поиск в категории',
                      icon: Icon(
                        _searching ? Icons.close_rounded : Icons.search_rounded,
                      ),
                      color: AppColors.ink,
                      onPressed: _toggleSearch,
                    ),
                  ],
                ),
              ),
            ),
            if (all != null && facets.subcategories.isNotEmpty)
              SizedBox(
                height: 48,
                child: ListView(
                  key: const Key('category-lines'),
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final line in [null, ...facets.subcategories]) ...[
                      BrandChip(
                        key: Key('line-${line ?? 'all'}'),
                        label: line ?? 'Все',
                        selected: _q.subcategory == line,
                        onTap: () =>
                            _setQuery(_q.copyWith(subcategory: () => line)),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                    ],
                  ],
                ),
              ),
            if (all != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 6),
                child: _Toolbar(
                  count: visible.length,
                  sort: CatalogSortButton(
                    value: _q.sort,
                    onChanged: (s) => _setQuery(_q.copyWith(sort: s)),
                  ),
                  filter: CatalogToolButton(
                    key: const Key('category-filter'),
                    icon: Icons.tune_rounded,
                    label: 'Фильтр',
                    badge: _q.activeFilterCount,
                    onTap: _openFilter,
                  ),
                ),
              ),
            Expanded(child: _body(all, visible)),
          ],
        ),
      ),
    );
  }

  Widget _body(List<Product>? all, List<Product> visible) {
    if (_loading) return const ProductGridSkeleton();
    if (_error != null) {
      return Center(
        child: ErrorState(message: _error, onRetry: _load),
      );
    }
    if (all == null || all.isEmpty) {
      return const SingleChildScrollView(
        child: EmptyState(
          illustration: Illustrations.emptySearch,
          icon: Icon(
            Icons.inventory_2_outlined,
            size: 48,
            color: AppColors.navyMuted,
          ),
          headline: 'Здесь пока пусто',
          body: 'В этой категории ещё нет товаров.',
        ),
      );
    }
    if (visible.isEmpty) {
      return SingleChildScrollView(
        child: EmptyState(
          illustration: Illustrations.emptySearch,
          icon: const Icon(
            Icons.search_off_rounded,
            size: 48,
            color: AppColors.navyMuted,
          ),
          headline: 'Ничего не найдено',
          body: 'Попробуйте другую линейку или измените фильтр.',
          actionLabel: 'Сбросить фильтры',
          onAction: () {
            _search.clear();
            _setQuery(_q.clearFilters());
          },
        ),
      );
    }
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedSwitcher(
      // Crossfade only — the grid never slides when filters change.
      duration: reduce ? Duration.zero : const Duration(milliseconds: 150),
      child: GridView.builder(
        key: ValueKey(
          Object.hash(
            _q.sort,
            _q.subcategory,
            Object.hashAllUnordered(_q.sizes),
            _q.inStockOnly,
            _q.priceMin,
            _q.priceMax,
            _q.search,
          ),
        ),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          crossAxisSpacing: 12,
          mainAxisSpacing: 12,
          mainAxisExtent: productCardExtent(context),
        ),
        itemCount: visible.length,
        itemBuilder: (_, i) => ConnectedProductCard(
          product: visible[i],
          imageKeyPrefix: 'category',
        ),
      ),
    );
  }
}

/// «8 товаров · ⇅ Популярные · Фильтр» on one line; the count moves to its
/// own line at large text sizes instead of squeezing the buttons.
class _Toolbar extends StatelessWidget {
  const _Toolbar({
    required this.count,
    required this.sort,
    required this.filter,
  });

  final int count;
  final Widget sort;
  final Widget filter;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      '$count ${pluralRu(count, 'товар', 'товара', 'товаров')}',
      key: const Key('category-count'),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        color: AppColors.navyMuted,
        fontSize: 13.5,
        fontWeight: FontWeight.w600,
      ),
    );
    final large = MediaQuery.textScalerOf(context).scale(13.5) / 13.5 > 1.3;
    final buttons = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: sort),
        const SizedBox(width: AppSpacing.sm),
        filter,
      ],
    );
    if (large) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [label, buttons],
      );
    }
    return Row(
      children: [
        Expanded(child: label),
        const SizedBox(width: AppSpacing.sm),
        Flexible(flex: 3, child: buttons),
      ],
    );
  }
}

/// Height of a 2-column product card: the 0.6 aspect of the Home grid,
/// plus room for larger text.
double productCardExtent(BuildContext context) {
  final width = MediaQuery.sizeOf(context).width;
  final card = (width - 2 * 16 - 12) / 2;
  return AppProductCard.heightFor(context, card);
}

class ProductGridSkeleton extends StatelessWidget {
  const ProductGridSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        mainAxisExtent: productCardExtent(context),
      ),
      itemCount: 4,
      itemBuilder: (_, _) =>
          const Skeleton(height: double.infinity, radius: AppRadii.card),
    );
  }
}
