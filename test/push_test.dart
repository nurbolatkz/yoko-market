import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/services/push_service.dart';
import 'package:yokomarket/widgets/push/push_prompt.dart';

class _FakeMessaging implements PushMessaging {
  PushPermission perm = PushPermission.notAsked;
  PushPermission answer = PushPermission.granted;
  String? fcmToken = 'fcm-1';
  bool deleted = false;
  PushMessage? initial;
  final refresh = StreamController<String>.broadcast();
  final fg = StreamController<PushMessage>.broadcast();
  final opened = StreamController<PushMessage>.broadcast();

  @override
  Future<void> init() async {}
  @override
  Future<PushPermission> permission() async => perm;
  @override
  Future<PushPermission> requestPermission() async => perm = answer;
  @override
  Future<String?> token() async => fcmToken;
  @override
  Future<void> deleteToken() async => deleted = true;
  @override
  Stream<String> get onTokenRefresh => refresh.stream;
  @override
  Stream<PushMessage> get onForeground => fg.stream;
  @override
  Stream<PushMessage> get onOpened => opened.stream;
  @override
  Future<PushMessage?> initialMessage() async => initial;
}

class _FakeApi implements PushTokenApi {
  final registered = <(String, String)>[];
  final unregistered = <String>[];

  @override
  Future<void> register(String authToken, String pushToken) async =>
      registered.add((authToken, pushToken));

