import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/models/order.dart';
import 'package:yokomarket/providers/address_provider.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/providers/notifications_provider.dart';
import 'package:yokomarket/providers/orders_provider.dart';
import 'package:yokomarket/screens/notifications_screen.dart';
import 'package:yokomarket/screens/invite_screen.dart';
import 'package:yokomarket/screens/order_detail_screen.dart';
import 'package:yokomarket/screens/orders_screen.dart';
import 'package:yokomarket/screens/personal_data_screen.dart';
import 'package:yokomarket/screens/wallet_screen.dart';
import 'package:yokomarket/screens/profile_screen.dart';
import 'package:yokomarket/services/auth_service.dart';
import 'package:yokomarket/services/loyalty_api.dart';
import 'package:yokomarket/services/notifications_api.dart';
import 'package:yokomarket/services/orders_api.dart';
import 'package:yokomarket/services/preview_auth.dart';
import 'package:yokomarket/services/wallet_api.dart';
import 'package:yokomarket/theme/app_theme.dart';

final _now = DateTime(2026, 11, 20, 15, 0);

class _Orders extends OrdersApi {
  _Orders(this.orders);
  final List<OrderSummary> orders;

  @override
  Future<List<OrderSummary>> getOrders({required String token}) async => orders;
}

class _Guest extends AuthService {
  @override
  Future<bool> hasSession() async => false;

  @override
  Future<String?> getAccessToken() async => null;
}

OrderSummary _order(String status) => OrderSummary(
  id: 'demo-order-1042',
  orderNumber: 'A-1042',
  status: status,
  totalAmount: 13170,
  items: const [],
  address: 'г. Алматы, пр. Абая, 10',
  createdAt: _now,
  promoDiscount: 0,
  bonusUsed: 0,
);

late NotificationsProvider _notifications;

