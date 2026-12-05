import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/models/order.dart';
import 'package:yokomarket/preview/preview_fixtures.dart';
import 'package:yokomarket/providers/address_provider.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/providers/market_provider.dart';
import 'package:yokomarket/providers/orders_provider.dart';
import 'package:yokomarket/providers/wishlist_provider.dart';
import 'package:yokomarket/screens/delete_account_screen.dart';
import 'package:yokomarket/screens/invite_screen.dart';
import 'package:yokomarket/screens/personal_data_screen.dart';
import 'package:yokomarket/screens/promotion_detail_screen.dart';
import 'package:yokomarket/screens/reorder_screen.dart';
import 'package:yokomarket/screens/yocoin_screen.dart';
import 'package:yokomarket/services/preview_auth.dart';
import 'package:yokomarket/theme/app_theme.dart';

import 'account_fakes.dart';

/// The last screens moved off the old purple palette (2026-12): content
/// renders and nothing overflows at the iPhone widths, 2× text, Android.
Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  Size size = const Size(390, 844),
  double scale = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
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
            create: (_) => MarketProvider(
              catalogDataSource: PreviewCatalogDataSource(),
              homeInfoLoader: previewHomeInfo,
            ),
          ),
          ChangeNotifierProvider(create: (_) => WishlistProvider()),
          ChangeNotifierProvider(create: (_) => AddressProvider()),
          ChangeNotifierProvider(create: (_) => OrdersProvider()),
        ],
        child: MaterialApp(theme: AppTheme.light, home: home),
      ),
    ),
  );
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

OrderSummary _order() => OrderSummary(
  id: 'o',
  orderNumber: 'A-1042',
  status: 'delivered',
  totalAmount: 13170,
  items: const [OrderItem(name: 'Гель для стирки', qty: 2, unitPrice: 2990)],
  address: 'г. Алматы, пр. Абая, 10',
  createdAt: DateTime(2026, 11, 18),
  promoDiscount: 0,
  bonusUsed: 0,
);

Map<String, Widget Function()> _screens() => {
  'invite': () => InviteScreen(api: FakeReferralApi()),
  'yocoin': () => YoCoinScreen(api: FakeLegacyRulesApi()),
  'yocoin-monthly': () => YoCoinScreen(api: FakeMonthlyRulesApi()),
  'personal': () => const PersonalDataScreen(),
  'delete': () => const DeleteAccountScreen(),
  'reorder': () =>
      ReorderScreen(order: _order(), catalog: PreviewCatalogDataSource()),
  'promo': () =>
      const PromotionDetailScreen(bannerId: 'preview-hero-illustration'),
};

void main() {
  testWidgets('invite: code and team from the server', (tester) async {
    await _pump(tester, InviteScreen(api: FakeReferralApi()));
    expect(find.text('AIGE-2026'), findsOneWidget);
    expect(find.text('Асель'), findsOneWidget);
  });

  testWidgets('YoCoin: balance and rules', (tester) async {
    await _pump(tester, YoCoinScreen(api: FakeLegacyRulesApi()));
    expect(find.text('4 200'), findsOneWidget);
    expect(find.text('Как начисляются YoCoin'), findsOneWidget);
  });

  testWidgets('YoCoin: monthly cashback levels when the server sends them', (
    tester,
  ) async {
    await _pump(tester, YoCoinScreen(api: FakeMonthlyRulesApi()));
    await tester.scrollUntilVisible(
      find.text('Кэшбэк за месяц'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    for (final p in ['Кэшбэк 3 %', 'Кэшбэк 5 %', 'Кэшбэк 10 %']) {
      expect(find.text(p), findsOneWidget);
    }
    expect(find.text('Бронза'), findsNothing);
    expect(find.text('покупки от 100 000 ₸ в месяц'), findsOneWidget);
  });

  for (final (w, scale, platform) in [
    for (final w in [320.0, 375.0, 390.0, 430.0])
      for (final scale in [1.0, 2.0]) (w, scale, TargetPlatform.iOS),
    (360.0, 1.0, TargetPlatform.android),
    (390.0, 2.0, TargetPlatform.android),
  ]) {
    testWidgets('${platform.name} ${w.toInt()} pt ×$scale: no overflow', (
      tester,
    ) async {
      final size = Size(w, w < 340 ? 568 : 844);
      for (final e in _screens().entries) {
        await _pump(tester, e.value(), size: size, scale: scale);
        final error = tester.takeException();
        expect(error, isNull, reason: '${e.key}: $error');
      }
    }, variant: TargetPlatformVariant.only(platform));
  }
}
