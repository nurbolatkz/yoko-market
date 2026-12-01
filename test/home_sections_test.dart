import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/main.dart';
import 'package:yokomarket/preview/preview_fixtures.dart';
import 'package:yokomarket/providers/market_provider.dart';
import 'package:yokomarket/screens/home_section_screen.dart';
import 'package:yokomarket/widgets/ui/app_product_card.dart';

/// Home product sections: one shared horizontal row for every section,
/// ~2.2 cards visible, 10 products, «Все» → the section's full list.
Future<void> _pump(
  WidgetTester tester, {
  double width = 390,
  double scale = 1,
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
          catalogDataSource: PreviewCatalogDataSource(),
          homeInfoLoader: previewHomeInfo,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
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

// «Новинки» needs products flagged `is_new`; the preview snapshot (real API
// data) has none, so that row is hidden there — same component either way.
const _rows = ['home-row-popular', 'home-row-bestsellers'];

void main() {
  testWidgets('every product section is a horizontal row of ≤ 10 cards; '
      'Home has no product grid and scrolls vertically', (tester) async {
    await _pump(tester);
    final home = tester.widget<CustomScrollView>(
      find.byKey(const Key('home-scroll')),
    );
    expect(home.scrollDirection, Axis.vertical);

    for (final key in _rows) {
      final row = find.byKey(Key(key));
      await _scrollTo(tester, row);
      expect(row, findsOneWidget, reason: key);
      final list = tester.widget<ListView>(
        find.descendant(of: row, matching: find.byType(ListView)),
      );
      expect(list.scrollDirection, Axis.horizontal, reason: key);
      expect(
        list.childrenDelegate.estimatedChildCount,
        lessThanOrEqualTo(19), // 10 cards + 9 separators
        reason: key,
      );
    }
    expect(
      find.descendant(
        of: find.byKey(const Key('home-scroll')),
        matching: find.byType(GridView),
      ),
      findsNothing,
    );
  });

  testWidgets('popular row scrolls horizontally to its 10th card', (
    tester,
  ) async {
    await _pump(tester);
    final row = find.byKey(const Key('home-row-popular'));
    await _scrollTo(tester, row);
    final cards = find.descendant(
      of: row,
      matching: find.byType(AppProductCard),
    );
    final firstX = tester.getTopLeft(cards.first).dx;
    await tester.drag(row, const Offset(-300, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(cards.first).dx, lessThan(firstX));
    expect(tester.takeException(), isNull);
  });

  for (final (width, scale) in const [
    (320.0, 1.0),
    (390.0, 1.0),
    (430.0, 1.0),
    (320.0, 2.0),
    (390.0, 2.0),
  ]) {
    testWidgets('${width.toInt()} pt ×$scale: next card peeks in, same size '
        'cards in every row', (tester) async {
      await _pump(tester, width: width, scale: scale);
      double? cardWidth;
      for (final key in _rows) {
        final row = find.byKey(Key(key));
        await _scrollTo(tester, row);
        final cards = find.descendant(
          of: row,
          matching: find.byType(AppProductCard),
        );
        final w = tester.getSize(cards.first).width;
        cardWidth ??= w;
        expect(w, cardWidth, reason: '$key card width');
        final visible = (width - 32 + 12) / (w + 12);
        expect(visible, greaterThan(1.2), reason: '$key: $visible');
        expect(visible, lessThan(2.5), reason: '$key: $visible');
        // Not a whole number: part of the next card shows.
        expect((visible - visible.round()).abs(), greaterThan(0.08));
      }
      expect(tester.takeException(), isNull);
    });
  }

  for (final section in [HomeSection.popular, HomeSection.bestsellers]) {
    testWidgets('«Все» of ${section.title} opens its full list', (
      tester,
    ) async {
      await _pump(tester);
      final all = find.byKey(Key('home-all-${section.name}'));
      await _scrollTo(tester, all);
      await tester.tap(all);
      await tester.pumpAndSettle();
      expect(find.byType(HomeSectionScreen), findsOneWidget);
      expect(
        tester
            .widget<HomeSectionScreen>(find.byType(HomeSectionScreen))
            .section,
        section,
      );
      expect(find.byKey(Key('section-grid-${section.name}')), findsOneWidget);
      // The bottom tab bar stays (opened inside the Catalog tab).
      expect(find.byKey(const Key('nav-Каталог')), findsOneWidget);
    });
  }

  testWidgets('favourite toggles from a Home row card', (tester) async {
    await _pump(tester);
    final row = find.byKey(const Key('home-row-popular'));
    await _scrollTo(tester, row);
    final heart = find.descendant(
      of: row,
      matching: find.byWidgetPredicate(
        (w) => w is Semantics && w.properties.label == 'В избранное',
      ),
    );
    expect(heart, findsWidgets);
    await tester.tap(heart.first);
    await tester.pumpAndSettle();
    expect(
      find.descendant(
        of: row,
        matching: find.byWidgetPredicate(
          (w) => w is Semantics && w.properties.label == 'Убрать из избранного',
        ),
      ),
      findsOneWidget,
    );
  });
}
