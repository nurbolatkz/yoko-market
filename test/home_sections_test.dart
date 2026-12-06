import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yokomarket/screens/giveaway_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/main.dart';
import 'package:yokomarket/models/banner_item.dart';
import 'package:yokomarket/models/product.dart';
import 'package:yokomarket/preview/preview_fixtures.dart';
import 'package:yokomarket/providers/market_provider.dart';
import 'package:yokomarket/screens/home_section_screen.dart';
import 'package:yokomarket/screens/product_detail_screen.dart';
import 'package:yokomarket/widgets/ui/app_product_card.dart';

/// Home below the categories (2026-12 mockup): «Полезное» tiles, ONE
/// «Товары» shelf with chips («Хиты продаж» / «Новинки») instead of three
/// shelves, compact «Недавно просмотренные».
///
/// [_Data] adds what the preview snapshot lacks: products flagged `is_new`
/// (sort=new) and an active giveaway banner.
class _Data extends PreviewCatalogDataSource {
  _Data({this.withNew = true, this.withGiveaway = true});
  final bool withNew;
  final bool withGiveaway;

  @override
  Future<List<Product>> getProducts({
    String? category,
    String? search,
    int limit = 50,
    int offset = 0,
    String sort = 'popular',
  }) async {
    final list = await super.getProducts(
      category: category,
      search: search,
      limit: limit,
      offset: offset,
      sort: sort,
    );
    if (sort != 'new' || !withNew) return list;
    return [
      for (final p in list)
        Product(
          id: p.id,
          title: p.title,
          description: p.description,
          price: p.price,
          imageUrl: p.imageUrl,
          category: p.category,
          packageInfo: p.packageInfo,
          inStock: p.inStock,
          stockQuantity: p.stockQuantity,
          size: p.size,
          isNew: true,
        ),
    ];
  }

  @override
  Future<List<BannerItem>> getBanners() async => [
    ...await super.getBanners(),
    if (withGiveaway)
      BannerItem.fromJson({
        'id': 'giveaway-1',
        'title': 'Розыгрыш годового запаса',
        'subtitle': 'Приз: годовой запас подгузников',
        'promo_type': 'giveaway',
        'placement': 'hero',
        'image_kind': 'ready',
        'image_url': '',
        'valid_until': DateTime.now()
            .add(const Duration(days: 10))
            .toUtc()
            .toIso8601String(),
        'is_active': true,
      }),
  ];
}

