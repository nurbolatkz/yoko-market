import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/main.dart';
import 'package:yokomarket/models/product.dart';
import 'package:yokomarket/preview/preview_fixtures.dart';
import 'package:yokomarket/providers/market_provider.dart';
import 'package:yokomarket/utils/format.dart';

late MarketProvider _market;

Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double scale = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _market = MarketProvider(
    catalogDataSource: PreviewCatalogDataSource(),
    homeInfoLoader: previewHomeInfo,
  );
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
      child: YokoMarketApp(marketProvider: _market),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openCart(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('nav-Корзина')));
  await tester.pumpAndSettle();
}

/// The preview snapshot mirrors the real API, where stock is 0 almost
/// everywhere — so cart tests use their own in-stock products.
final _products = [
  for (final (i, price) in [6585, 2340, 8008].indexed)
    Product(
      id: 'p$i',
      title: 'Подгузники YOKOSUN COMFORT размер L 9–14 кг, 44 шт. — $i',
      description: '',
      price: price.toDouble(),
      imageUrl: '',
      category: 'Подгузники',
      packageInfo: 'L 9–14 кг · 44 шт.',
      inStock: true,
      stockQuantity: 3,
    ),
];

List<Product> _inStock(int n) => _products.take(n).toList();

String _text(WidgetTester tester, String key) =>
    tester.widget<Text>(find.byKey(Key(key))).data!;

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

  testWidgets('empty cart: brand CTA and popular products', (tester) async {
    await _pump(tester);
    await _openCart(tester);
    expect(find.text('Корзина пуста'), findsOneWidget);
    expect(find.text('Открыть каталог'), findsOneWidget);
    expect(find.byKey(const Key('cart-clear')), findsNothing);
    expect(find.byKey(const Key('cart-checkout-btn')), findsNothing);
  });

  testWidgets('lines, stepper and totals', (tester) async {
    await _pump(tester);
    final products = _inStock(2);
    expect(products, hasLength(2));
    final a = products[0], b = products[1];
    _market.addToCart(a);
    _market.addToCart(b);
    await _openCart(tester);
    expect(find.text('Товары · 2'), findsOneWidget);
    final sum = (a.price + b.price).round();
    expect(_text(tester, 'cart-total'), formatMoney(sum));

    await tester.tap(find.byKey(Key('cart-${a.id}-inc')));
    await tester.pumpAndSettle();
    expect(_text(tester, 'cart-${a.id}-qty'), '2');
    expect(
      _text(tester, 'cart-line-total-${a.id}'),
      formatMoney((a.price * 2).round()),
    );
    expect(
      _text(tester, 'cart-total'),
      formatMoney((a.price * 2 + b.price).round()),
    );

    await tester.tap(find.byKey(Key('cart-${a.id}-dec')));
    await tester.pumpAndSettle();
    expect(_text(tester, 'cart-${a.id}-qty'), '1');
  });

  testWidgets('«−» at 1 removes the line, «Вернуть» brings it back', (
    tester,
  ) async {
    await _pump(tester);
    final a = _inStock(1).single;
    _market.addToCartWithQty(a, 1);
    final b = _inStock(2).last;
    _market.addToCart(b);
    await _openCart(tester);

    await tester.tap(find.byKey(Key('cart-${a.id}-dec')));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('cart-item-${a.id}')), findsNothing);
    expect(find.text('Товар удалён из корзины'), findsOneWidget);

    await tester.tap(find.text('Вернуть'));
    await tester.pumpAndSettle();
    expect(find.byKey(Key('cart-item-${a.id}')), findsOneWidget);
    expect(_market.cartQuantityFor(a.id), 1);
  });

  testWidgets('swipe left removes a line', (tester) async {
    await _pump(tester);
    final a = _inStock(1).single;
    _market.addToCart(a);
    await _openCart(tester);

    await tester.drag(
      find.byKey(Key('cart-item-${a.id}')),
      const Offset(-500, 0),
    );
    await tester.pumpAndSettle();
    expect(_market.cartQuantityFor(a.id), 0);
    expect(find.text('Корзина пуста'), findsOneWidget);
  });

  testWidgets('«+» stops at stock and says so', (tester) async {
    await _pump(tester);
    final a = _inStock(1).single;
    _market.addToCartWithQty(a, a.stockQuantity);
    await _openCart(tester);

    expect(find.byKey(Key('cart-max-${a.id}')), findsOneWidget);
    await tester.tap(find.byKey(Key('cart-${a.id}-inc')));
    await tester.pumpAndSettle();
    expect(_market.cartQuantityFor(a.id), a.stockQuantity);
  });

  testWidgets('«Очистить» asks first, then empties the cart', (tester) async {
    await _pump(tester);
    _market.addToCart(_inStock(1).single);
    await _openCart(tester);

    await tester.tap(find.byKey(const Key('cart-clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();
    expect(_market.cartItems, hasLength(1));

    await tester.tap(find.byKey(const Key('cart-clear')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cart-clear-confirm')));
    await tester.pumpAndSettle();
    expect(_market.cartItems, isEmpty);
  });

  testWidgets('no overflow at 360 dp × 1.5', (tester) async {
    await _pump(tester, size: const Size(360, 740), scale: 1.5);
    for (final p in _inStock(3)) {
      _market.addToCartWithQty(p, 2);
    }
    await _openCart(tester);
    expect(tester.takeException(), isNull);
    expect(find.byKey(const Key('cart-checkout-btn')), findsOneWidget);
  });
}
