import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/screens/referral/invite_welcome_screen.dart';
import 'package:yokomarket/services/auth_service.dart';
import 'package:yokomarket/services/pending_invite.dart';
import 'package:yokomarket/services/push_service.dart';
import 'package:yokomarket/services/referral_api.dart';
import 'package:yokomarket/theme/app_theme.dart';
import 'package:yokomarket/widgets/referral/reward_celebration.dart';

class _Guest extends AuthService {
  @override
  Future<bool> hasSession() async => false;

  @override
  Future<String?> getAccessToken() async => null;
}

class _FakeReferralApi extends ReferralApi {
  _FakeReferralApi(this.preview);
  final InvitePreview preview;

  @override
  Future<InvitePreview> getInvite(String code) async => preview;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> pump(WidgetTester tester, Widget home) async {
    tester.view.physicalSize = const Size(390, 844) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => AuthProvider(authService: _Guest())..init(),
        child: MaterialApp(theme: AppTheme.light, home: home),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('invite welcome: care title, the friend\'s gift, both '
      'bonuses, sign-up keeps the code', (tester) async {
    await PendingInvite.save('ab12cd');
    var signUps = 0;
    await pump(
      tester,
      InviteWelcomeScreen(
        code: 'AB12CD',
        api: _FakeReferralApi(
          const InvitePreview(
            code: 'AB12CD',
            referrerName: 'Асель',
            bonusUser: 1000,
            bonusReferrer: 300,
          ),
        ),
        openSignUp: (_) async => signUps++,
      ),
    );
    expect(find.text('Вы — новый участник нашей заботы'), findsOneWidget);
    expect(find.textContaining('Асель приглашает вас'), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('invite-bonus'))).data,
      '+1 000 YoCoin',
    );
    expect(find.textContaining('Асель получит 300 YoCoin'), findsOneWidget);

    await tester.tap(find.byKey(const Key('invite-register')));
    await tester.pumpAndSettle();
    expect(signUps, 1);
    expect(await PendingInvite.peek(), 'AB12CD', reason: 'used after OTP');
    expect(tester.takeException(), isNull);
  });

  testWidgets('an unknown code: no bonus promised, the code is dropped', (
    tester,
  ) async {
    await PendingInvite.save('NOPE');
    await pump(
      tester,
      InviteWelcomeScreen(
        code: 'NOPE',
        api: _FakeReferralApi(const InvitePreview(code: 'NOPE', valid: false)),
      ),
    );
    expect(find.textContaining('больше не действует'), findsOneWidget);
    expect(find.byKey(const Key('invite-bonus')), findsNothing);
    expect(find.text('Зарегистрироваться'), findsOneWidget);
    expect(await PendingInvite.peek(), isNull);
  });

  testWidgets('reward celebration counts up to the amount and closes', (
    tester,
  ) async {
    await pump(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => showRewardCelebration(
            context,
            amount: 300,
            title: 'Бонус за друга',
            subtitle: 'Асель: первый заказ оплачен.',
          ),
          child: const Text('go'),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reward-celebration')), findsOneWidget);
    expect(
      tester.widget<Text>(find.byKey(const Key('reward-amount'))).data,
      '+300 YoCoin',
    );
    await tester.tap(find.byKey(const Key('reward-done')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('reward-celebration')), findsNothing);
  });

  test('push referral_bonus → celebration target; without amount → wallet', () {
    final t = PushTarget.fromData({
      'type': 'referral_bonus',
      'amount': '300',
      'friend_name': 'Асель',
    });
    expect(t, isA<ReferralBonusTarget>());
    expect((t as ReferralBonusTarget).amount, 300);
    expect(t.friendName, 'Асель');
    expect(
      PushTarget.fromData({'type': 'referral_bonus'}),
      isA<WalletTarget>(),
    );
  });

  test('InvitePreview: server fields, defaults', () {
    final p = InvitePreview.fromJson('X', {
      'referrer_name': ' Асель ',
      'bonus_user': 1500,
      'bonus_referrer': 500,
    });
    expect(p.referrerName, 'Асель');
    expect(p.bonusUser, 1500);
    expect(p.bonusReferrer, 500);
    final d = InvitePreview.fromJson('X', const {});
    expect(d.referrerName, isNull);
    expect(d.bonusUser, 1000);
    expect(d.bonusReferrer, 300);
    expect(d.valid, isTrue);
  });

  testWidgets('invite welcome and celebration fit 320 pt at 2× text', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568) * 2;
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    Widget app(Widget home) => ChangeNotifierProvider<AuthProvider>(
      create: (_) => AuthProvider(authService: _Guest())..init(),
      child: MaterialApp(
        theme: AppTheme.light,
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: home,
      ),
    );
    await tester.pumpWidget(
      app(
        InviteWelcomeScreen(
          code: 'AB12CD',
          api: _FakeReferralApi(
            const InvitePreview(code: 'AB12CD', referrerName: 'Асель'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(
      app(
        const RewardCelebration(
          amount: 1000,
          title: 'Добро пожаловать в нашу заботу!',
          subtitle: 'Бонус от друга уже на вашем счёте.',
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
