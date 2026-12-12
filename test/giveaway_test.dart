import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/models/giveaway.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/screens/giveaway_screen.dart';
import 'package:yokomarket/screens/giveaways_screen.dart';
import 'package:yokomarket/services/auth_service.dart';
import 'package:yokomarket/services/giveaway_api.dart';
import 'package:yokomarket/services/pending_promo.dart';
import 'package:yokomarket/services/preview_auth.dart';
import 'package:yokomarket/theme/app_theme.dart';
import 'package:yokomarket/widgets/ui/celebration.dart';
import 'package:yokomarket/widgets/ui/flip_countdown.dart';

class _Guest extends AuthService {
  @override
  Future<bool> hasSession() async => false;

  @override
  Future<String?> getAccessToken() async => null;
}

/// 404 for one id, network error for another.
class _Failing implements GiveawayApi {
  int calls = 0;

  @override
  Future<Giveaway> get(String? token, String id) async {
    calls++;
    final ro = RequestOptions(path: '/giveaways/$id');
    if (id == 'gone') {
      throw DioException(
        requestOptions: ro,
        response: Response(requestOptions: ro, statusCode: 404),
      );
    }
    throw DioException(requestOptions: ro);
  }

  @override
  Future<Giveaway> join(String token, String id) => throw UnimplementedError();

  @override
  Future<List<Giveaway>> list(String? token) async =>
      throw DioException(requestOptions: RequestOptions(path: '/giveaways'));
}

