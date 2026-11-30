import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/models/banner_item.dart';
import 'package:yokomarket/models/product.dart';
import 'package:yokomarket/models/product_category.dart';
import 'package:yokomarket/preview/preview_fixtures.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/providers/market_provider.dart';
import 'package:yokomarket/providers/wishlist_provider.dart';
import 'package:yokomarket/screens/product_detail_screen.dart';
import 'package:yokomarket/services/catalog_api.dart';
import 'package:yokomarket/services/preview_auth.dart';
import 'package:yokomarket/theme/app_theme.dart';

const _desc =
    'Прилегающий к телу поясок. Эластичный поясок мягко и плотно '
    'облегает талию малыша, предотвращая подтекание жидкости вдоль спины.';

Product _diaper({
  String id = 'p-l',
  String size = 'L',
  double price = 6585,
  int stock = 10,
  String description = _desc,
}) => Product(
  id: id,
  title: 'Подгузники детские «YokoSun» COMFORT (9–13 кг), 54 шт.',
  description: description,
  price: price,
  imageUrl: '',
  category: 'Подгузники',
  packageInfo: size,
  subcategory: 'COMFORT',
  size: size,
  inStock: stock > 0,
  stockQuantity: stock,
  reviewCount: 0,
);

/// Real preview catalog (for «Вас могут заинтересовать») with a controllable
/// `/products/{id}`.
class _Source implements CatalogDataSource {
  _Source({this.detail, this.fail = false});

  final ({Product product, List<ProductVariant> variants})? detail;
  bool fail;
  final _preview = PreviewCatalogDataSource();
  int detailCalls = 0;

  @override
  Future<({Product product, List<ProductVariant> variants})> getProductById(
    String id,
  ) async {
    detailCalls++;
    if (fail) throw Exception('offline');
    return detail!;
  }

  @override
  Future<List<ProductCategory>> getCategories() => _preview.getCategories();

  @override
  Future<List<Product>> getProducts({
    String? category,
    String? search,
    int limit = 50,
    int offset = 0,
    String sort = 'popular',
  }) => _preview.getProducts(
    category: category,
    search: search,
    limit: limit,
    offset: offset,
    sort: sort,
  );

  @override
  Future<List<BannerItem>> getBanners() => _preview.getBanners();

  @override
  Future<Map<String, dynamic>> getBannerById(String id) =>
      _preview.getBannerById(id);
}

late MarketProvider _market;

