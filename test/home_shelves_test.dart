import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/main.dart';
import 'package:yokomarket/preview/preview_fixtures.dart';
import 'package:yokomarket/providers/market_provider.dart';
import 'package:yokomarket/widgets/yo_market_logo.dart';

/// Home after the TestFlight review (2026-12-01): client logo image, short
/// shelves, no 50-card grid, sold-out cards without a grey cart button.
/// Data: snapshot of the real API (stock is 0 almost everywhere).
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

  Future<void> pump(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      YokoMarketApp(
        marketProvider: MarketProvider(
          catalogDataSource: PreviewCatalogDataSource(),
          homeInfoLoader: previewHomeInfo,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('header logo is the client logo file', (tester) async {
    await pump(tester);
    final logo = find.descendant(
      of: find.byType(YoMarketLogo),
      matching: find.byType(Image),
    );
    expect(logo, findsOneWidget);
    expect(
      (tester.widget<Image>(logo).image as AssetImage).assetName,
      YoMarketLogo.asset,
    );
    expect(File(YoMarketLogo.asset).existsSync(), isTrue);
  });

  testWidgets('short shelves: products row ≤ 10 cards, no full grid, '
      '«Смотреть все товары» at the end', (tester) async {
    await pump(tester);
    final scroll = find.byKey(const Key('home-scroll'));
    for (
      var i = 0;
      i < 20 && find.byKey(const Key('home-all-products')).evaluate().isEmpty;
      i++
    ) {
      await tester.drag(scroll, const Offset(0, -300));
      await tester.pump();
    }
    expect(find.byKey(const Key('home-all-products')), findsOneWidget);

    // Old 2-column grid used the 'home-product-image-' keys.
    expect(
      find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey<String> &&
            (w.key! as ValueKey<String>).value.startsWith(
              'home-product-image-',
            ),
      ),
      findsNothing,
    );

    final popular = find.byKey(const Key('home-row-products'));
    expect(popular, findsOneWidget);
    final list = tester.widget<ListView>(
      find.descendant(of: popular, matching: find.byType(ListView)),
    );
    expect(list.childrenDelegate.estimatedChildCount, lessThanOrEqualTo(19));
    // 10 cards + 9 separators at most.
  });

  testWidgets('sold-out cards say so instead of a grey cart button', (
    tester,
  ) async {
    await pump(tester);
    final scroll = find.byKey(const Key('home-scroll'));
    for (
      var i = 0;
      i < 10 && find.textContaining('Нет в наличии').evaluate().isEmpty;
      i++
    ) {
      await tester.drag(scroll, const Offset(0, -300));
      await tester.pump();
    }
    // In the meta line under the name («Размер M · Нет в наличии»).
    expect(find.textContaining('Нет в наличии'), findsWidgets);
  });
}
