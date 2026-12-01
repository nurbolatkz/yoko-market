import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/models/otp_request.dart';
import 'package:yokomarket/preview/preview_fixtures.dart';
import 'package:yokomarket/providers/address_provider.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/providers/market_provider.dart';
import 'package:yokomarket/providers/orders_provider.dart';
import 'package:yokomarket/providers/wishlist_provider.dart';
import 'package:yokomarket/screens/auth/account_recovery_screen.dart';
import 'package:yokomarket/screens/auth/fast_login_setup_screen.dart';
import 'package:yokomarket/screens/auth/invite_code_screen.dart';
import 'package:yokomarket/screens/auth/onboarding_screen.dart';
import 'package:yokomarket/screens/auth/otp_screen.dart';
import 'package:yokomarket/screens/auth/phone_screen.dart';
import 'package:yokomarket/screens/auth/pin_entry_screen.dart';
import 'package:yokomarket/screens/auth/pin_setup_screen.dart';
import 'package:yokomarket/screens/auth/profile_setup_screen.dart';
import 'package:yokomarket/screens/favorites_screen.dart';
import 'package:yokomarket/screens/welcome_screen.dart';
import 'package:yokomarket/services/auth_service.dart';
import 'package:yokomarket/services/fast_login_service.dart';
import 'package:yokomarket/services/preview_auth.dart';
import 'package:yokomarket/theme/app_theme.dart';
import 'package:yokomarket/widgets/connected_product_card.dart';
import 'package:yokomarket/widgets/yo_market_logo.dart';

class _Guest extends AuthService {
  @override
  Future<bool> hasSession() async => false;

  @override
  Future<String?> getAccessToken() async => null;
}

Future<void> _pump(
  WidgetTester tester,
  Widget home, {
  bool guest = false,
  bool favourites = false,
  Size size = const Size(390, 844),
  double scale = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
  FlutterSecureStorage.setMockInitialValues({});
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final auth = AuthProvider(
    authService: guest ? _Guest() : PreviewAuthService(),
  );
  await auth.init();
  final wish = WishlistProvider();
  if (favourites) {
    for (final p in await PreviewCatalogDataSource().getProducts(limit: 3)) {
      wish.toggle(p);
    }
  }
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
          ChangeNotifierProvider.value(value: wish),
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

FastLoginService _fl() => FastLoginService(
  storage: InMemoryKeyValueStore(),
  biometrics: FakeBiometrics(available: true),
);

Map<String, (Widget, bool)> _screens() => {
  'onboarding': (const OnboardingScreen(), true),
  'phone': (const PhoneScreen(), true),
  'otp': (
    const OtpScreen(
      phone: '+77012345678',
      request: OtpRequest(ttl: 300, channel: OtpChannel.whatsapp),
    ),
    true,
  ),
  'profile-setup': (const ProfileSetupScreen(), false),
  'invite': (const InviteCodeScreen(), false),
  'fast-login': (const FastLoginSetupScreen(), false),
  'pin-setup': (PinSetupScreen(fastLoginService: _fl()), false),
  'recovery': (const AccountRecoveryScreen(), false),
  'favorites': (const FavoritesScreen(), false),
};

void main() {
  testWidgets('onboarding shows the client logo image', (tester) async {
    await _pump(tester, const OnboardingScreen(), guest: true);
    expect(find.byType(YoMarketLogo), findsOneWidget);
    expect(find.text('Начать покупки'), findsOneWidget);
  });

  testWidgets('welcome animation uses the client logo image', (tester) async {
    await tester.pumpWidget(MaterialApp(home: WelcomeOverlay(onDone: () {})));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(YoMarketLogo), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('favourites: title, count, the shared product cards', (
    tester,
  ) async {
    await _pump(tester, const FavoritesScreen(), favourites: true);
    expect(find.byKey(const Key('favorites-title')), findsOneWidget);
    expect(find.text('3 товара'), findsOneWidget);
    expect(find.byType(ConnectedProductCard), findsNWidgets(3));
  });

  testWidgets('favourites empty: friendly empty state', (tester) async {
    await _pump(tester, const FavoritesScreen());
    expect(find.text('Сохраните любимые товары'), findsOneWidget);
    expect(find.byKey(const Key('favorites-count')), findsNothing);
  });

  testWidgets('PIN entry renders the pad and dots', (tester) async {
    final s = _fl();
    await s.setupPin('1234');
    await _pump(tester, PinEntryScreen(fastLoginService: s));
    expect(find.text('Введите PIN'), findsOneWidget);
    for (final d in ['0', '5', '9']) {
      expect(find.text(d), findsOneWidget);
    }
  });

  for (final (w, scale, platform) in [
    for (final w in [320.0, 375.0, 390.0, 430.0])
      for (final scale in [1.0, 2.0]) (w, scale, TargetPlatform.iOS),
    (360.0, 1.0, TargetPlatform.android),
    (390.0, 2.0, TargetPlatform.android),
  ]) {
    testWidgets('${platform.name} ${w.toInt()} pt ×$scale: auth screens and '
        'favourites without overflow', (tester) async {
      final size = Size(w, w < 340 ? 568 : 844);
      for (final e in _screens().entries) {
        final (screen, guest) = e.value;
        await _pump(
          tester,
          screen,
          guest: guest,
          favourites: e.key == 'favorites',
          size: size,
          scale: scale,
        );
        final error = tester.takeException();
        expect(error, isNull, reason: '${e.key}: $error');
      }
    }, variant: TargetPlatformVariant.only(platform));
  }
}
