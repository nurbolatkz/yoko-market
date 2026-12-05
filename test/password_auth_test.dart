import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/models/otp_request.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/screens/auth/password_screens.dart';
import 'package:yokomarket/screens/auth/invite_code_screen.dart';
import 'package:yokomarket/screens/auth/otp_screen.dart';
import 'package:yokomarket/services/auth_service.dart';
import 'package:yokomarket/services/password_auth_api.dart';
import 'package:yokomarket/theme/app_theme.dart';

class _Guest extends AuthService {
  @override
  Future<bool> hasSession() async => false;

  @override
  Future<String?> getAccessToken() async => null;
}

String? _detail(Object e) => (e as DioException).response?.data is Map
    ? (e.response!.data as Map)['detail'] as String?
    : null;

void main() {
  group('MockPasswordAuthApi (password-auth.md)', () {
    test(
      'code resend pauses grow 60 → 120 → 300 s, then 429 for an hour',
      () async {
        var now = DateTime(2026, 12, 5, 12);
        final api = MockPasswordAuthApi(delay: Duration.zero, clock: () => now);
        final pauses = <int>[];
        for (var i = 0; i < 3; i++) {
          final r = await api.requestCode(
            '+77000000001',
            purpose: CodePurpose.reset,
            channel: OtpChannel.whatsapp,
          );
          pauses.add(r.resendAfter);
          now = now.add(Duration(seconds: r.resendAfter));
        }
        expect(pauses, [60, 120, 300]);
        try {
          await api.requestCode('+77000000001', purpose: CodePurpose.reset);
          fail('expected 429');
        } on DioException catch (e) {
          expect(e.response?.statusCode, 429);
          expect(_detail(e), 'too_many_requests');
          expect((e.response!.data as Map)['retry_after'], greaterThan(3000));
          expect(
            OtpScreen.resendErrorText(e),
            'Слишком много попыток. Попробуйте через 52 мин.',
          );
        }
      },
    );

    test('no WhatsApp on the number → code by SMS', () async {
      final api = MockPasswordAuthApi(
        delay: Duration.zero,
        noWhatsapp: {'+77000000002'},
      );
      final r = await api.requestCode(
        '+77000000002',
        purpose: CodePurpose.register,
        channel: OtpChannel.whatsapp,
      );
      expect(r.channel, OtpChannel.sms);
    });

    test('wrong password: attempts left, locked after 5', () async {
      final api = MockPasswordAuthApi(delay: Duration.zero);
      for (var left = 4; left >= 1; left--) {
        try {
          await api.login('+77012345678', 'wrong-pass1');
          fail('expected 401');
        } on DioException catch (e) {
          expect(_detail(e), 'invalid_credentials');
          expect((e.response!.data as Map)['attempts_left'], left);
        }
      }
      try {
        await api.login('+77012345678', 'wrong-pass1');
        fail('expected 423');
      } on DioException catch (e) {
        expect(e.response?.statusCode, 423);
        expect((e.response!.data as Map)['retry_after'], 900);
      }
      // Even the right password waits for the lock.
      expect(
        () => api.login('+77012345678', 'yoko2026a'),
        throwsA(isA<DioException>()),
      );
    });

    test(
      'reset: code → ticket → new password signs in; ticket is single-use',
      () async {
        final api = MockPasswordAuthApi(delay: Duration.zero);
        final ticket = await api.verifyCode(
          '+77012345678',
          MockPasswordAuthApi.code,
          CodePurpose.reset,
        );
        final s = await api.resetPassword(
          '+77012345678',
          ticket,
          'newpass2026',
        );
        expect(s.user.phone, '+77012345678');
        expect(
          (await api.login('+77012345678', 'newpass2026')).accessToken,
          isNotEmpty,
        );
        expect(
          () => api.resetPassword('+77012345678', ticket, 'other2026x'),
          throwsA(isA<DioException>()),
        );
      },
    );

    test('password rules', () {
      expect(passwordProblem('short1'), 'too_short');
      expect(passwordProblem('longpassword'), 'no_digit');
      expect(passwordProblem('1234567890'), 'no_letter');
      expect(passwordProblem('пароль2026'), isNull);
      expect(passwordProblem('Қазақ2026'), isNull);
      expect(
        passwordProblem('77012345678', phone: '+77012345678'),
        'no_letter',
      );
      expect(passwordProblem('yoko2026a', phone: '+77012345678'), isNull);
    });
  });

  group('Screens', () {
    late AuthProvider auth;

    Future<void> pump(WidgetTester tester, String phone) async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      auth = AuthProvider(
        authService: _Guest(),
        passwordApi: MockPasswordAuthApi(delay: Duration.zero),
      );
      await auth.init();
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: auth,
          child: MaterialApp(
            theme: AppTheme.light,
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    key: const Key('start'),
                    onPressed: () => PasswordAuthFlow.start(context, phone),
                    child: const Text('start'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('start')));
      await tester.pumpAndSettle();
    }

    Future<void> enterCode(WidgetTester tester, String code) async {
      expect(find.byType(OtpScreen), findsOneWidget);
      await tester.enterText(find.byType(EditableText).first, code);
      await tester.pumpAndSettle();
      final confirm = find.text('Подтвердить');
      if (confirm.evaluate().isNotEmpty) {
        await tester.tap(confirm.first);
        await tester.pumpAndSettle();
      }
    }

    testWidgets('existing customer: wrong password shows attempts left; '
        'right password signs in', (tester) async {
      await pump(tester, '+77012345678');
      expect(find.byType(PasswordLoginScreen), findsOneWidget);
      expect(find.byKey(const Key('password-forgot')), findsOneWidget);
      expect(find.byKey(const Key('password-code-login')), findsOneWidget);

      await tester.enterText(find.byType(EditableText).first, 'wrong-1x');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('password-login')));
      await tester.pumpAndSettle();
      expect(
        find.text('Неверный пароль. Осталось попыток: 4.'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(EditableText).first, 'yoko2026a');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('password-login')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(auth.isAuthenticated, isTrue);
    });

    testWidgets('new number: code → password with live rules → account → '
        'invite step', (tester) async {
      await pump(tester, '+77000000009');
      await enterCode(tester, MockPasswordAuthApi.code);
      expect(find.byType(CreatePasswordScreen), findsOneWidget);
      expect(find.text('Придумайте пароль'), findsOneWidget);

      await tester.enterText(find.byType(EditableText).at(0), 'yoko2026b');
      await tester.enterText(find.byType(EditableText).at(1), 'yoko2026b');
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('create-password-save')));
      await tester.pumpAndSettle();
      expect(auth.isAuthenticated, isTrue);
      expect(find.byType(InviteCodeScreen), findsOneWidget);
    });

    testWidgets('wrong code stays on the code screen', (tester) async {
      await pump(tester, '+77000000008');
      await enterCode(tester, '000000');
      expect(find.byType(OtpScreen), findsOneWidget);
      expect(find.byType(CreatePasswordScreen), findsNothing);
    });

    testWidgets('mismatched repeat keeps «Создать аккаунт» disabled', (
      tester,
    ) async {
      await pump(tester, '+77000000007');
      await enterCode(tester, MockPasswordAuthApi.code);
      await tester.enterText(find.byType(EditableText).at(0), 'yoko2026b');
      await tester.enterText(find.byType(EditableText).at(1), 'yoko2026c');
      await tester.pumpAndSettle();
      expect(find.text('Пароли не совпадают'), findsOneWidget);
      await tester.tap(find.byKey(const Key('create-password-save')));
      await tester.pumpAndSettle();
      expect(auth.isAuthenticated, isFalse);
    });

    for (final (w, scale) in const [(320.0, 2.0), (390.0, 1.0), (390.0, 2.0)]) {
      testWidgets('password screens at ${w.toInt()} pt ×$scale: no overflow', (
        tester,
      ) async {
        tester.view.physicalSize = Size(w, w < 340 ? 568 : 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: Size(w, w < 340 ? 568 : 844),
              textScaler: TextScaler.linear(scale),
            ),
            child: MaterialApp(
              theme: AppTheme.light,
              home: const CreatePasswordScreen(
                phone: '+77012345678',
                ticket: 't',
                purpose: CodePurpose.reset,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(
          MediaQuery(
            data: MediaQueryData(
              size: Size(w, w < 340 ? 568 : 844),
              textScaler: TextScaler.linear(scale),
            ),
            child: ChangeNotifierProvider(
              create: (_) => AuthProvider(
                authService: _Guest(),
                passwordApi: MockPasswordAuthApi(delay: Duration.zero),
              ),
              child: MaterialApp(
                theme: AppTheme.light,
                home: const PasswordLoginScreen(phone: '+77012345678'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
