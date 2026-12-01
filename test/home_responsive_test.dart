import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/main.dart';
import 'package:yokomarket/models/checkout_estimate.dart';
import 'package:yokomarket/models/product.dart';
import 'package:yokomarket/preview/preview_catalog_snapshot.dart';
import 'package:yokomarket/preview/preview_fixtures.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/providers/market_provider.dart';
import 'package:yokomarket/services/checkout_api.dart';
import 'package:yokomarket/services/preview_auth.dart';
import 'package:yokomarket/widgets/home/home_city_chip.dart';
import 'package:yokomarket/widgets/home/home_hero_banner.dart';
import 'package:yokomarket/widgets/ui/app_product_card.dart';

/// «Before / After UI review» (2026-12): the banner, city, categories and
/// product cards adapt to width and Dynamic Type instead of clipping.
Future<void> _pumpHome(
  WidgetTester tester, {
  required double width,
  double scale = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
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

RenderParagraph _paragraph(WidgetTester tester, Finder text) =>
    tester.renderObject<RenderParagraph>(text);

/// Every line break of [p] falls between words (space or hyphen), never
/// inside one («Подгузн|ики»).
List<String> _midWordBreaks(RenderParagraph p) {
  final text = p.text.toPlainText();
  final painter = TextPainter(
    text: p.text,
    textDirection: TextDirection.ltr,
    textAlign: p.textAlign,
    textScaler: p.textScaler,
    maxLines: p.maxLines,
  )..layout(maxWidth: p.size.width);
  final bad = <String>[];
  var offset = 0;
  while (offset < text.length) {
    final line = painter.getLineBoundary(TextPosition(offset: offset));
    final end = line.end;
    if (end <= offset || end >= text.length) break;
    final before = text[end - 1];
    final after = text[end];
    final atGap =
        before == ' ' || before == '-' || before == '\n' || after == ' ';
    if (!atGap) bad.add('${text.substring(0, end)}|${text.substring(end)}');
    offset = end;
  }
  painter.dispose();
  return bad;
}

class _NoCities extends CheckoutApi {
  @override
  Future<List<BranchCity>> getCities() async => const [];
}

/// Scrolls Home until [target] is built.
Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  final scroll = find.byKey(const Key('home-scroll'));
  for (var i = 0; i < 20 && target.evaluate().isEmpty; i++) {
    await tester.drag(scroll, const Offset(0, -150));
    await tester.pump();
  }
  await tester.pumpAndSettle();
}

void main() {
  final cases = {
    (320.0, 1.0): HeroBannerLayout.compact,
    (375.0, 1.0): HeroBannerLayout.horizontal,
    (430.0, 1.0): HeroBannerLayout.horizontal,
    (320.0, 2.0): HeroBannerLayout.stacked,
    (390.0, 2.0): HeroBannerLayout.stacked,
  };

  cases.forEach((key, expected) {
    final (width, scale) = key;
    testWidgets('banner ${width.toInt()} pt ×$scale: ${expected.name}, '
        'CTA complete and inside the card', (tester) async {
      await _pumpHome(tester, width: width, scale: scale);
      final hero = find.byKey(const Key('home-hero'));
      expect(hero, findsOneWidget);
      expect(
        HeroBannerLayout.of(tester.element(hero), tester.getSize(hero).width),
        expected,
      );

      final cta = find.byKey(const Key('hero-cta'));
      expect(cta, findsOneWidget);
      final label = find.descendant(of: cta, matching: find.text('К покупкам'));
      expect(label, findsOneWidget);
      expect(_paragraph(tester, label).didExceedMaxLines, isFalse);

      final heroRect = tester.getRect(hero);
      final ctaRect = tester.getRect(cta);
      expect(heroRect.contains(ctaRect.topLeft), isTrue);
      expect(
        heroRect.inflate(0.5).contains(ctaRect.bottomRight),
        isTrue,
        reason: 'CTA $ctaRect clipped by banner $heroRect',
      );
      expect(ctaRect.height, greaterThanOrEqualTo(44));
      expect(tester.takeException(), isNull);
    });
  });

  for (final (width, scale) in const [
    (320.0, 1.0),
    (320.0, 2.0),
    (390.0, 2.0),
  ]) {
    testWidgets('city line complete at ${width.toInt()} pt ×$scale', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final auth = AuthProvider(authService: PreviewAuthService());
      await auth.init();
      tester.view.physicalSize = Size(width, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: auth,
          child: MaterialApp(
            home: MediaQuery(
              data: MediaQueryData(
                size: Size(width, 844),
                textScaler: TextScaler.linear(scale),
              ),
              child: Scaffold(
                body: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: HomeCityChip(api: _NoCities(), expanded: true),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final city = find.byKey(const Key('home-city'));
      expect(city, findsOneWidget);
      expect(tester.getSize(city).height, greaterThanOrEqualTo(44));
      final name = find.text('Выберите город');
      expect(name, findsOneWidget);
      final p = _paragraph(tester, name);
      expect(p.didExceedMaxLines, isFalse, reason: 'truncated');
      expect(_midWordBreaks(p), isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('category labels: no mid-word breaks, nothing truncated at '
        '${width.toInt()} pt ×$scale', (tester) async {
      await _pumpHome(tester, width: width, scale: scale);
      final row = find.byKey(const Key('home-categories'));
      await _scrollTo(tester, row);
      expect(row, findsOneWidget);
      final labels = find.descendant(of: row, matching: find.byType(RichText));
      expect(labels, findsWidgets);
      for (final e in labels.evaluate()) {
        final p = e.renderObject! as RenderParagraph;
        if (!p.attached || p.text.toPlainText().trim().isEmpty) continue;
        expect(p.didExceedMaxLines, isFalse, reason: p.text.toPlainText());
        expect(_midWordBreaks(p), isEmpty);
      }
      final all = find.byKey(const Key('home-category-all'));
      await tester.ensureVisible(row);
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        all,
        200,
        scrollable: find.descendant(of: row, matching: find.byType(Scrollable)),
      );
      expect(all, findsOneWidget);
      expect(tester.getSize(all).width, greaterThanOrEqualTo(44));
    });
  }

  group('product card height follows its content', () {
    final products = (jsonDecode(kPreviewProductsJson) as List)
        .cast<Map<String, dynamic>>()
        .map(Product.fromApiJson)
        .toList();
    final samples = [
      products.firstWhere((p) => p.inStock, orElse: () => products.first),
      products.firstWhere((p) => !p.inStock, orElse: () => products.last),
      products.reduce((a, b) => a.title.length >= b.title.length ? a : b),
    ];

    for (final scale in [1.0, 1.5, 2.0]) {
      for (final width in [114.0, 134.0, 150.0, 172.0, 199.0]) {
        testWidgets('${width.toInt()} wide ×$scale: no overflow, ₸ shown', (
          tester,
        ) async {
          tester.view.physicalSize = const Size(430, 932);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          for (final p in samples) {
            await tester.pumpWidget(
              MaterialApp(
                home: MediaQuery(
                  data: MediaQueryData(
                    size: const Size(430, 932),
                    textScaler: TextScaler.linear(scale),
                  ),
                  child: Builder(
                    builder: (context) => Material(
                      child: Align(
                        alignment: Alignment.topLeft,
                        child: SizedBox(
                          width: width,
                          height: AppProductCard.heightFor(context, width),
                          child: AppProductCard(
                            product: p,
                            cartQty: 0,
                            isFavorite: false,
                            onTap: () {},
                            onFavorite: () {},
                            onAdd: p.inStock ? () {} : null,
                            onDecrement: () {},
                            imageKeyPrefix: 't',
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
            await tester.pump();
            expect(tester.takeException(), isNull, reason: p.title);
            expect(find.textContaining('₸', findRichText: true), findsWidgets);
          }
        });
      }
    }
  });
}
