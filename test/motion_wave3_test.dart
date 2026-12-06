import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/models/wallet.dart';
import 'package:yokomarket/preview/preview_fixtures.dart';
import 'package:yokomarket/providers/market_provider.dart';
import 'package:yokomarket/screens/promotion_detail_screen.dart';
import 'package:yokomarket/services/wallet_api.dart';
import 'package:yokomarket/theme/app_theme.dart';
import 'package:yokomarket/widgets/gift/gift_card_flip.dart';
import 'package:yokomarket/widgets/ui/flip_countdown.dart';

Widget _app(Widget child, {bool reduce = false, double scale = 1}) =>
    MaterialApp(
      theme: AppTheme.light,
      home: MediaQuery(
        data: MediaQueryData(
          disableAnimations: reduce,
          textScaler: TextScaler.linear(scale),
        ),
        child: Scaffold(
          body: Padding(padding: const EdgeInsets.all(16), child: child),
        ),
      ),
    );

class _Giveaway extends PreviewCatalogDataSource {
  @override
  Future<Map<String, dynamic>> getBannerById(String id) async => {
    'id': id,
    'title': 'Розыгрыш iPhone',
    'promo_type': 'giveaway',
    'is_ended': false,
    'valid_until': DateTime.now()
        .add(const Duration(days: 3, hours: 5))
        .toIso8601String(),
  };
}

void main() {
  group('GiftCardFlip', () {
    final activation = GiftCardActivation(
      amount: 20000,
      giftBalance: 25000,
      expiresAt: null,
      background: MockWalletApi.designs.backgrounds[3],
      occasion: MockWalletApi.designs.occasions[2],
    );

    testWidgets('turns from the code side to the designed front', (
      tester,
    ) async {
      await tester.pumpWidget(
        _app(GiftCardFlip(activation: activation, code: 'K7QM-29XT-H4PB')),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const Key('gift-flip-back')), findsOneWidget);
      expect(find.text('K7QM-29XT-H4PB'), findsOneWidget);
      // The front is only there invisibly, to size the back.
      final stamp = find.byKey(const Key('gift-flip-stamp'));
      expect(
        find.descendant(of: find.byType(Opacity), matching: stamp),
        findsOneWidget,
      );
      expect(
        tester
            .widget<Opacity>(
              find.ancestor(of: stamp, matching: find.byType(Opacity)).first,
            )
            .opacity,
        0,
      );

      await tester.pumpAndSettle();
      expect(find.byKey(const Key('gift-flip-back')), findsNothing);
      expect(find.byKey(const Key('gift-flip-stamp')), findsOneWidget);
      expect(find.text('Рождение малыша'), findsNothing);
      expect(
        find.bySemanticsLabel(RegExp('Подарочный сертификат YO market на 20')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduce motion: front at once', (tester) async {
      await tester.pumpWidget(
        _app(
          GiftCardFlip(activation: activation, code: 'K7QM-29XT-H4PB'),
          reduce: true,
        ),
      );
      await tester.pump();
      expect(find.byKey(const Key('gift-flip-back')), findsNothing);
      expect(find.byKey(const Key('gift-flip-stamp')), findsOneWidget);
    });
  });

  group('FlipCountdown', () {
    testWidgets('days · hours · minutes; a changed digit flips; done once', (
      tester,
    ) async {
      var now = DateTime(2026, 12, 6, 12);
      var done = 0;
      final until = now.add(
        const Duration(days: 1, hours: 2, minutes: 3, seconds: 30),
      );
      await tester.pumpWidget(
        _app(FlipCountdown(until: until, now: () => now, onDone: () => done++)),
      );
      String group(String key) => tester
          .widgetList<Text>(
            find.descendant(
              of: find.byKey(Key(key)),
              matching: find.descendant(
                of: find.byKey(const Key('flip-digit-current')),
                matching: find.byType(Text),
              ),
            ),
          )
          .map((t) => t.data)
          .join();
      expect(group('countdown-days'), '01');
      expect(group('countdown-hours'), '02');
      expect(group('countdown-minutes'), '04', reason: 'rounded up');
      expect(
        find.bySemanticsLabel('Осталось 1 день 2 часа 4 минуты'),
        findsOneWidget,
      );

      // 30 s later the minute boundary passes: 04 → 03.
      now = now.add(const Duration(seconds: 30));
      await tester.pump(const Duration(seconds: 30));
      await tester.pump(const Duration(milliseconds: 90));
      final minutes = find.descendant(
        of: find.byKey(const Key('countdown-minutes')),
        matching: find.byType(Transform),
      );
      expect(minutes, findsWidgets, reason: 'the units digit is flipping');
      await tester.pumpAndSettle();
      expect(group('countdown-minutes'), '03');

      // Jump to the end.
      now = until;
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(group('countdown-days') + group('countdown-minutes'), '0000');
      expect(done, 1);
      await tester.pump(const Duration(minutes: 5));
      expect(done, 1, reason: 'no timer after the end');
    });

    testWidgets('no overflow at 320 pt with 2× text', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final now = DateTime(2026, 12, 6, 12);
      await tester.pumpWidget(
        _app(
          FlipCountdown(
            until: now.add(const Duration(days: 12, hours: 5)),
            now: () => now,
          ),
          scale: 2,
        ),
      );
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('a live giveaway shows «До конца розыгрыша»', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => MarketProvider(
          catalogDataSource: _Giveaway(),
          homeInfoLoader: previewHomeInfo,
        ),
        child: MaterialApp(
          theme: AppTheme.light,
          home: const PromotionDetailScreen(bannerId: 'g1'),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('До конца розыгрыша'), findsOneWidget);
    expect(find.byKey(const Key('promo-countdown')), findsOneWidget);
  });
}