Future<void> _pump(
  WidgetTester tester, {
  double width = 390,
  double scale = 1,
  _Data? data,
}) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  final size = Size(width, width < 340 ? 568 : 844);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: size,
        textScaler: TextScaler.linear(scale),
        padding: const EdgeInsets.only(top: 47, bottom: 34),
        viewPadding: const EdgeInsets.only(top: 47, bottom: 34),
      ),
      child: YokoMarketApp(
        marketProvider: MarketProvider(
          catalogDataSource: data ?? _Data(),
          homeInfoLoader: previewHomeInfo,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  // Mock APIs of other tabs (e.g. Profile's loyalty rules) answer after
  // 500 ms — let them finish so no timer outlives the test.
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  final scroll = find.byKey(const Key('home-scroll'));
  for (var i = 0; i < 30 && target.evaluate().isEmpty; i++) {
    await tester.drag(scroll, const Offset(0, -200));
    await tester.pump();
  }
  await tester.pumpAndSettle();
  if (target.evaluate().isNotEmpty) {
    await tester.ensureVisible(target);
    await tester.pumpAndSettle();
  }
}

const _row = Key('home-row-products');

void main() {
  testWidgets('one «Товары» shelf: horizontal, ≤ 10 cards; no separate '
      '«Популярные» / «Хиты продаж» / «Новинки» shelves', (tester) async {
    await _pump(tester);
    final home = tester.widget<CustomScrollView>(
      find.byKey(const Key('home-scroll')),
    );
    expect(home.scrollDirection, Axis.vertical);

    final row = find.byKey(_row);
    await _scrollTo(tester, row);
    final list = tester.widget<ListView>(
      find.descendant(of: row, matching: find.byType(ListView)),
    );
    expect(list.scrollDirection, Axis.horizontal);
    expect(list.childrenDelegate.estimatedChildCount, lessThanOrEqualTo(19));

    for (final old in [
      'home-row-popular',
      'home-row-bestsellers',
      'home-row-new',
    ]) {
      expect(find.byKey(Key(old)), findsNothing, reason: old);
    }
    expect(find.text('Популярные товары'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const Key('home-scroll')),
        matching: find.byType(GridView),
      ),
      findsNothing,
    );
  });

  testWidgets('chips switch between «Хиты продаж» and «Новинки»; «Все» '
      'opens the list of the selected chip', (tester) async {
    await _pump(tester);
    final chipNew = find.byKey(const Key('home-chip-newArrivals'));
    await _scrollTo(tester, chipNew);
    expect(find.byKey(const Key('home-chip-bestsellers')), findsOneWidget);

    String firstCardId() {
      final card = tester.widget<AppProductCard>(
        find
            .descendant(
              of: find.byKey(_row),
              matching: find.byType(AppProductCard),
            )
            .first,
      );
      return card.product.id;
    }

    final hitsFirst = firstCardId();
    await tester.tap(chipNew);
    await tester.pumpAndSettle();
    expect(firstCardId(), isNot(hitsFirst));

    await tester.tap(find.byKey(const Key('home-all-products-tab')));
    await tester.pumpAndSettle();
    expect(
      tester.widget<HomeSectionScreen>(find.byType(HomeSectionScreen)).section,
      HomeSection.newArrivals,
    );
  });

  testWidgets('no chips when there are no new products', (tester) async {
    await _pump(tester, data: _Data(withNew: false));
    await _scrollTo(tester, find.byKey(_row));
    expect(find.byKey(const Key('home-chip-newArrivals')), findsNothing);
    expect(find.byKey(const Key('home-chip-bestsellers')), findsNothing);
    expect(find.text('Товары'), findsOneWidget);
  });

  testWidgets('«Полезное»: bonus, delivery and an active giveaway', (
    tester,
  ) async {
    await _pump(tester);
    await _scrollTo(tester, find.byKey(const Key('home-info-raffle')));
    expect(find.text('Полезное', skipOffstage: false), findsOneWidget);
    expect(find.byKey(const Key('home-info-bonus')), findsOneWidget);
    expect(find.byKey(const Key('home-info-delivery')), findsOneWidget);
    expect(find.byKey(const Key('home-info-raffle')), findsOneWidget);
    expect(find.text('Приз: годовой запас подгузников'), findsOneWidget);

    // The tile opens the giveaway screen (tickets, countdown).
    await tester.tap(find.byKey(const Key('home-info-raffle')));
    await tester.pumpAndSettle();
    expect(find.byType(GiveawayScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('giveaway-prize')), findsOneWidget);
  });

  testWidgets('no giveaway → no «Розыгрыш» tile', (tester) async {
    await _pump(tester, data: _Data(withGiveaway: false));
    await _scrollTo(tester, find.byKey(const Key('home-info-delivery')));
    expect(find.byKey(const Key('home-info-raffle')), findsNothing);
  });

  for (final (width, scale) in const [
    (320.0, 1.0),
    (390.0, 1.0),
    (430.0, 1.0),
    (320.0, 2.0),
    (390.0, 2.0),
  ]) {
    testWidgets('${width.toInt()} pt ×$scale: next card peeks in, no '
        'overflow anywhere on Home', (tester) async {
      await _pump(tester, width: width, scale: scale);
      final row = find.byKey(_row);
      await _scrollTo(tester, row);
      final cards = find.descendant(
        of: row,
        matching: find.byType(AppProductCard),
      );
      final w = tester.getSize(cards.first).width;
      final visible = (width - 32 + 12) / (w + 12);
      expect(visible, greaterThan(1.2));
      expect(visible, lessThan(2.5));
      expect((visible - visible.round()).abs(), greaterThan(0.08));
      final scroll = find.byKey(const Key('home-scroll'));
      for (var i = 0; i < 20; i++) {
        await tester.drag(scroll, const Offset(0, -300));
        await tester.pump();
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('recently viewed: compact cards after opening a product', (
    tester,
  ) async {
    await _pump(tester);
    final row = find.byKey(_row);
    await _scrollTo(tester, row);
    final opened = find
        .descendant(of: row, matching: find.byType(AppProductCard))
        .first;
    final tag = tester.widget<AppProductCard>(opened).heroTag;
    expect(tag, isNotNull);
    await tester.tap(opened);
    // The photo flies: mid-transition the same Hero tag is in flight.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(
      tester
          .widget<ProductDetailScreen>(find.byType(ProductDetailScreen))
          .heroTag,
      tag,
    );
    await tester.pumpAndSettle();
    expect(
      find.byWidgetPredicate(
        (w) => w is Hero && w.tag == tag,
        skipOffstage: false,
      ),
      findsNWidgets(2),
    );
    Navigator.of(tester.element(find.byType(ProductDetailScreen))).pop();
    await tester.pumpAndSettle();
    final recent = find.byKey(const Key('home-row-recent'));
    await _scrollTo(tester, recent);
    final card = tester.widget<AppProductCard>(
      find.descendant(of: recent, matching: find.byType(AppProductCard)).first,
    );
    expect(card.compact, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('favourite toggles from a Home row card', (tester) async {
    await _pump(tester);
    final row = find.byKey(_row);
    await _scrollTo(tester, row);
    Finder heart(String label) => find.descendant(
      of: row,
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == label,
      ),
    );
    await tester.tap(heart('В избранное').first);
    await tester.pumpAndSettle();
    expect(heart('Убрать из избранного'), findsOneWidget);
  });
}