void main() {
  late MockGiveawayApi api;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    api = MockGiveawayApi(delay: Duration.zero);
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pump(
    WidgetTester tester,
    Widget home, {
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
          home: home,
        ),
      ),
    );
    await settle(tester);
  }

  Future<void> reveal(WidgetTester tester, Finder f) => tester
      .scrollUntilVisible(f, 150, scrollable: find.byType(Scrollable).first);

  group('PendingPromo.idFromUri', () {
    test('accepts /promo/<id>, rejects others', () {
      expect(
        PendingPromo.idFromUri(
          Uri.parse('https://app.yoko-sun.kz/promo/giveaway-december'),
        ),
        'giveaway-december',
      );
      expect(
        PendingPromo.idFromUri(Uri.parse('https://app.yoko-sun.kz/promo/42')),
        '42',
      );
      for (final u in [
        'https://app.yoko-sun.kz/gift/K7QM-29XT-H4PB',
        'https://app.yoko-sun.kz/promo/',
        'https://app.yoko-sun.kz/promo/a%20b',
      ]) {
        expect(PendingPromo.idFromUri(Uri.parse(u)), isNull, reason: u);
      }
    });
  });

  testWidgets('guest: landing with prize, countdown, steps and pinned CTA', (
    tester,
  ) async {
    await pump(
      tester,
      GiveawayScreen(id: MockGiveawayApi.activeId, api: api),
      guest: true,
    );
    expect(find.text('Новогодний розыгрыш'), findsOneWidget);
    expect(find.textContaining('Покупайте подарки'), findsOneWidget);
    expect(find.text('Приз: Годовой запас подгузников'), findsOneWidget);
    expect(find.byType(FlipCountdown), findsOneWidget);
    expect(find.textContaining('Итоги — '), findsOneWidget);
    // One pinned action: sign in and take part.
    final cta = find.byKey(const Key('giveaway-sign-in'));
    expect(cta.hitTestable(), findsOneWidget);
    expect(find.text('Войти и участвовать'), findsOneWidget);
    expect(find.byKey(const Key('giveaway-join')), findsNothing);
    await reveal(tester, find.byKey(const Key('giveaway-step-2')));
    expect(find.text('Как участвовать'), findsOneWidget);
    expect(find.text('+1 билет за каждые 10 000 ₸ в заказе'), findsOneWidget);
    expect(find.text('Шаг 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('steps: server cards win; else built from the ticket rules', (
    tester,
  ) async {
    final g = Giveaway.fromJson({
      'id': 'g1',
      'title': 'Розыгрыш',
      'status': 'active',
      'join_required': true,
      'ticket_per_amount': 15000,
      'rules': <String>[],
    });
    expect(g.landingSteps.map((s) => s.title), [
      'Нажмите «Участвовать»',
      'Оформите заказ',
    ]);
    expect(g.landingSteps.last.text, contains('15\u00A0000 ₸'));
    final server = Giveaway.fromJson({
      'id': 'g2',
      'title': 'Розыгрыш',
      'status': 'active',
      'subtitle': '  ',
      'rules': ['Только оплаченные заказы'],
      'steps': [
        {'title': 'Купите от 10 000 ₸', 'image_url': 'https://x/1.jpg'},
        {'title': ''},
      ],
    });
    expect(server.subtitle, isNull);
    expect(server.landingSteps, hasLength(1));
    expect(server.landingSteps.single.imageUrl, 'https://x/1.jpg');
  });

  testWidgets('landing fits 320 pt at 1.5× text', (tester) async {
    await pump(
      tester,
      GiveawayScreen(id: MockGiveawayApi.activeId, api: api),
      size: const Size(320, 640),
      scale: 1.5,
    );
    await reveal(tester, find.byKey(const Key('giveaway-tickets')));
    expect(tester.takeException(), isNull);
  });

  testWidgets('«Участвовать» → the ticket pops in with confetti', (
    tester,
  ) async {
    await pump(tester, GiveawayScreen(id: MockGiveawayApi.activeId, api: api));
    final join = find.byKey(const Key('giveaway-join'));
    expect(join.hitTestable(), findsOneWidget);
    expect(find.byType(ConfettiBurst), findsNothing);
    await tester.tap(join);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(join, findsNothing);
    // The pinned button now sends to the catalog for more tickets.
    expect(find.text('Получить ещё билеты'), findsOneWidget);
    expect(find.byType(ConfettiBurst), findsOneWidget);
    await reveal(tester, find.byKey(const Key('giveaway-ticket-004217')));
    // Out from under the pinned button.
    await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
    await tester.pump(const Duration(milliseconds: 100));
    // Touches still reach the page under the confetti.
    expect(
      find.byKey(const Key('giveaway-ticket-004217')).hitTestable(),
      findsOneWidget,
    );
    expect(find.text('У вас 1 билет'), findsOneWidget);
    final ticket = find.byKey(const Key('giveaway-ticket-004217'));
    expect(ticket, findsOneWidget);
    // Mid-drop the ticket is still scaled down.
    final scale = find.descendant(of: ticket, matching: find.byType(Transform));
    expect(scale, findsWidgets);
    await tester.pumpAndSettle();
    // VoiceOver reads the card as one item, the ticket number included.
    expect(find.bySemanticsLabel(RegExp('Билет номер 004217')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('finished: winners and my tickets, no countdown', (tester) async {
    await pump(
      tester,
      GiveawayScreen(id: MockGiveawayApi.finishedId, api: api),
    );
    expect(find.byType(FlipCountdown), findsNothing);
    expect(find.byKey(const Key('giveaway-results')), findsOneWidget);
    expect(find.text('Динара С., +7 707 ••• 12 90'), findsOneWidget);
    expect(find.byKey(const Key('giveaway-you-won')), findsNothing);
    await reveal(tester, find.text('У вас 2 билета'));
    expect(find.byKey(const Key('giveaway-ticket-003105')), findsOneWidget);
    expect(find.text('Как участвовать'), findsNothing);
    // Nothing to do once drawn: no pinned button.
    expect(find.byKey(const Key('giveaway-shop')), findsNothing);
    expect(find.byKey(const Key('giveaway-join')), findsNothing);
  });

  testWidgets('not found and network error states', (tester) async {
    final failing = _Failing();
    await pump(tester, GiveawayScreen(id: 'gone', api: failing));
    expect(find.byKey(const Key('giveaway-not-found')), findsOneWidget);

    await pump(tester, GiveawayScreen(key: UniqueKey(), id: 'x', api: failing));
    expect(find.byKey(const Key('giveaway-error')), findsOneWidget);
    final before = failing.calls;
    await tester.tap(find.text('Повторить'));
    await settle(tester);
    expect(failing.calls, before + 1);
  });

  testWidgets('Profile list: current and finished, opens a giveaway', (
    tester,
  ) async {
    await pump(tester, GiveawaysScreen(api: api));
    expect(find.text('Идут сейчас'), findsOneWidget);
    expect(find.text('Завершённые'), findsOneWidget);
    expect(find.text('2 билета'), findsOneWidget);
    await tester.tap(
      find.byKey(const Key('giveaways-row-${MockGiveawayApi.activeId}')),
    );
    await tester.pumpAndSettle();
    expect(find.byType(GiveawayScreen), findsOneWidget);
    expect(find.text('Новогодний розыгрыш'), findsOneWidget);
  });

  testWidgets('Profile list: error with retry', (tester) async {
    await pump(tester, GiveawaysScreen(api: _Failing()));
    expect(find.byKey(const Key('giveaways-error')), findsOneWidget);
  });

  for (final w in const [320.0, 390.0]) {
    testWidgets('layouts at ${w.toInt()} pt ×2: no overflow', (tester) async {
      final size = Size(w, w < 340 ? 568 : 844);
      for (final home in [
        GiveawayScreen(
          key: UniqueKey(),
          id: MockGiveawayApi.activeId,
          api: api,
        ),
        GiveawayScreen(
          key: UniqueKey(),
          id: MockGiveawayApi.finishedId,
          api: api,
        ),
        GiveawaysScreen(api: api),
      ]) {
        await pump(tester, home, size: size, scale: 2);
        expect(tester.takeException(), isNull);
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -2000),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      }
    });
  }
}
