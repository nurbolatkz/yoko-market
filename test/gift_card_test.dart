import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/models/checkout_estimate.dart';
import 'package:yokomarket/models/wallet.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/screens/gift_card_screen.dart';
import 'package:yokomarket/screens/gift_purchase_screen.dart';
import 'package:yokomarket/screens/received_gift_screen.dart';
import 'package:yokomarket/services/auth_service.dart';
import 'package:yokomarket/services/pending_gift.dart';
import 'package:yokomarket/services/preview_auth.dart';
import 'package:yokomarket/services/push_service.dart';
import 'package:yokomarket/services/wallet_api.dart';
import 'package:yokomarket/theme/app_theme.dart';
import 'package:yokomarket/utils/format.dart';

/// Server-like purchase: unpaid until [paid] is set; records the method.
class _PendingApi extends MockWalletApi {
  _PendingApi() : super(delay: Duration.zero);

  String? method;
  bool paid = false;

  @override
  Future<List<PaymentMethod>> getPaymentMethods() async => const [
    PaymentMethod(code: PaymentMethod.card, name: 'Банковская карта'),
    PaymentMethod(
      code: PaymentMethod.kaspi,
      name: 'Kaspi Pay',
      url: 'https://pay.kaspi.kz/pay/yo',
    ),
  ];

  @override
  Future<GiftCardPurchase> purchaseGiftCard(
    String token, {
    required int amount,
    String? recipientPhone,
    String? message,
    String? backgroundId,
    String? occasionId,
    String? recipientName,
    String? senderName,
    DateTime? sendAt,
    String paymentMethod = PaymentMethod.kaspi,
  }) async {
    method = paymentMethod;
    return GiftCardPurchase(
      id: 'g1',
      amount: amount,
      status: 'pending_payment',
      paymentUrl: paymentMethod == PaymentMethod.card
          ? 'https://bank.example/pay/g1'
          : null,
    );
  }

  @override
  Future<GiftCardPurchase> getGiftCard(String token, String id) async =>
      GiftCardPurchase(
        id: id,
        amount: 10000,
        status: paid ? 'sold' : 'pending_payment',
        code: paid ? 'K7QM-29XT-H4PB' : null,
        shareUrl: paid ? 'https://app.yoko-sun.kz/gift/K7QM-29XT-H4PB' : null,
      );
}

