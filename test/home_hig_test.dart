import 'package:flutter/material.dart';

import 'dart:ui' show Tristate;

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/main.dart';
import 'package:yokomarket/preview/preview_fixtures.dart';
import 'package:yokomarket/providers/market_provider.dart';
import 'package:yokomarket/widgets/ui/ios_search_field.dart';
import 'package:yokomarket/widgets/yo_bottom_nav.dart';

/// HIG refinement of Home (2026-12): search field, carousel semantics,
/// floating tab bar, touch targets and contrast, at the five iPhone widths,
/// on iOS and Android, with enlarged text.
Future<void> _pumpHome(
  WidgetTester tester, {
  double width = 390,
  double scale = 1,
  bool highContrast = false,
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
        highContrast: highContrast,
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

void main() {
  final both = TargetPlatformVariant(const {
    TargetPlatform.iOS,
    TargetPlatform.android,
  });
  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);

  for (final w in [320.0, 375.0, 390.0, 402.0, 430.0]) {
    {
      testWidgets('no overflow: ${w.toInt()} pt, 1× and 2× text', (
        tester,
      ) async {
        for (final scale in [1.0, 2.0]) {
          await _pumpHome(tester, width: w, scale: scale);
          expect(tester.takeException(), isNull, reason: '×$scale');
          final scroll = find.byKey(const Key('home-scroll'));
          for (var i = 0; i < 12; i++) {
            await tester.drag(scroll, const Offset(0, -400));
            await tester.pump();
          }
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'scrolled ×$scale');
        }
      }, variant: both);
    }
  }

  testWidgets('search: clear button and «Отмена»', (tester) async {
    await _pumpHome(tester);
    final field = find.byKey(const Key('home-search'));
    expect(find.byKey(const Key('search-cancel')), findsNothing);

    await tester.tap(field);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('search-cancel')), findsOneWidget);

    await tester.enterText(field, 'подгузники');
    await tester.pump();
    expect(find.byKey(const Key('search-clear')), findsOneWidget);
    await tester.tap(find.byKey(const Key('search-clear')));
    await tester.pump();
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);

    await tester.enterText(field, 'салфетки');
    await tester.tap(find.byKey(const Key('search-cancel')));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(field).controller!.text, isEmpty);
    expect(find.byKey(const Key('search-cancel')), findsNothing);
    expect(
      tester.getSize(find.byType(IosSearchField)).height,
      greaterThanOrEqualTo(44),
    );
  }, variant: ios);

  testWidgets('carousel: «Баннер N из M», swipe up changes the banner', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pumpHome(tester);
    final carousel = find.bySemanticsLabel(RegExp(r'^Баннер 1 из \d'));
    expect(carousel, findsOneWidget);
    tester.semantics.increase(find.semantics.byLabel(RegExp(r'^Баннер 1 из')));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp(r'^Баннер 2 из \d')), findsOneWidget);
    handle.dispose();
  }, variant: ios);

  testWidgets('tab bar: tabs announce position and selection', (tester) async {
    final handle = tester.ensureSemantics();
    await _pumpHome(tester);
    final home = tester.getSemantics(find.byKey(const Key('nav-Главная')));
    expect(home.label, contains('вкладка 1 из 5'));
    expect(home.flagsCollection.isSelected, Tristate.isTrue);
    final cart = tester.getSemantics(find.byKey(const Key('nav-Корзина')));
    expect(cart.label, contains('вкладка 4 из 5'));
    expect(cart.flagsCollection.isSelected, Tristate.isFalse);

    await tester.tap(find.byKey(const Key('nav-Каталог')));
    await tester.pumpAndSettle();
    expect(
      tester
          .getSemantics(find.byKey(const Key('nav-Каталог')))
          .flagsCollection
          .isSelected,
      Tristate.isTrue,
    );
    handle.dispose();
  }, variant: ios);

  testWidgets('tab bar: frosted glass, solid with Increase Contrast', (
    tester,
  ) async {
    await _pumpHome(tester);
    expect(
      find.descendant(
        of: find.byType(YoBottomNav),
        matching: find.byType(BackdropFilter),
      ),
      findsOneWidget,
    );
    await _pumpHome(tester, highContrast: true);
    expect(
      find.descendant(
        of: find.byType(YoBottomNav),
        matching: find.byType(BackdropFilter),
      ),
      findsNothing,
    );
  }, variant: ios);

  testWidgets('HIG guidelines on Home: 44 pt targets, labels, contrast', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pumpHome(tester);
    await expectLater(tester, meetsGuideline(iOSTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await expectLater(tester, meetsGuideline(textContrastGuideline));
    handle.dispose();
  }, variant: ios);
}
