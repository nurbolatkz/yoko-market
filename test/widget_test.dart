import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/main.dart';
import 'package:yokomarket/models/banner_item.dart';
import 'package:yokomarket/models/product.dart';
import 'package:yokomarket/models/product_category.dart';
import 'package:yokomarket/providers/market_provider.dart';
import 'package:yokomarket/services/catalog_api.dart';
import 'package:yokomarket/widgets/product_image.dart';

void main() {
  test('Product parses the confirmed Django catalog fields', () {
    final product = Product.fromApiJson({
      'id': 'api-id',
      'name': 'YokoSun Premium',
      'description': 'Описание',
      'size': 'M',
      'price': 5990,
      'promo_price': 5490,
      'category': 'Подгузники',
      'stock_qty': 12,
      'is_active': true,
      'rating': 4.8,
      'hero_url': '/media/product.png',
      'images': <dynamic>[],
    });

    expect(product.id, 'api-id');
    expect(product.title, 'YokoSun Premium');
    expect(product.price, 5490);
    expect(product.packageInfo, 'M');
    expect(product.inStock, isTrue);
    expect(product.stockQuantity, 12);
    expect(product.imageUrl, contains('/media/product.png'));
  });

  testWidgets('YokoMarket app smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await _pumpTestApp(tester);

    // Search bar is present on the Home tab.
    expect(find.byKey(const Key('home-search')), findsOneWidget);
    expect(find.bySemanticsLabel('YO market'), findsOneWidget);
  });

  testWidgets('Home and Catalog use the same product image URL', (
    WidgetTester tester,
  ) async {
    await _pumpTestApp(tester);

    final homeScroll = find.byKey(const Key('home-scroll'));
    for (var index = 0; index < 10; index++) {
      await tester.drag(homeScroll, const Offset(0, -250));
      await tester.pump();
      if (find
          .byKey(const Key('home-row-product-image-p1'))
          .evaluate()
          .isNotEmpty) {
        break;
      }
    }
    // «Популярные товары» row on Home.
    final homeImage = tester.widget<ProductImage>(
      find.byKey(const Key('home-row-product-image-p1')),
    );

    await tester.tap(find.byKey(const Key('nav-Каталог')));
    await tester.pumpAndSettle();
    // Catalog tab opens on the category grid; «Все товары» lists products.
    await tester.tap(find.byKey(const Key('catalog-all-products')));
    await tester.pumpAndSettle();

    final catalogImage = tester.widget<ProductImage>(
      find.byKey(const Key('catalog-product-image-p1')),
    );
    expect(homeImage.imageUrl, isNotEmpty);
    expect(catalogImage.imageUrl, homeImage.imageUrl);
  });

  testWidgets('Home scroll reaches the end and returns to top', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _pumpTestApp(tester);

    expect(tester.takeException(), isNull);
    expect(find.text('Главная'), findsOneWidget);
    expect(find.text('Подгузники'), findsOneWidget);

    final homeScroll = find.byKey(const Key('home-scroll'));
    // Home is a short page now (rows of up to 8 cards, no full grid) —
    // scroll until its last element, «Смотреть все товары», is visible.
    var endFound = false;
    for (var i = 0; i < 20 && !endFound; i++) {
      await tester.drag(homeScroll, const Offset(0, -300));
      await tester.pump();
      endFound = find.byKey(const Key('home-all-products')).evaluate().isNotEmpty;
    }
    expect(endFound, isTrue, reason: '«Смотреть все товары» should scroll into view');
    expect(tester.takeException(), isNull);

    // Scroll back to top — search bar and city pill must reappear.
    for (var i = 0; i < 20; i++) {
      await tester.drag(homeScroll, const Offset(0, 300));
      await tester.pump();
      if (find.byKey(const Key('home-search')).evaluate().isNotEmpty) break;
    }

    // All the way back to the top (the header sits above the search bar).
    await tester.drag(homeScroll, const Offset(0, 1000));
    await tester.pumpAndSettle();

    // Search bar is present on Home tab.
    expect(find.byKey(const Key('home-search')), findsOneWidget);
    expect(find.bySemanticsLabel('YO market'), findsOneWidget);
  });

  testWidgets('Catalog filters, scrolls, and updates cart on a small phone', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await _pumpTestApp(tester);
    await tester.tap(find.byKey(const Key('nav-Каталог')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('catalog-all-products')));
    await tester.pumpAndSettle();

    expect(find.text('8 товаров'), findsOneWidget);
    expect(find.text('Фото скоро'), findsWidgets);
    expect(tester.takeException(), isNull);

    await tester.tap(find.byKey(const Key('add-p1')));
    await tester.pump();
    expect(find.text('1'), findsWidgets);

    await tester.enterText(
      find.byKey(const Key('catalog-search')),
      'нет такого',
    );
    // Catalog search is debounced (350 ms) — wait it out explicitly.
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();
    expect(find.text('Ничего не найдено'), findsOneWidget);

    await tester.tap(find.text('Сбросить фильтры'));
    await tester.pumpAndSettle();
    expect(find.text('8 товаров'), findsOneWidget);

    final grid = find.byKey(const Key('catalog-grid'));
    for (var index = 0; index < 4; index++) {
      await tester.drag(grid, const Offset(0, -300));
      await tester.pump();
    }

    expect(find.textContaining('Одноразовые пеленки'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home category opens Catalog with the category selected', (
    WidgetTester tester,
  ) async {
    await _pumpTestApp(tester);

    await tester.tap(find.byKey(const Key('home-category-Салфетки')));
    await tester.pumpAndSettle();

    expect(find.text('Каталог'), findsWidgets);
    expect(find.text('1 товар'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Future<void> _pumpTestApp(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  await tester.pumpWidget(
    YokoMarketApp(
      marketProvider: MarketProvider(
        catalogDataSource: _FakeCatalogDataSource(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

class _FakeCatalogDataSource implements CatalogDataSource {
  final List<Product> _products = List.generate(8, (index) {
    final number = index + 1;
    final isWipes = number == 4;
    return Product(
      id: 'p$number',
      title: number == 8
          ? 'Одноразовые пеленки'
          : isWipes
          ? 'Влажные салфетки Aura'
          : 'Подгузники YokoSun $number',
      description: 'Тестовый товар API',
      price: 1000 + number * 100,
      imageUrl: number == 1 ? 'https://example.test/product-1.png' : '',
      category: isWipes ? 'Салфетки' : 'Подгузники',
      packageInfo: '$number шт',
      inStock: number != 8,
      stockQuantity: number == 8 ? 0 : number,
    );
  });

  @override
  Future<List<ProductCategory>> getCategories() async => const [
    ProductCategory(id: '1', name: 'Подгузники', setHome: true),
    ProductCategory(id: '2', name: 'Салфетки', setHome: true),
  ];

  @override
  Future<List<BannerItem>> getBanners() async => const [];

  @override
  Future<Map<String, dynamic>> getBannerById(String id) async =>
      throw Exception('not_found');

  @override
  Future<List<Product>> getProducts({
    String? category,
    String? search,
    int limit = 50,
    int offset = 0,
    String sort = 'popular',
  }) async {
    return _products.where((product) {
      final categoryMatches = category == null || product.category == category;
      final searchMatches =
          search == null ||
          search.isEmpty ||
          product.title.toLowerCase().contains(search.toLowerCase());
      return categoryMatches && searchMatches;
    }).toList();
  }

  @override
  Future<({Product product, List<ProductVariant> variants})> getProductById(
      String id) async {
    final product = _products.firstWhere((p) => p.id == id,
        orElse: () => throw Exception('not_found'));
    return (product: product, variants: <ProductVariant>[]);
  }
}
