import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/providers/address_provider.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/providers/orders_provider.dart';
import 'package:yokomarket/screens/addresses_screen.dart';
import 'package:yokomarket/screens/delivery_info_screen.dart';
import 'package:yokomarket/screens/settings_screen.dart';
import 'package:yokomarket/screens/support_screen.dart';
import 'package:yokomarket/services/preview_auth.dart';
import 'package:yokomarket/theme/app_theme.dart';

import 'account_fakes.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(390, 844),
  double scale = 1,
  FakeAddressApi? addresses,
}) async {
  SharedPreferences.setMockInitialValues({});
  PackageInfo.setMockInitialValues(
    appName: 'YO market',
    packageName: 'kz.yokomarket',
    version: '1.4.0',
    buildNumber: '57',
    buildSignature: '',
  );
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = AuthProvider(authService: PreviewAuthService());
  await auth.init();
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
      child: MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider(
            create: (_) => AddressProvider(api: addresses ?? FakeAddressApi()),
          ),
          ChangeNotifierProvider(create: (_) => OrdersProvider()),
        ],
        child: MaterialApp(theme: AppTheme.light, home: home),
      ),
    ),
  );
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Map<String, Widget Function()> _screens() => {
  'addresses': () => AddressesScreen(checkoutApi: FakeCheckoutApi()),
  'settings': () => SettingsScreen(legalApi: FakeLegalApi()),
  'support': () => SupportScreen(api: FakeSupportApi()),
  'delivery': () => DeliveryInfoScreen(api: FakeCheckoutApi()),
};

void main() {
  group('Мои адреса', () {
    testWidgets('addresses, default badge, actions; add button pinned', (
      tester,
    ) async {
      await _pump(tester, AddressesScreen(checkoutApi: FakeCheckoutApi()));
      expect(find.text('Мои адреса'), findsOneWidget);
      expect(find.text('По умолчанию'), findsOneWidget);
      expect(
        find.text('г. Алматы, пр. Абая, д. 10, кв. 25, Домофон 25, 4 этаж'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('address-default-a1')), findsNothing);
      expect(find.byKey(const Key('address-default-a2')), findsOneWidget);
      expect(find.byKey(const Key('address-add')), findsOneWidget);
      final edit = tester.getSize(find.byKey(const Key('address-edit-a1')));
      expect(edit.width, greaterThanOrEqualTo(44));
    });

    testWidgets('delete asks first', (tester) async {
      await _pump(tester, AddressesScreen(checkoutApi: FakeCheckoutApi()));
      await tester.tap(find.byKey(const Key('address-delete-a2')));
      await tester.pumpAndSettle();
      expect(find.text('Удалить адрес?'), findsOneWidget);
      await tester.tap(find.byKey(const Key('address-delete-confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('address-a2')), findsNothing);
    });

    testWidgets('«Добавить адрес» opens the form', (tester) async {
      await _pump(tester, AddressesScreen(checkoutApi: FakeCheckoutApi()));
      await tester.tap(find.byKey(const Key('address-add')));
      await tester.pumpAndSettle();
      expect(find.text('Новый адрес'), findsOneWidget);
      expect(find.byKey(const Key('address-save')), findsOneWidget);
    });

    testWidgets('empty list', (tester) async {
      await _pump(
        tester,
        AddressesScreen(checkoutApi: FakeCheckoutApi()),
        addresses: FakeAddressApi(items: const []),
      );
      expect(find.text('Нет сохранённых адресов'), findsOneWidget);
    });
  });

  testWidgets('Настройки: legal links, version, account actions', (
    tester,
  ) async {
    await _pump(tester, SettingsScreen(legalApi: FakeLegalApi()));
    expect(find.text('Политика конфиденциальности'), findsOneWidget);
    expect(find.text('Условия использования'), findsOneWidget);
    expect(find.text('1.4.0 (сборка 57)'), findsOneWidget);
    expect(find.byKey(const Key('settings-logout')), findsOneWidget);
    expect(find.byKey(const Key('settings-delete-account')), findsOneWidget);
    await tester.tap(find.byKey(const Key('settings-logout')));
    await tester.pumpAndSettle();
    expect(find.text('Выйти из аккаунта?'), findsOneWidget);
  });

  group('Поддержка', () {
    testWidgets('contact card, FAQ expands to nested answers', (tester) async {
      await _pump(tester, SupportScreen(api: FakeSupportApi()));
      expect(find.byKey(const Key('support-contact')), findsOneWidget);
      expect(find.text('WhatsApp +7 776 695 00 00'), findsOneWidget);
      expect(find.textContaining('Telegram'), findsNothing);
      expect(find.text('Сколько стоит доставка?'), findsNothing);
      await tester.tap(find.text('Доставка'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Сколько стоит доставка?'));
      await tester.pumpAndSettle();
      expect(find.textContaining('бесплатна от 10 000 ₸'), findsOneWidget);
      await tester.tap(find.text('Возврат и обмен товара'));
      await tester.pumpAndSettle();
      expect(find.text('Написать менеджеру'), findsNWidgets(2));
      expect(find.byKey(const Key('support-recovery')), findsOneWidget);
    });

    testWidgets('error state with retry', (tester) async {
      await _pump(tester, SupportScreen(api: FakeSupportApi(fail: true)));
      expect(find.byKey(const Key('support-error')), findsOneWidget);
    });
  });

  group('Доставка и оплата', () {
    testWidgets('cities, free delivery from the server, payment methods', (
      tester,
    ) async {
      await _pump(tester, DeliveryInfoScreen(api: FakeCheckoutApi()));
      expect(find.text('Алматы'), findsOneWidget);
      expect(find.text('Астана'), findsOneWidget);
      expect(
        find.text('Бесплатная доставка при заказе от 10\u00A0000\u00A0₸.'),
        findsOneWidget,
      );
      expect(find.text('Kaspi Pay'), findsOneWidget);
      expect(find.text('Наличными курьеру'), findsOneWidget);
      expect(find.byKey(const Key('delivery-support')), findsOneWidget);
    });

    testWidgets('before launch: placeholders instead of conditions', (
      tester,
    ) async {
      await _pump(
        tester,
        DeliveryInfoScreen(api: FakeCheckoutApi(ordersEnabled: false)),
      );
      expect(
        find.text('Города и условия доставки будут доступны к запуску'),
        findsOneWidget,
      );
      expect(find.text('Kaspi Pay'), findsNothing);
    });
  });

  for (final (w, scale, platform) in [
    for (final w in [320.0, 375.0, 390.0, 402.0, 430.0])
      for (final scale in [1.0, 2.0]) (w, scale, TargetPlatform.iOS),
    (360.0, 1.0, TargetPlatform.android),
    (390.0, 2.0, TargetPlatform.android),
  ]) {
    testWidgets('${platform.name} ${w.toInt()} pt ×$scale: addresses, '
        'settings, support, delivery without overflow', (tester) async {
      final size = Size(w, w < 340 ? 568 : 844);
      for (final e in _screens().entries) {
        await _pump(tester, e.value(), size: size, scale: scale);
        expect(tester.takeException(), isNull, reason: e.key);
        if (e.key == 'support') {
          await tester.tap(find.text('Доставка'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('Сколько стоит доставка?'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'support expanded');
        }
        await tester.drag(
          find.byType(Scrollable).first,
          const Offset(0, -3000),
        );
        await tester.pump(const Duration(milliseconds: 300));
        expect(tester.takeException(), isNull, reason: '${e.key} scrolled');
      }
    }, variant: TargetPlatformVariant.only(platform));
  }
}