Future<void> _pump(
  WidgetTester tester, {
  required Product product,
  _Source? source,
  Size size = const Size(390, 844),
  double scale = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final src =
      source ??
      _Source(detail: (product: product, variants: const <ProductVariant>[]));
  _market = MarketProvider(
    catalogDataSource: src,
    homeInfoLoader: previewHomeInfo,
  );
  final auth = AuthProvider(authService: PreviewAuthService());
  await auth.init();
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: _market),
          ChangeNotifierProvider(create: (_) => WishlistProvider()),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          debugShowCheckedModeBanner: false,
          home: ProductDetailScreen(product: product),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

bool _addEnabled(WidgetTester tester) =>
    tester
        .widget<InkWell>(
          find.descendant(
            of: find.byKey(const Key('detail-add-to-cart')),
            matching: find.byType(InkWell),
          ),
        )
        .onTap !=
    null;

void main() {
  setUpAll(() async {
    final loader = FontLoader('NunitoSans');
    for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
      loader.addFont(
        Future.value(
          ByteData.sublistView(
            File('assets/fonts/NunitoSans_$w.ttf').readAsBytesSync(),
          ),
        ),
      );
    }
    await loader.load();
  });

  testWidgets('header: line badge, size badge, stock, price; no invented '
      'rating', (tester) async {
    await _pump(tester, product: _diaper());
    expect(find.text('COMFORT'), findsWidgets);
    expect(find.byKey(const Key('detail-size-badge')), findsOneWidget);
    expect(_text(tester, 'detail-stock'), 'В наличии');
    expect(_text(tester, 'detail-price'), '6 585 ₸');
    // Product.rating defaults to 4.5 — not shown without reviews.
    expect(find.textContaining('4.5'), findsNothing);
  });

  testWidgets('sizes switch price; stepper and add to cart', (tester) async {
    final base = _diaper();
    await _pump(
      tester,
      product: base,
      source: _Source(
        detail: (
          product: base,
          variants: const [
            ProductVariant(id: 'p-xl', size: 'XL', price: 7290, stockQty: 3),
          ],
        ),
      ),
    );

    await tester.tap(find.byKey(const Key('size-XL')));
    await tester.pumpAndSettle();
    expect(_text(tester, 'detail-price'), '7 290 ₸');
    expect(_text(tester, 'detail-stock'), 'Осталось 3 шт.');

    await tester.tap(find.byKey(const Key('detail-inc')));
    await tester.pump();
    expect(_text(tester, 'detail-qty'), '2');

    await tester.tap(find.byKey(const Key('detail-add-to-cart')));
    await tester.pump(const Duration(milliseconds: 200));
    expect(_market.cartQuantityFor('p-xl'), 2);
    expect(find.byKey(const Key('detail-added')), findsOneWidget);
    expect(_text(tester, 'detail-in-cart'), 'В корзине: 2 шт.');
    expect(_text(tester, 'detail-qty'), '1'); // reset for the next add

    // Only 1 left to add → «+» is off; after adding it, nothing is left.
    expect(
      tester
          .widget<InkResponse>(
            find.descendant(
              of: find.byKey(const Key('detail-inc')),
              matching: find.byType(InkResponse),
            ),
          )
          .onTap,
      isNull,
    );
    await tester.pumpAndSettle(const Duration(seconds: 2));
    await tester.tap(find.byKey(const Key('detail-add-to-cart')));
    await tester.pumpAndSettle(const Duration(seconds: 2));
    expect(_market.cartQuantityFor('p-xl'), 3);
    expect(find.text('Всё уже в корзине'), findsOneWidget);
    expect(_addEnabled(tester), isFalse);
  });

  testWidgets('«Описание | Характеристики» from real fields only', (
    tester,
  ) async {
    await _pump(tester, product: _diaper());
    await tester.ensureVisible(find.byKey(const Key('detail-tabs')));
    expect(find.byKey(const Key('detail-description')), findsOneWidget);

    await tester.tap(find.byKey(const Key('segment-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detail-specs')), findsOneWidget);
    expect(find.text('Линейка'), findsOneWidget);
    expect(find.text('Размер'), findsWidgets);
    expect(find.text('Категория'), findsOneWidget);
  });

  testWidgets('no description → characteristics only, no tabs', (tester) async {
    await _pump(tester, product: _diaper(description: ''));
    expect(find.byKey(const Key('detail-tabs')), findsNothing);
    expect(find.byKey(const Key('detail-specs')), findsOneWidget);
  });

  testWidgets('out of stock: no stepper, disabled button', (tester) async {
    await _pump(tester, product: _diaper(stock: 0));
    expect(find.text('Нет в наличии'), findsWidgets);
    expect(find.byKey(const Key('detail-inc')), findsNothing);
    expect(_addEnabled(tester), isFalse);
  });

  testWidgets('details fail → page stays usable, «Повторить» reloads', (
    tester,
  ) async {
    final p = _diaper();
    final src = _Source(
      detail: (product: p, variants: const <ProductVariant>[]),
      fail: true,
    );
    await _pump(tester, product: p, source: src);
    expect(find.byKey(const Key('detail-retry')), findsOneWidget);
    expect(_addEnabled(tester), isTrue);

    src.fail = false;
    await tester.tap(find.text('Повторить'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('detail-retry')), findsNothing);
    expect(src.detailCalls, 2);
  });

  testWidgets('favourite toggles', (tester) async {
    await _pump(tester, product: _diaper());
    expect(find.byTooltip('В избранное'), findsOneWidget);
    await tester.tap(find.byKey(const Key('detail-favorite')));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Убрать из избранного'), findsOneWidget);
  });

  testWidgets('«Вас могут заинтересовать» from the same category', (
    tester,
  ) async {
    await _pump(tester, product: _diaper());
    await tester.scrollUntilVisible(
      find.byKey(const Key('detail-recommendations')),
      300,
      scrollable: find
          .descendant(
            of: find.byKey(const Key('detail-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('Вас могут заинтересовать'), findsOneWidget);
  });

  testWidgets('no overflow at 360 dp × 1.5', (tester) async {
    final base = _diaper();
    await _pump(
      tester,
      product: base,
      source: _Source(
        detail: (
          product: base,
          variants: const [
            ProductVariant(id: 'p-xl', size: 'XL', price: 7290, stockQty: 3),
            ProductVariant(id: 'p-xxl', size: 'XXL', price: 7990, stockQty: 0),
          ],
        ),
      ),
      size: const Size(360, 740),
      scale: 1.5,
    );
    expect(tester.takeException(), isNull);
    await tester.drag(
      find.byKey(const Key('detail-scroll')),
      const Offset(0, -3000),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
