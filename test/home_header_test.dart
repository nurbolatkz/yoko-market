import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/providers/notifications_provider.dart';
import 'package:yokomarket/screens/notifications_screen.dart';
import 'package:yokomarket/services/auth_service.dart';
import 'package:yokomarket/services/notifications_api.dart';
import 'package:yokomarket/services/preview_auth.dart';
import 'package:yokomarket/widgets/home/home_header_actions.dart';

class _Guest extends AuthService {
  @override
  Future<bool> hasSession() async => false;

  @override
  Future<String?> getAccessToken() async => null;
}

Future<NotificationsProvider> _pump(
  WidgetTester tester, {
  required AuthService service,
  double scale = 1,
}) async {
  SharedPreferences.setMockInitialValues({});
  final auth = AuthProvider(authService: service);
  await auth.init();
  final np = NotificationsProvider(
    api: MockNotificationsApi(delay: Duration.zero),
  );
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: auth),
        ChangeNotifierProvider.value(value: np),
      ],
      child: MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: const Scaffold(body: Center(child: HomeHeaderActions())),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return np;
}

void main() {
  testWidgets('guest: «Войти», no balance, no bell', (tester) async {
    await _pump(tester, service: _Guest());
    expect(find.byKey(const Key('home-login')), findsOneWidget);
    expect(find.text('Войти'), findsOneWidget);
    expect(find.byKey(const Key('home-yocoin')), findsNothing);
    expect(find.byKey(const Key('home-bell')), findsNothing);
  });

  testWidgets('signed in: real YoCoin balance and the unread count', (
    tester,
  ) async {
    final np = await _pump(tester, service: PreviewAuthService());
    // PreviewAuthService profile: bonus_balance 4 200.
    expect(find.text('4 200'), findsOneWidget);
    expect(np.loaded, isTrue);
    expect(find.bySemanticsLabel('Уведомления, 4 новых'), findsOneWidget);

    await tester.tap(find.byKey(const Key('home-bell')));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationsScreen), findsOneWidget);
  });

  testWidgets('large text: bell in the header, balance on its own row', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final auth = AuthProvider(authService: PreviewAuthService());
    await auth.init();
    final np = NotificationsProvider(
      api: MockNotificationsApi(delay: Duration.zero),
    );
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: auth),
          ChangeNotifierProvider.value(value: np),
        ],
        child: const MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: Column(
                children: [HomeHeaderActions(), HomeHeaderActions.secondRow()],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Exactly one balance pill — on the second row — and it keeps the amount.
    expect(find.byKey(const Key('home-yocoin')), findsOneWidget);
    expect(find.text('4 200'), findsOneWidget);
    expect(find.byKey(const Key('home-bell')), findsOneWidget);
    expect(
      tester.getTopLeft(find.byKey(const Key('home-yocoin'))).dy,
      greaterThan(tester.getTopLeft(find.byKey(const Key('home-bell'))).dy),
    );
  });
}
