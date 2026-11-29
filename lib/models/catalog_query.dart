import 'product.dart';

/// Sort options of the category screen (sort menu order).
enum CatalogSort {
  popular('Популярные', 'Популярные'),
  priceAsc('Сначала дешевле', 'Дешевле'),
  priceDesc('Сначала дороже', 'Дороже'),
  newFirst('Новинки', 'Новинки'),
  name('По названию', 'По названию');

  const CatalogSort(this.label, this.shortLabel);

  /// Menu item text.
  final String label;

  /// Text on the sort button (keeps the toolbar on one line).
  final String shortLabel;
}

/// What the shopper picked on the category screen.
///
/// Applied on the client to the category's products for now; when the API
/// gains `sort`, `subcategory`, `size`, `in_stock`, `price_min/max` and
/// `/products/facets` (see API_CONTRACT.md), the same object maps to query
/// parameters.
class CatalogQuery {
  const CatalogQuery({
    this.sort = CatalogSort.popular,
    this.subcategory,
    this.sizes = const {},
    this.inStockOnly = false,
    this.priceMin,
    this.priceMax,
    this.search = '',
  });

  final CatalogSort sort;

  /// Selected product line chip; null = «Все».
  final String? subcategory;
  final Set<String> sizes;
  final bool inStockOnly;
  final int? priceMin;
  final int? priceMax;
  final String search;

  /// Filters set in the filter sheet (the badge on «Фильтр»).
  int get activeFilterCount =>
      (sizes.isNotEmpty ? 1 : 0) +
      (inStockOnly ? 1 : 0) +
      (priceMin != null || priceMax != null ? 1 : 0);

  bool get isFiltered =>
      subcategory != null || activeFilterCount > 0 || search.trim().isNotEmpty;

  CatalogQuery copyWith({
    CatalogSort? sort,
    String? Function()? subcategory,
    Set<String>? sizes,
    bool? inStockOnly,
    int? Function()? priceMin,
    int? Function()? priceMax,
    String? search,
  }) =>
      CatalogQuery(
        sort: sort ?? this.sort,
        subcategory: subcategory != null ? subcategory() : this.subcategory,
        sizes: sizes ?? this.sizes,
        inStockOnly: inStockOnly ?? this.inStockOnly,
        priceMin: priceMin != null ? priceMin() : this.priceMin,
        priceMax: priceMax != null ? priceMax() : this.priceMax,
        search: search ?? this.search,
      );

  /// Same sort and chip; filter-sheet values and search cleared.
  CatalogQuery clearFilters() =>
      CatalogQuery(sort: sort, subcategory: subcategory);

  /// Filters and sorts [products] (given in the backend's popularity order).
  List<Product> apply(List<Product> products) {
    final q = search.trim().toLowerCase();
    final result = products.where((p) {
      if (subcategory != null && p.subcategory != subcategory) return false;
      if (sizes.isNotEmpty && !sizes.contains(p.size)) return false;
      if (inStockOnly && !p.inStock) return false;
      if (priceMin != null && p.price < priceMin!) return false;
      if (priceMax != null && p.price > priceMax!) return false;
      if (q.isNotEmpty && !p.title.toLowerCase().contains(q)) return false;
      return true;
    }).toList();

    // List.sort is not stable — keep the incoming (popularity) order on ties.
    final order = {for (var i = 0; i < products.length; i++) products[i].id: i};
    int byPopularity(Product a, Product b) =>
        (order[a.id] ?? 0).compareTo(order[b.id] ?? 0);
    switch (sort) {
      case CatalogSort.popular:
        break;
      case CatalogSort.priceAsc:
        result.sort((a, b) {
          final c = a.price.compareTo(b.price);
          return c != 0 ? c : byPopularity(a, b);
        });
      case CatalogSort.priceDesc:
        result.sort((a, b) {
          final c = b.price.compareTo(a.price);
          return c != 0 ? c : byPopularity(a, b);
        });
      case CatalogSort.newFirst:
        result.sort((a, b) {
          if (a.isNew != b.isNew) return a.isNew ? -1 : 1;
          return byPopularity(a, b);
        });
      case CatalogSort.name:
        result.sort((a, b) =>
            a.title.toLowerCase().compareTo(b.title.toLowerCase()));
    }
    return result;
  }
}

/// Options available in a category, computed from its products — so chips
/// and filter values never offer something that would show zero results.
class CatalogFacets {
  const CatalogFacets({
    required this.subcategories,
    required this.sizes,
    required this.priceMin,
    required this.priceMax,
  });

  /// In the category's own order when known, then any extra lines found.
  final List<String> subcategories;

  /// Sorted in clothing order (XS, S, M, L, XL, XXL…), unknown codes last.
  final List<String> sizes;
  final int? priceMin;
  final int? priceMax;

  static const _sizeOrder = [
    'XXS', 'XS', 'S', 'M', 'L', 'XL', 'XXL', 'XXXL', //
  ];

  factory CatalogFacets.from(
    List<Product> products, {
    List<String> categoryOrder = const [],
  }) {
    final subs = <String>{
      for (final p in products)
        if (p.subcategory.isNotEmpty) p.subcategory,
    };
    final orderedSubs = [
      ...categoryOrder.where(subs.contains),
      ...subs.where((s) => !categoryOrder.contains(s)),
    ];
    final sizes = <String>{
      for (final p in products)
        if (p.size.isNotEmpty) p.size,
    }.toList()
      ..sort((a, b) {
        final ia = _sizeOrder.indexOf(a.toUpperCase());
        final ib = _sizeOrder.indexOf(b.toUpperCase());
        if (ia == -1 && ib == -1) return a.compareTo(b);
        if (ia == -1) return 1;
        if (ib == -1) return -1;
        return ia.compareTo(ib);
      });
    final prices = products.map((p) => p.price.round()).toList()..sort();
    return CatalogFacets(
      subcategories: orderedSubs,
      sizes: sizes,
      priceMin: prices.isEmpty ? null : prices.first,
      priceMax: prices.isEmpty ? null : prices.last,
    );
  }
}
