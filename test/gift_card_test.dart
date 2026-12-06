import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/screens/gift_card_screen.dart';
import 'package:yokomarket/screens/gift_purchase_screen.dart';
import 'package:yokomarket/services/auth_service.dart';
import 'package:yokomarket/services/pending_gift.dart';
import 'package:yokomarket/services/preview_auth.dart';
import 'package:yokomarket/services/wallet_api.dart';
import 'package:yokomarket/theme/app_theme.dart';

class _Guest extends AuthService {
  @override
  Future<bool> hasSession() async => false;

  @override
  Future<String?> getAccessToken() async => null;
}

void main() {
  late MockWalletApi api;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api = MockWalletApi(
      delay: Duration.zero,
      clock: () => DateTime(2026, 12, 5, 12),
    );
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pump(
    WidgetTester tester, {
    Widget? home,
    String? initialCode,
    bool guest = false,
    Size size = const Size(390, 844),
    double scale = 1,
  }) async {
    tester.view.physicalSize = size * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) =>
            AuthProvider(authService: guest ? _Guest() : PreviewAuthService())
              ..init(),
        child: MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: home ?? GiftCardScreen(api: api, initialCode: initialCode),
        ),
      ),
    );
    await settle(tester);
  }

  group('PendingGift.codeFromUri', () {
    test('accepts /gift/<code> with or without dashes, any case', () {
      expect(
        PendingGift.codeFromUri(
          Uri.parse('https://app.yoko-sun.kz/gift/K7QM-29XT-H4PB'),
        ),
        'K7QM29XTH4PB',
      );
      expect(
        PendingGift.codeFromUri(
          Uri.parse('https://app.yoko-sun.kz/gift/k7qm29xth4pb'),
        ),
        'K7QM29XTH4PB',
      );
    });

    test('ignores other paths and malformed codes', () {
      expect(
        PendingGift.codeFromUri(
          Uri.parse('https://app.yoko-sun.kz/invite/AB2C'),
        ),
        isNull,
      );
      expect(
        PendingGift.codeFromUri(Uri.parse('https://app.yoko-sun.kz/gift/')),
        isNull,
      );
      expect(
        PendingGift.codeFromUri(Uri.parse('https://app.yoko-sun.kz/gift/OOOO')),
        isNull,
      );
    });

    test('save → consume once', () async {
      await PendingGift.save('K7QM29XTH4PB');
      expect(await PendingGift.consume(), 'K7QM29XTH4PB');
      expect(await PendingGift.consume(), isNull);
    });
  });

  testWidgets('screen: balance, both actions and how-it-works', (tester) async {
    await pump(tester);
    expect(find.byKey(const Key('gift-balance')), findsOneWidget);
    expect(find.text('0 ₸'), findsOneWidget);
    expect(find.byKey(const Key('gift-give')), findsOneWidget);
    expect(find.byKey(const Key('gift-activate')), findsOneWidget);
    expect(find.text('Как это работает'), findsOneWidget);
  });

  testWidgets('link code opens the activation sheet prefilled; activating '
      'adds to the balance', (tester) async {
    await pump(tester, initialCode: 'K7QM29XTH4PB');
    await tester.pumpAndSettle();
    expect(find.text('K7QM-29XT-H4PB'), findsOneWidget);

    await tester.tap(find.text('Активировать'));
    await tester.pumpAndSettle();
    expect(find.text('Карта на 20 000 ₸ активирована'), findsOneWidget);
    await tester.tap(find.text('Готово'));
    await settle(tester);
    await tester.pump(const Duration(milliseconds: 700)); // count-up
    expect(find.text('20 000 ₸'), findsOneWidget);
  });

  testWidgets('a guest following a link is asked to sign in first', (
    tester,
  ) async {
    await pump(tester, guest: true, initialCode: 'K7QM29XTH4PB');
    await tester.pumpAndSettle();
    expect(find.text('Вход по телефону'), findsOneWidget);
    expect(find.text('K7QM-29XT-H4PB'), findsNothing);
  });

  testWidgets('gift by link: pay → code + share; the code activates and the '
      'gift is listed', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('gift-give')));
    await tester.pumpAndSettle();
    expect(find.byType(GiftPurchaseScreen), findsOneWidget);

    await tester.tap(find.byKey(const Key('gift-amount-10000')));
    await tester.pumpAndSettle();
    expect(find.textContaining('10 000 ₸'), findsWidgets);
    await tester.tap(find.byKey(const Key('gift-pay')));
    await tester.pumpAndSettle();

    expect(find.byKey(const Key('gift-done')), findsOneWidget);
    expect(find.byKey(const Key('gift-share')), findsOneWidget);
    final code = tester
        .widget<SelectableText>(find.byKey(const Key('gift-code')))
        .data!;
    expect(code, matches(RegExp(r'^[A-Z2-9]{4}-[A-Z2-9]{4}-[A-Z2-9]{4}$')));

    // Another customer activates the minted code.
    final r = await tester.runAsync(() => api.activateGiftCard('t', code));
    expect(r!.amount, 10000);

    Navigator.of(tester.element(find.byType(GiftPurchaseScreen))).pop();
    await settle(tester);
    expect(find.text('Вы подарили'), findsOneWidget);
    expect(find.textContaining('Ссылкой'), findsOneWidget);
  });

  testWidgets('gift by phone needs 10 digits and shows no code', (
    tester,
  ) async {
    await pump(tester, home: GiftPurchaseScreen(api: api));
    await tester.tap(find.byKey(const Key('gift-to-phone')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('gift-phone')), '70123');
    await tester.pumpAndSettle();
    final pay = find.byKey(const Key('gift-pay'));
    await tester.tap(pay);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gift-done')), findsNothing);

    await tester.enterText(find.byKey(const Key('gift-phone')), '7012345678');
    await tester.pumpAndSettle();
    await tester.tap(pay);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gift-done')), findsOneWidget);
    expect(find.byKey(const Key('gift-code')), findsNothing);
  });

  for (final w in const [320.0, 375.0, 390.0, 402.0, 430.0]) {
    for (final scale in const [1.0, 2.0]) {
      testWidgets('layouts at ${w.toInt()} pt ×$scale: no overflow', (
        tester,
      ) async {
        final size = Size(w, w < 340 ? 568 : 844);
        await pump(tester, size: size, scale: scale);
        expect(tester.takeException(), isNull);

        await pump(
          tester,
          size: size,
          scale: scale,
          home: GiftPurchaseScreen(api: api),
        );
        expect(tester.takeException(), isNull);
        final pay = find.byKey(const Key('gift-pay'));
        await tester.scrollUntilVisible(
          pay,
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.tap(pay);
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('gift-done')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
