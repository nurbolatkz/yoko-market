import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/main.dart';
import 'package:yokomarket/preview/preview_fixtures.dart';
import 'package:yokomarket/providers/market_provider.dart';
import 'package:yokomarket/screens/categories_screen.dart';
import 'package:yokomarket/screens/category_products_screen.dart';

/// Uses the UI_PREVIEW data source: a snapshot of the real API — 13
/// categories; «Подгузники» = 8 products (COMFORT 2, COMFORT MINI 2,
/// PREMIUM 4; sizes S/M/L; 2 340 – 8 008 ₸).
Future<void> _pump(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  double scale = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MediaQuery(
    data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
    child: YokoMarketApp(
      marketProvider: MarketProvider(
        catalogDataSource: PreviewCatalogDataSource(),
        homeInfoLoader: previewHomeInfo,
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _openDiapers(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('nav-Каталог')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('catalog-category-Подгузники')));
  await tester.pumpAndSettle();
}

String _count(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const Key('category-count'))).data!;

void main() {
  setUpAll(() async {
    final loader = FontLoader('NunitoSans');
    for (final w in ['Regular', 'SemiBold', 'Bold', 'ExtraBold']) {
      loader.addFont(Future.value(ByteData.sublistView(
        File('assets/fonts/NunitoSans_$w.ttf').readAsBytesSync(),
      )));
    }
    await loader.load();
  });

  testWidgets('Catalog tab: «Все товары» + real categories', (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('nav-Каталог')));
    await tester.pumpAndSettle();

    expect(find.byType(CategoriesScreen), findsOneWidget);
    expect(find.byKey(const Key('catalog-all-products')), findsOneWidget);
    for (final name in ['Подгузники', 'Вкладыши и пелёнки', 'Салфетки']) {
      expect(find.byKey(Key('catalog-category-$name')), findsOneWidget);
    }
  });

  testWidgets('category: lines, count, bottom bar stays visible',
      (tester) async {
    await _pump(tester);
    await _openDiapers(tester);

    expect(find.byType(CategoryProductsScreen), findsOneWidget);
    expect(find.byKey(const Key('nav-Каталог')), findsOneWidget);
    expect(_count(tester), '8 товаров');

    await tester.tap(find.byKey(const Key('line-PREMIUM')));
    await tester.pumpAndSettle();
    expect(_count(tester), '4 товара');

    await tester.tap(find.byKey(const Key('line-all')));
    await tester.pumpAndSettle();
    expect(_count(tester), '8 товаров');
  });

  testWidgets('sort menu: cheapest first', (tester) async {
    await _pump(tester);
    await _openDiapers(tester);

    await tester.tap(find.byKey(const Key('catalog-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sort-priceAsc')));
    await tester.pumpAndSettle();

    expect(find.text('Дешевле'), findsOneWidget); // short label on the button
    final firstPrice = find.descendant(
      of: find.byType(GridView),
      matching: find.textContaining('₸'),
    );
    // Price is rich text (price + old price on sale): read its plain text.
    final price = tester.widget<Text>(firstPrice.first);
    expect(price.data ?? price.textSpan!.toPlainText(), '2 340 ₸');
  });

  testWidgets('filter sheet: live count, apply, badge, reset via empty state',
      (tester) async {
    await _pump(tester);
    await _openDiapers(tester);

    await tester.tap(find.byKey(const Key('category-filter')));
    await tester.pumpAndSettle();
    expect(find.text('Показать 8 товаров'), findsOneWidget);

    await tester.tap(find.byKey(const Key('filter-size-S')));
    await tester.pumpAndSettle();
    expect(find.text('Показать 2 товара'), findsOneWidget);

    await tester.tap(find.byKey(const Key('filter-apply')));
    await tester.pumpAndSettle();
    expect(_count(tester), '2 товара');
    expect(
      find.bySemanticsLabel('Фильтр, выбрано 1'),
      findsOneWidget,
    );

    // Line + size with no overlap → empty state with a way out.
    await tester.tap(find.byKey(const Key('line-COMFORT')));
    await tester.pumpAndSettle();
    expect(find.text('Ничего не найдено'), findsOneWidget);
    await tester.tap(find.text('Сбросить фильтры'));
    await tester.pumpAndSettle();
    expect(_count(tester), '2 товара'); // line COMFORT kept, size cleared
  });

  testWidgets('search inside the category', (tester) async {
    await _pump(tester);
    await _openDiapers(tester);

    await tester.tap(find.byKey(const Key('category-search-toggle')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'трусики');
    await tester.pumpAndSettle();
    expect(_count(tester), '2 товара');

    await tester.tap(find.byKey(const Key('category-search-toggle')));
    await tester.pumpAndSettle();
    expect(_count(tester), '8 товаров');
  });

  testWidgets('re-tapping the Catalog tab returns to the grid',
      (tester) async {
    await _pump(tester);
    await _openDiapers(tester);
    await tester.tap(find.byKey(const Key('nav-Каталог')));
    await tester.pumpAndSettle();
    expect(find.byType(CategoryProductsScreen), findsNothing);
    expect(find.byType(CategoriesScreen), findsOneWidget);
  });

  testWidgets('Home category tile opens that category in the Catalog tab',
      (tester) async {
    await _pump(tester);
    await tester.tap(find.byKey(const Key('home-category-Подгузники')));
    await tester.pumpAndSettle();
    expect(find.byType(CategoryProductsScreen), findsOneWidget);
    expect(_count(tester), '8 товаров');
  });

  testWidgets('no overflow at 360 dp × 1.5', (tester) async {
    await _pump(tester, size: const Size(360, 740), scale: 1.5);
    await tester.tap(find.byKey(const Key('nav-Каталог')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('catalog-category-Подгузники')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byKey(const Key('category-filter')));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