Future<void> _pump(
  WidgetTester tester, {
  required Widget home,
  bool guest = false,
  List<OrderSummary> orders = const [],
  Size size = const Size(390, 844),
  double scale = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = AuthProvider(
    authService: guest ? _Guest() : PreviewAuthService(),
  );
  await auth.init();
  _notifications = NotificationsProvider(
    api: MockNotificationsApi(delay: Duration.zero, now: _now),
  );
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider(
            create: (_) => OrdersProvider(api: _Orders(orders)),
          ),
          ChangeNotifierProvider(create: (_) => AddressProvider()),
          ChangeNotifierProvider.value(value: _notifications),
        ],
        child: MaterialApp(
          theme: AppTheme.light,
          debugShowCheckedModeBanner: false,
          home: home,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

ProfileScreen _profile() => ProfileScreen(
  walletApi: MockWalletApi(delay: Duration.zero, clock: () => _now),
  loyaltyApi: MockLoyaltyApi(delay: Duration.zero),
);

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

  group('Profile', () {
    testWidgets('header, level card from the server numbers, invite, unread', (
      tester,
    ) async {
      await _pump(tester, home: _profile());

      expect(find.text('Айгерим Бекова'), findsOneWidget);
      expect(
        find.byWidgetPredicate(
          (w) => w is Text && w.semanticsLabel == '+7 701 234 56 78',
        ),
        findsOneWidget,
      );

      // MockWalletApi: 62 500 ₸ this month → 3 %, 37 500 ₸ to 5 %.
      expect(find.text('Кэшбэк 3 %'), findsOneWidget);
      expect(
        tester
            .widget<Text>(find.byKey(const Key('profile-level-caption')))
            .data,
        startsWith('Ещё 37\u00A0500\u00A0₸ до 5\u00A0%'),
      );
      // Ladder from LoyaltyRules.
      for (final p in ['3 %', '5 %', '10 %']) {
        expect(find.text(p), findsOneWidget);
      }
      // Actual spend vs the next threshold, from the server numbers.
      expect(
        find.text(
          'Покупки за месяц: 62\u00A0500\u00A0₸ из 100\u00A0000\u00A0₸',
        ),
        findsOneWidget,
      );
      // Maximum cashback labelled separately from the actual one.
      expect(find.text('Уровни кэшбэка · максимум 10 %'), findsOneWidget);
      // YoCoin from the profile, not from the mock wallet — the main figure,
      // shown once (the «История YoCoin» row no longer repeats it).
      expect(
        tester.widget<Text>(find.byKey(const Key('profile-yocoin'))).data,
        '4 200',
      );
      expect(find.text('4 200'), findsOneWidget);

      expect(
        find.textContaining('300 YoCoin за каждого друга'),
        findsOneWidget,
      );
      // 4 unread in the mock feed.
      expect(_notifications.unreadCount, 4);
      expect(find.bySemanticsLabel('Уведомления, 4 новых'), findsOneWidget);
      // The old «Игры — скоро» row did nothing.
      expect(find.text('Игры'), findsNothing);
    });

    for (final (w, scale, platform) in [
      for (final w in [320.0, 375.0, 390.0, 402.0, 430.0])
        for (final scale in [1.0, 2.0]) (w, scale, TargetPlatform.iOS),
      (360.0, 1.0, TargetPlatform.android),
      (390.0, 2.0, TargetPlatform.android),
    ]) {
      testWidgets('${platform.name} ${w.toInt()} pt ×$scale: no overflow, '
          'every destination reachable, title and tiles laid out', (
        tester,
      ) async {
        await _pump(
          tester,
          home: _profile(),
          size: Size(w, w < 340 ? 568 : 844),
          scale: scale,
          orders: [_order('delivered')],
        );
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('profile-title')), findsOneWidget);
        final edit = tester.getSize(find.byKey(const Key('profile-edit')));
        expect(edit.width, greaterThanOrEqualTo(44));
        expect(edit.height, greaterThanOrEqualTo(44));

        // Two tiles side by side only where both labels fit.
        await tester.scrollUntilVisible(
          find.byKey(const Key('profile-notifications')),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        final orders = tester.getRect(find.byKey(const Key('profile-orders')));
        final notif = tester.getRect(
          find.byKey(const Key('profile-notifications')),
        );
        final sideBySide = (orders.top - notif.top).abs() < 1;
        // Stacked at large text and on the narrowest phone.
        if (scale > 1.5 || w < 340) expect(sideBySide, isFalse);
        if (scale == 1 && w >= 375) expect(sideBySide, isTrue);
        // Labels never split inside a word.
        for (final label in ['Мои заказы', 'Уведомления']) {
          final p = tester.renderObject<RenderParagraph>(find.text(label));
          final lines = p
              .getBoxesForSelection(
                TextSelection(baseOffset: 0, extentOffset: label.length),
              )
              .map((b) => b.top.round())
              .toSet()
              .length;
          expect(
            lines,
            lessThanOrEqualTo(label.split(' ').length),
            reason: '$label: $lines lines',
          );
        }
        expect(orders.height, greaterThanOrEqualTo(44));

        for (final title in [
          'Повторить последний заказ',
          'Мой кошелёк',
          'История YoCoin',
          'Мои адреса',
          'Доставка и оплата',
          'Поддержка и вопросы',
          'Найти старые заказы',
          'Личные данные',
          'Настройки',
          'Выйти',
        ]) {
          await tester.scrollUntilVisible(
            find.text(title),
            200,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.text(title), findsOneWidget, reason: title);
          expect(tester.takeException(), isNull, reason: title);
        }
        // The last row ends above the bottom of the list (nothing hidden).
        final list = tester.getRect(find.byKey(const Key('profile-list')));
        await tester.drag(
          find.byKey(const Key('profile-list')),
          const Offset(0, -3000),
        );
        await tester.pumpAndSettle();
        expect(
          tester.getRect(find.byKey(const Key('profile-logout'))).bottom,
          lessThanOrEqualTo(list.bottom),
        );
      }, variant: TargetPlatformVariant.only(platform));
    }

    for (final (key, type) in [
      ('profile-orders', OrdersScreen),
      ('profile-notifications', NotificationsScreen),
      ('profile-level-card', WalletScreen),
      ('profile-invite', InviteScreen),
      ('profile-edit', PersonalDataScreen),
    ]) {
      testWidgets('$key opens $type', (tester) async {
        await _pump(tester, home: _profile());
        await tester.tap(find.byKey(Key(key)));
        await tester.pumpAndSettle();
        expect(find.byType(type), findsOneWidget);
      });
    }

    testWidgets('Настройки opens settings', (tester) async {
      await _pump(tester, home: _profile());
      await tester.scrollUntilVisible(
        find.text('Настройки'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text('Настройки'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Настройки'));
      // Settings shows a loading indicator while it reads device settings.
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.widgetWithText(AppBar, 'Настройки'), findsOneWidget);
    });

    testWidgets('logout asks first', (tester) async {
      await _pump(tester, home: _profile());
      await tester.scrollUntilVisible(
        find.byKey(const Key('profile-logout')),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.tap(find.byKey(const Key('profile-logout')));
      await tester.pumpAndSettle();
      expect(find.text('Выйти из аккаунта?'), findsOneWidget);
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(find.text('Выйти из аккаунта?'), findsNothing);
    });

    testWidgets('guest: perks from the loyalty rules and a login button', (
      tester,
    ) async {
      await _pump(tester, home: _profile(), guest: true);
      expect(find.text('Войдите в аккаунт'), findsOneWidget);
      expect(find.text('1 000 YoCoin за регистрацию'), findsOneWidget);
      expect(find.text('Кэшбэк до 10 % каждый месяц'), findsOneWidget);
      expect(find.byKey(const Key('profile-login')), findsOneWidget);
    });

    testWidgets('no overflow at 360 dp × 1.5', (tester) async {
      await _pump(
        tester,
        home: _profile(),
        size: const Size(360, 740),
        scale: 1.5,
      );
      expect(tester.takeException(), isNull);
      await tester.drag(
        find.byKey(const Key('profile-list')),
        const Offset(0, -3000),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Notifications', () {
    testWidgets('grouped by day, unread dots, «Прочитать все»', (tester) async {
      await _pump(tester, home: NotificationsScreen(now: _now));

      expect(find.text('Сегодня'), findsOneWidget);
      expect(find.text('Вчера'), findsOneWidget);
      expect(find.text('Заказ A-1042 доставлен'), findsOneWidget);
      expect(find.text('Доставлен'), findsOneWidget); // status chip
      expect(find.byKey(const Key('unread-n1')), findsOneWidget);
      expect(find.byKey(const Key('unread-n5')), findsNothing);

      await tester.tap(find.byKey(const Key('notifications-read-all')));
      await tester.pumpAndSettle();
      expect(_notifications.unreadCount, 0);
      expect(find.byKey(const Key('unread-n1')), findsNothing);
      expect(find.byKey(const Key('notifications-read-all')), findsNothing);
    });

    testWidgets('order notification opens that order and is marked read', (
      tester,
    ) async {
      await _pump(
        tester,
        home: NotificationsScreen(now: _now),
        orders: [_order('delivered')],
      );
      await tester.tap(find.text('Заказ A-1042 в пути'));
      await tester.pumpAndSettle();
      expect(find.byType(OrderDetailScreen), findsOneWidget);
      expect(_notifications.unreadCount, 3);
    });

    testWidgets('no overflow at 360 dp × 1.5', (tester) async {
      await _pump(
        tester,
        home: NotificationsScreen(now: _now),
        size: const Size(360, 740),
        scale: 1.5,
      );
      expect(tester.takeException(), isNull);
    });
  });
}
