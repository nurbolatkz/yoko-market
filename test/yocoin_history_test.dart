import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/screens/wallet_screen.dart';
import 'package:yokomarket/screens/yocoin_history_screen.dart';
import 'package:yokomarket/services/auth_service.dart';
import 'package:yokomarket/services/preview_auth.dart';
import 'package:yokomarket/services/wallet_api.dart';
import 'package:yokomarket/services/yocoin_legacy_api.dart';
import 'package:yokomarket/theme/app_theme.dart';

class _History extends YoCoinLegacyApi {
  _History({this.fail = false, this.empty = false});
  final bool fail;
  final bool empty;

  @override
  Future<Map<String, dynamic>> getBonusHistoryJson({
    required String token,
    required int offset,
    required int limit,
  }) async {
    if (fail) throw Exception('offline');
    if (empty) return {'balance': 0, 'total': 0, 'items': []};
    return {
      'balance': 4200,
      'total': 3,
      'items': [
        {
          'id': '1',
          'type': 'accrual',
          'amount': 1875,
          'balance_after': 4200,
          'created_at': '2026-12-01T09:10:00',
        },
        {
          'id': '2',
          'type': 'redemption',
          'amount': 2192,
          'balance_after': 2325,
          'created_at': '2026-11-30T14:20:00',
          'order_number': 'A-1051',
        },
        {
          'id': '3',
          'type': 'accrual',
          'amount': 300,
          'balance_after': 4517,
          'created_at': '2026-11-30T10:00:00',
        },
      ],
    };
  }
}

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
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
      child: ChangeNotifierProvider.value(
        value: auth,
        child: MaterialApp(theme: AppTheme.light, home: home),
      ),
    ),
  );
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

WalletScreen _wallet() => WalletScreen(
  api: MockWalletApi(
    delay: Duration.zero,
    clock: () => DateTime(2026, 11, 23, 12),
  ),
);

void main() {
  group('История YoCoin', () {
    testWidgets('balance, day groups, operations with order number', (
      tester,
    ) async {
      await _pump(tester, YoCoinHistoryScreen(api: _History()));
      expect(find.text('История YoCoin'), findsOneWidget);
      expect(find.byKey(const Key('yocoin-balance')), findsOneWidget);
      expect(find.text('4 200'), findsOneWidget);
      expect(find.text('1 декабря 2026'), findsOneWidget);
      expect(find.text('30 ноября 2026'), findsOneWidget);
      expect(find.text('+1 875'), findsOneWidget);
      expect(find.text('−2 192'), findsOneWidget);
      expect(find.text('14:20 · заказ № A-1051'), findsOneWidget);
      expect(find.text('баланс 2 325'), findsOneWidget);
    });

    testWidgets('empty state', (tester) async {
      await _pump(tester, YoCoinHistoryScreen(api: _History(empty: true)));
      expect(find.text('Операций пока нет'), findsOneWidget);
    });

    testWidgets('error state with retry', (tester) async {
      await _pump(tester, YoCoinHistoryScreen(api: _History(fail: true)));
      expect(find.byKey(const Key('yocoin-error')), findsOneWidget);
      expect(find.text('Повторить'), findsOneWidget);
    });

    testWidgets('guest gets a sign-in button', (tester) async {
      await _pump(tester, YoCoinHistoryScreen(api: _History()), guest: true);
      expect(find.byKey(const Key('yocoin-login')), findsOneWidget);
    });
  });

  for (final (w, scale, platform) in [
    for (final w in [320.0, 375.0, 390.0, 402.0, 430.0])
      for (final scale in [1.0, 2.0]) (w, scale, TargetPlatform.iOS),
    (360.0, 1.0, TargetPlatform.android),
    (390.0, 2.0, TargetPlatform.android),
  ]) {
    testWidgets('${platform.name} ${w.toInt()} pt ×$scale: wallet and history '
        'without overflow', (tester) async {
      final size = Size(w, w < 340 ? 568 : 844);
      await _pump(tester, _wallet(), size: size, scale: scale);
      expect(tester.takeException(), isNull);
      await tester.drag(
        find.byKey(const Key('wallet-list')),
        const Offset(0, -4000),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);

      await _pump(
        tester,
        YoCoinHistoryScreen(api: _History()),
        size: size,
        scale: scale,
      );
      expect(tester.takeException(), isNull);
      await tester.drag(
        find.byKey(const Key('yocoin-list')),
        const Offset(0, -3000),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(tester.takeException(), isNull);
    }, variant: TargetPlatformVariant.only(platform));
  }
}