/// Today's server: ignores `payment_method`, always a Kaspi link.
class _OldServerApi extends _PendingApi {
  @override
  Future<GiftCardPurchase> purchaseGiftCard(
    String token, {
    required int amount,
    String? recipientPhone,
    String? message,
    String? backgroundId,
    String? occasionId,
    String? recipientName,
    String? senderName,
    DateTime? sendAt,
    String paymentMethod = PaymentMethod.kaspi,
  }) async => GiftCardPurchase.fromJson({
    'id': 'g2',
    'status': 'pending_payment',
    'amount': amount,
    'kaspi_payment_url': 'https://pay.kaspi.kz/pay/x?amount=$amount',
  });
}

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

  /// The current step's list (TextFields inside have their own
  /// Scrollables; the step list comes first).
  Finder wizardList() => find
      .descendant(
        of: find.byKey(const ValueKey('gift-wizard')),
        matching: find.byType(Scrollable),
      )
      .first;

  /// Scrolls the wizard step to [key] and taps it — also the bottom
  /// button, pinned or (with large text) ending the list.
  Future<void> press(WidgetTester tester, String key) async {
    final b = find.byKey(Key(key));
    if (b.evaluate().isEmpty) {
      await tester.scrollUntilVisible(b, 150, scrollable: wizardList());
    }
    await tester.ensureVisible(b);
    await tester.pumpAndSettle();
    await tester.tap(b);
    await tester.pumpAndSettle();
  }

  Future<void> toTop(WidgetTester tester) async {
    await tester.drag(wizardList(), const Offset(0, 2000));
    await tester.pumpAndSettle();
  }

  testWidgets('wizard step 1: occasion, background and amount update the '
      'preview', (tester) async {
    await pump(tester, home: GiftPurchaseScreen(api: api));
    expect(find.text('1 из 3 · Дизайн и сумма'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('gift-preview-greeting'))).data,
      'С днём рождения!',
    );

    await press(tester, 'gift-occasion-nauryz');
    await toTop(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('gift-preview-greeting'))).data,
      'Наурыз құтты болсын!',
    );
    await press(tester, 'gift-occasion-none');
    await toTop(tester);
    expect(find.byKey(const Key('gift-preview-greeting')), findsNothing);

    await press(tester, 'gift-bg-night');
    await press(tester, 'gift-amount-20000');
    await toTop(tester);
    expect(
      tester.widget<Text>(find.byKey(const Key('gift-preview-amount'))).data,
      '20 000 ₸',
    );
    expect(
      find.bySemanticsLabel('Фон Ночь'),
      findsOneWidget,
      reason: 'swatches are announced by name',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('gift by link: wizard → pay → code + share; the code activates '
      'and the gift is listed', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('gift-give')));
    await tester.pumpAndSettle();
    expect(find.byType(GiftPurchaseScreen), findsOneWidget);

    await press(tester, 'gift-amount-10000');
    await press(tester, 'gift-next');

    expect(find.text('2 из 3 · Кому и когда'), findsOneWidget);
    expect(
      find.byKey(const Key('gift-when-now')),
      findsNothing,
      reason: 'no schedule for a link the buyer sends',
    );
    await tester.enterText(
      find.byKey(const Key('gift-recipient-name')),
      'Асель',
    );
    await press(tester, 'gift-add-message');
    await tester.enterText(find.byKey(const Key('gift-message')), 'Ура!');
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gift-preview-name')), findsOneWidget);
    await press(tester, 'gift-next');

    expect(find.text('3 из 3 · Проверка'), findsOneWidget);
    final review = find.byKey(const Key('gift-review'));
    expect(
      find.descendant(of: review, matching: find.text('10 000 ₸')),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: review,
        matching: find.text('Асель, ссылкой, отправите сами'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(of: review, matching: find.text('«Ура!»')),
      findsOneWidget,
    );
    // Same methods as checkout; the card is preselected (nothing used yet).
    expect(find.byKey(const Key('gift-payment')), findsOneWidget);
    expect(find.text('Оплатить 10 000 ₸ картой'), findsOneWidget);
    await press(tester, 'payment-kaspi');
    expect(find.text('Оплатить 10 000 ₸ через Kaspi'), findsOneWidget);
    await press(tester, 'gift-pay');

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
    expect(find.textContaining('Асель · Ссылкой'), findsOneWidget);
  });

  testWidgets('back walks the steps before leaving the wizard', (tester) async {
    await pump(tester);
    await tester.tap(find.byKey(const Key('gift-give')));
    await tester.pumpAndSettle();
    await press(tester, 'gift-next');
    await press(tester, 'gift-next');
    expect(find.text('3 из 3 · Проверка'), findsOneWidget);

    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    expect(find.text('2 из 3 · Кому и когда'), findsOneWidget);
    // System back (Android) also steps back.
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('1 из 3 · Дизайн и сумма'), findsOneWidget);
    await tester.tap(find.byTooltip('Назад'));
    await tester.pumpAndSettle();
    expect(find.byType(GiftPurchaseScreen), findsNothing);
  });

  group('payment method', () {
    Future<List<Uri>> toReview(
      WidgetTester tester,
      _PendingApi api, {
      Map<String, Object> prefs = const {},
    }) async {
      SharedPreferences.setMockInitialValues(prefs);
      final opened = <Uri>[];
      await pump(
        tester,
        home: GiftPurchaseScreen(
          api: api,
          pollEvery: const Duration(seconds: 1),
          openUrl: (u) async {
            opened.add(u);
            return true;
          },
        ),
      );
      await press(tester, 'gift-next');
      await press(tester, 'gift-next');
      return opened;
    }

    testWidgets('card: the bank page opens, polling flips to the code', (
      tester,
    ) async {
      final api = _PendingApi();
      final opened = await toReview(tester, api);
      await press(tester, 'gift-pay');
      expect(api.method, 'freedompay');
      expect(opened.single.toString(), 'https://bank.example/pay/g1');
      expect(find.text('Ждём оплату картой'), findsOneWidget);
      expect(find.byKey(const Key('gift-change-method')), findsOneWidget);

      api.paid = true;
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('gift-done')), findsOneWidget);
      expect(find.byKey(const Key('gift-code')), findsOneWidget);
    });

    testWidgets('Kaspi (last used) is preselected; the shop link opens and '
        'the method can be changed', (tester) async {
      final api = _PendingApi();
      final opened = await toReview(
        tester,
        api,
        prefs: {'checkout_payment_method': 'kaspi'},
      );
      expect(find.text('Оплатить 10 000 ₸ через Kaspi'), findsOneWidget);
      await press(tester, 'gift-pay');
      expect(api.method, 'kaspi');
      expect(opened.single.toString(), 'https://pay.kaspi.kz/pay/yo');
      expect(find.text('Ждём оплату в Kaspi Pay'), findsOneWidget);

      await press(tester, 'gift-check');
      expect(find.textContaining('Оплата ещё не пришла'), findsOneWidget);

      await press(tester, 'gift-change-method');
      expect(find.text('3 из 3 · Проверка'), findsOneWidget);
      await press(tester, 'payment-freedompay');
      expect(find.text('Оплатить 10 000 ₸ картой'), findsOneWidget);
    });
  });

  testWidgets('card on an older server (only kaspi_payment_url): Kaspi is '
      'not opened, the buyer can switch', (tester) async {
    final api = _OldServerApi();
    final opened = <Uri>[];
    await pump(
      tester,
      home: GiftPurchaseScreen(
        api: api,
        openUrl: (u) async {
          opened.add(u);
          return true;
        },
      ),
    );
    await press(tester, 'gift-next');
    await press(tester, 'gift-next');
    await press(tester, 'gift-pay');
    expect(opened, isEmpty);
    expect(find.textContaining('Страница оплаты не открылась'), findsOneWidget);
    await press(tester, 'gift-change-method');
    await press(tester, 'payment-kaspi');
    await press(tester, 'gift-pay');
    expect(opened.single.toString(), 'https://pay.kaspi.kz/pay/x?amount=10000');
  });

  testWidgets('the buyer\'s own number is refused before paying', (
    tester,
  ) async {
    await pump(tester, home: GiftPurchaseScreen(api: api));
    await press(tester, 'gift-next');
    await press(tester, 'gift-to-phone');
    await tester.enterText(find.byKey(const Key('gift-phone')), '7012345678');
    await tester.pumpAndSettle();
    expect(find.text('Это ваш номер — подарить себе нельзя'), findsOneWidget);
    await tester.tap(find.byKey(const Key('gift-next')));
    await tester.pumpAndSettle();
    expect(find.text('2 из 3 · Кому и когда'), findsOneWidget);
  });

  testWidgets('a gift bought for my number: «Вам подарили» → «Вам подарок» '
      '→ claim → balance; gone from the list', (tester) async {
    api.addReceived('K7QM-29XT-H4PB', id: 'r1');
    await pump(tester, home: GiftCardScreen(api: api));
    expect(find.byKey(const Key('gift-received')), findsOneWidget);
    await tester.tap(find.byKey(const Key('gift-received-r1')));
    await tester.pumpAndSettle();

    expect(find.text('Вам подарок!'), findsOneWidget);
    expect(find.text('Забрать 20 000 ₸ на баланс'), findsOneWidget);
    await tester.tap(find.byKey(const Key('received-claim')));
    await tester.pumpAndSettle();
    expect(find.text('Сертификат на 20 000 ₸ ваш'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('received-balance'))).data,
      formatMoney(20000),
    );
    await tester.tap(find.byKey(const Key('received-done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('gift-received')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('claiming twice says it is already taken', (tester) async {
    api.addReceived('DEMA-5555-CARD', id: 'r2');
    final gifts = (await tester.runAsync(() => api.getReceivedGifts('t')))!;
    await tester.runAsync(() => api.claimGift('t', 'r2'));
    await pump(tester, home: ReceivedGiftScreen(gift: gifts.single, api: api));
    await tester.tap(find.byKey(const Key('received-claim')));
    await tester.pumpAndSettle();
    expect(find.text('Карта уже активирована'), findsOneWidget);
  });

  test('push gift_received → «Вам подарок» target', () {
    final t = PushTarget.fromData({'type': 'gift_received', 'gift_id': '77'});
    expect(t, isA<ReceivedGiftTarget>());
    expect((t as ReceivedGiftTarget).id, '77');
    expect(
      (PushTarget.fromData({'type': 'gift_received'}) as ReceivedGiftTarget).id,
      isNull,
    );
  });

  testWidgets('gift by phone needs 10 digits and shows no code', (
    tester,
  ) async {
    await pump(tester, home: GiftPurchaseScreen(api: api));
    await press(tester, 'gift-next');
    await press(tester, 'gift-to-phone');
    await tester.enterText(find.byKey(const Key('gift-phone')), '70123');
    await tester.pumpAndSettle();
    final next = find.byKey(const Key('gift-next'));
    await tester.tap(next);
    await tester.pumpAndSettle();
    expect(find.text('2 из 3 · Кому и когда'), findsOneWidget);

    await tester.enterText(find.byKey(const Key('gift-phone')), '7079876543');
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(const Key('gift-when-now')),
      150,
      scrollable: wizardList(),
    );
    await press(tester, 'gift-next');
    expect(
      find.descendant(
        of: find.byKey(const Key('gift-review')),
        matching: find.text('Сразу после оплаты'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('+7 707 987 65 43'), findsOneWidget);
    await press(tester, 'gift-pay');
    expect(find.byKey(const Key('gift-done')), findsOneWidget);
    expect(find.text('Подарок отправлен'), findsOneWidget);
    expect(find.byKey(const Key('gift-code')), findsNothing);
  });

  testWidgets('a gift scheduled for later is listed as «Отправим …»', (
    tester,
  ) async {
    final p = (await tester.runAsync(
      () => api.purchaseGiftCard(
        't',
        amount: 5000,
        recipientPhone: '+77012345678',
        recipientName: 'Данияр',
        sendAt: DateTime(2026, 12, 31, 9),
      ),
    ))!;
    expect(p.status, 'scheduled');
    expect(p.paid, isTrue);
    await pump(tester);
    expect(find.text('Отправим 31 декабря, 09:00'), findsOneWidget);
    expect(find.textContaining('Данияр · +7 701'), findsOneWidget);
  });

  test('formatSendAt', () {
    expect(formatSendAt(DateTime(2026, 3, 8, 7, 5)), '8 марта, 07:05');
  });

  test('designs: fallbacks for unknown colours; occasions without a '
      'greeting', () {
    final d = GiftDesigns.fromJson({
      'backgrounds': [
        {
          'id': 'x',
          'label': 'X',
          'colors': ['nope'],
          'text': 'dark',
        },
      ],
      'occasions': [
        {'id': 'none', 'title': 'Без повода'},
      ],
    });
    expect(d.backgrounds.single.start, AppColors.brandOrange);
    expect(d.backgrounds.single.lightText, isFalse);
    expect(d.occasions.single.greeting, isNull);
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
        await press(tester, 'gift-next');
        await press(tester, 'gift-to-phone');
        await tester.enterText(
          find.byKey(const Key('gift-phone')),
          '7079876543',
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await press(tester, 'gift-next');
        expect(tester.takeException(), isNull);
        await press(tester, 'gift-pay');
        expect(find.byKey(const Key('gift-done')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
