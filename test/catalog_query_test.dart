import 'package:flutter_test/flutter_test.dart';
import 'package:yokomarket/models/catalog_query.dart';
import 'package:yokomarket/models/product.dart';

Product _p(
  String id,
  double price, {
  String sub = '',
  String size = '',
  bool isNew = false,
  int stock = 5,
  String title = '',
}) =>
    Product(
      id: id,
      title: title.isEmpty ? 'Товар $id' : title,
      description: '',
      price: price,
      imageUrl: '',
      category: 'Подгузники',
      packageInfo: size,
      subcategory: sub,
      size: size,
      isNew: isNew,
      inStock: stock > 0,
      stockQuantity: stock,
    );

void main() {
  // Popularity order as returned by the backend.
  final items = [
    _p('a', 6585, sub: 'COMFORT', size: 'L'),
    _p('b', 2340, sub: 'COMFORT MINI', size: 'M', isNew: true),
    _p('c', 8008, sub: 'PREMIUM', size: 'S', stock: 0),
    _p('d', 2340, sub: 'COMFORT MINI', size: 'S', title: 'Альфа'),
    _p('e', 8008, sub: 'PREMIUM', size: 'XL', isNew: true),
  ];
  List<String> ids(List<Product> l) => l.map((p) => p.id).toList();

  test('popular keeps backend order', () {
    expect(ids(const CatalogQuery().apply(items)), ['a', 'b', 'c', 'd', 'e']);
  });

  test('price sorts are stable on ties (popularity order kept)', () {
    expect(ids(const CatalogQuery(sort: CatalogSort.priceAsc).apply(items)),
        ['b', 'd', 'a', 'c', 'e']);
    expect(ids(const CatalogQuery(sort: CatalogSort.priceDesc).apply(items)),
        ['c', 'e', 'a', 'b', 'd']);
  });

  test('new first, then popularity', () {
    expect(ids(const CatalogQuery(sort: CatalogSort.newFirst).apply(items)),
        ['b', 'e', 'a', 'c', 'd']);
  });

  test('filters combine with AND', () {
    final q = const CatalogQuery().copyWith(
      subcategory: () => 'COMFORT MINI',
      sizes: {'S'},
    );
    expect(ids(q.apply(items)), ['d']);
    expect(ids(const CatalogQuery(inStockOnly: true).apply(items)),
        ['a', 'b', 'd', 'e']);
    expect(ids(const CatalogQuery(priceMin: 3000, priceMax: 7000).apply(items)),
        ['a']);
    expect(ids(const CatalogQuery(search: 'альф').apply(items)), ['d']);
  });

  test('filter badge counts sheet filters, not the chip or sort', () {
    final q = const CatalogQuery(
      sort: CatalogSort.priceAsc,
      subcategory: 'PREMIUM',
      sizes: {'S', 'M'},
      inStockOnly: true,
      priceMin: 1000,
    );
    expect(q.activeFilterCount, 3);
    final cleared = q.clearFilters();
    expect(cleared.activeFilterCount, 0);
    expect(cleared.sort, CatalogSort.priceAsc);
    expect(cleared.subcategory, 'PREMIUM');
  });

  test('facets: category order, clothing size order, price range', () {
    final f = CatalogFacets.from(
      items,
      categoryOrder: ['SOFT CARE', 'COMFORT MINI', 'COMFORT', 'PREMIUM'],
    );
    expect(f.subcategories, ['COMFORT MINI', 'COMFORT', 'PREMIUM']);
    expect(f.sizes, ['S', 'M', 'L', 'XL']);
    expect(f.priceMin, 2340);
    expect(f.priceMax, 8008);
  });

  test('facets of an empty list', () {
    final f = CatalogFacets.from(const []);
    expect(f.subcategories, isEmpty);
    expect(f.priceMin, isNull);
  });
}