  @override
  Future<void> unregister(String authToken) async =>
      unregistered.add(authToken);
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PushService.incoming.value = null;
  });

  group('PushTarget.fromData', () {
    test('a gift or promo link opens that screen', () {
      final gift = PushTarget.fromData({
        'type': 'gift_card',
        'link': 'https://app.yoko-sun.kz/gift/K7QM-29XT-H4PB',
      });
      expect(gift, isA<GiftTarget>());
      expect((gift as GiftTarget).code, 'K7QM29XTH4PB');

      final promo = PushTarget.fromData({
        'link': 'https://app.yoko-sun.kz/promo/giveaway-december',
      });
      expect((promo as PromoTarget).id, 'giveaway-december');
    });

    test('order status opens the order', () {
      final t = PushTarget.fromData({
        'type': 'order_status',
        'order_id': '8f1c',
        'order_number': 'A-1042',
      });
      expect(t, isA<OrderTarget>());
      expect((t as OrderTarget).id, '8f1c');
      expect(t.number, 'A-1042');
    });

    test('cashback → wallet, promo id, anything else → feed', () {
      expect(PushTarget.fromData({'type': 'cashback'}), isA<WalletTarget>());
      expect(
        (PushTarget.fromData({
          'type': 'promo',
          'promo_id': 'p1',
        }) as PromoTarget).id,
        'p1',
      );
      expect(PushTarget.fromData({'type': 'order_status'}), isA<FeedTarget>());
      expect(PushTarget.fromData({}), isA<FeedTarget>());
      expect(
        PushTarget.fromData({'link': 'https://evil.example/gift/x y'}),
        isA<FeedTarget>(),
      );
    });
  });

  group('PushService', () {
    late _FakeMessaging fm;
    late _FakeApi api;
    late PushService push;

    setUp(() async {
      fm = _FakeMessaging();
      api = _FakeApi();
      push = PushService(fm, api: api);
      await push.start();
    });

    test('no token is sent before the customer allows push', () async {
      await push.signedIn('jwt');
      expect(api.registered, isEmpty);
    });

    test('allowed: token sent at sign-in and again when it rotates', () async {
      fm.perm = PushPermission.granted;
      await push.signedIn('jwt');
      expect(api.registered, [('jwt', 'fcm-1')]);
      fm.refresh.add('fcm-2');
      await Future<void>.delayed(Duration.zero);
      expect(api.registered.last, ('jwt', 'fcm-2'));
    });

    test('enable asks the system, then sends the token', () async {
      final p = await push.enable('jwt');
      expect(p, PushPermission.granted);
      expect(api.registered, [('jwt', 'fcm-1')]);
    });

    test('declined in the system prompt: nothing is sent', () async {
      fm.answer = PushPermission.denied;
      expect(await push.enable('jwt'), PushPermission.denied);
      expect(api.registered, isEmpty);
    });

    test('sign-out removes the token from the server and the phone', () async {
      fm.perm = PushPermission.granted;
      await push.signedIn('jwt');
      await push.signedOut('jwt');
      expect(api.unregistered, ['jwt']);
      expect(fm.deleted, isTrue);
      fm.refresh.add('fcm-3');
      await Future<void>.delayed(Duration.zero);
      expect(api.registered, hasLength(1));
    });

    test('soft ask: once, and only before the system prompt', () async {
      expect(await push.shouldAsk(), isTrue);
      await push.markAsked();
      expect(await push.shouldAsk(), isFalse);

      SharedPreferences.setMockInitialValues({});
      fm.perm = PushPermission.denied;
      expect(await push.shouldAsk(), isFalse);
    });

    test('a tapped push becomes the incoming target', () async {
      fm.opened.add(
        const PushMessage(data: {'type': 'order_status', 'order_id': '1'}),
      );
      await Future<void>.delayed(Duration.zero);
      expect(PushService.incoming.value, isA<OrderTarget>());
    });

    test('the push that opened the app is taken once', () async {
      fm.initial = const PushMessage(data: {'type': 'cashback'});
      final p = PushService(fm, api: api);
      await p.start();
      expect(p.takeInitial(), isA<WalletTarget>());
      expect(p.takeInitial(), isNull);
    });

    test('foreground pushes reach the app', () async {
      final got = <PushMessage>[];
      push.foreground.listen(got.add);
      fm.fg.add(const PushMessage(title: 'Заказ в пути'));
      await Future<void>.delayed(Duration.zero);
      expect(got.single.title, 'Заказ в пути');
    });
  });

  group('UI', () {
    Widget host(void Function(BuildContext) onTap) => MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: TextButton(
              key: const Key('go'),
              onPressed: () => onTap(context),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );

    testWidgets('soft ask returns true on «Включить»', (tester) async {
      bool? result;
      await tester.pumpWidget(
        host((c) async => result = await showPushAskSheet(c)),
      );
      await tester.tap(find.byKey(const Key('go')));
      await tester.pumpAndSettle();
      expect(find.text('Сообщим, когда заказ в пути'), findsOneWidget);
      await tester.tap(find.byKey(const Key('push-ask-yes')));
      await tester.pumpAndSettle();
      expect(result, isTrue);
    });

    testWidgets('soft ask returns false on «Не сейчас»', (tester) async {
      bool? result;
      await tester.pumpWidget(
        host((c) async => result = await showPushAskSheet(c)),
      );
      await tester.tap(find.byKey(const Key('go')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('push-ask-later')));
      await tester.pumpAndSettle();
      expect(result, isFalse);
    });

    testWidgets('banner shows the push and «Открыть» opens it', (tester) async {
      var opened = 0;
      await tester.pumpWidget(
        host(
          (c) => showPushBanner(
            c,
            const PushMessage(
              title: 'Заказ A-1042 в пути',
              body: 'Курьер выехал',
            ),
            onOpen: () => opened++,
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('go')));
      await tester.pumpAndSettle();
      expect(find.text('Заказ A-1042 в пути'), findsOneWidget);
      expect(find.text('Курьер выехал'), findsOneWidget);
      await tester.tap(find.text('Открыть'));
      await tester.pumpAndSettle();
      expect(opened, 1);
    });

    testWidgets('a push without text shows no banner', (tester) async {
      await tester.pumpWidget(
        host((c) => showPushBanner(c, const PushMessage(), onOpen: () {})),
      );
      await tester.tap(find.byKey(const Key('go')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('push-banner')), findsNothing);
    });
  });
}
