import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yokomarket/models/otp_request.dart';
import 'package:yokomarket/models/user_profile.dart';
import 'package:yokomarket/providers/auth_provider.dart';
import 'package:yokomarket/screens/auth/otp_screen.dart';
import 'package:yokomarket/services/auth_service.dart';

/// Records request-otp calls; answers like the planned Django endpoint.
class _Auth extends AuthService {
  _Auth({this.noWhatsapp = false});

  final bool noWhatsapp;
  final calls = <OtpChannel?>[];
  String? verifiedCode;

  @override
  Future<bool> hasSession() async => false;

  @override
  Future<String?> getAccessToken() async => null;

  @override
  Future<OtpRequest> requestOtp(String phone, {OtpChannel? channel}) async {
    calls.add(channel);
    if (noWhatsapp && channel == OtpChannel.whatsapp) {
      final o = RequestOptions(path: '/auth/request-otp');
      throw DioException(
        requestOptions: o,
        response: Response(
          requestOptions: o,
          statusCode: 422,
          data: {'detail': 'whatsapp_not_available'},
        ),
      );
    }
    return OtpRequest(
      ttl: 300,
      channel: channel ?? OtpChannel.sms,
      resendAfter: 30,
    );
  }

  @override
  Future<UserProfile> verifyOtp(String phone, String code) async {
    verifiedCode = code;
    return UserProfile(id: 'u1', phone: phone, fullName: 'Айгерим');
  }
}

Future<_Auth> _pumpOtp(WidgetTester tester, OtpRequest request) async {
  SharedPreferences.setMockInitialValues({});
  final service = _Auth();
  final auth = AuthProvider(authService: service);
  await auth.init();
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: auth,
      child: MaterialApp(
        home: OtpScreen(
          phone: '+77012345678',
          request: request,
          returnResultOnSuccess: true,
        ),
      ),
    ),
  );
  await tester.pump();
  return service;
}

void main() {
  group('OtpRequest.fromJson', () {
    test('today\'s backend (ttl only) → SMS, 60 s', () {
      final r = OtpRequest.fromJson({'ok': true, 'ttl': 600});
      expect(r.channel, OtpChannel.sms);
      expect(r.ttl, 600);
      expect(r.resendAfter, 60);
    });

    test('WhatsApp answer', () {
      final r = OtpRequest.fromJson({
        'ok': true,
        'ttl': 300,
        'channel': 'whatsapp',
        'resend_after': 45,
      });
      expect(r.channel, OtpChannel.whatsapp);
      expect(r.resendAfter, 45);
    });
  });

  group('AuthProvider.requestLoginCode', () {
    test(
      'no WhatsApp on the number → SMS at once, marked as fallback',
      () async {
        SharedPreferences.setMockInitialValues({});
        final service = _Auth(noWhatsapp: true);
        final auth = AuthProvider(authService: service);
        final r = await auth.requestLoginCode(
          '+77012345678',
          channel: OtpChannel.whatsapp,
        );
        expect(service.calls, [OtpChannel.whatsapp, OtpChannel.sms]);
        expect(r.channel, OtpChannel.sms);
        expect(r.whatsappUnavailable, isTrue);
      },
    );

    test(
      'without the OTP_WHATSAPP flag the server decides (no channel)',
      () async {
        SharedPreferences.setMockInitialValues({});
        final service = _Auth();
        final auth = AuthProvider(authService: service);
        final r = await auth.requestLoginCode('+77012345678');
        expect(service.calls, [null]);
        expect(r.channel, OtpChannel.sms);
      },
    );
  });

  group('OtpScreen', () {
    testWidgets('WhatsApp: texts, open/paste buttons, SMS reserve after the '
        'cooldown', (tester) async {
      final service = await _pumpOtp(
        tester,
        const OtpRequest(
          ttl: 300,
          channel: OtpChannel.whatsapp,
          resendAfter: 30,
        ),
      );
      expect(find.text('Код из WhatsApp'), findsOneWidget);
      expect(
        tester.widget<Text>(find.byKey(const Key('otp-sent-to'))).data,
        startsWith('Отправили код в WhatsApp'),
      );
      expect(find.byKey(const Key('otp-open-whatsapp')), findsOneWidget);
      expect(find.byKey(const Key('otp-paste')), findsOneWidget);
      // No SMS reserve before the cooldown — avoids doubling a slow message.
      expect(find.byKey(const Key('otp-sms-fallback')), findsNothing);

      await tester.pump(const Duration(seconds: 31));
      expect(find.byKey(const Key('otp-sms-fallback')), findsOneWidget);

      await tester.tap(find.byKey(const Key('otp-sms-fallback')));
      await tester.pump();
      await tester.pump();
      expect(service.calls.last, OtpChannel.sms);
      expect(find.text('Код из SMS'), findsOneWidget);
      expect(find.byKey(const Key('otp-open-whatsapp')), findsNothing);
      expect(find.byKey(const Key('otp-resend-timer')), findsOneWidget);
    });

    testWidgets('«Вставить код» takes the code copied in WhatsApp', (
      tester,
    ) async {
      String? clipboard = 'Ваш код: 482 913';
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async =>
            call.method == 'Clipboard.getData' ? {'text': clipboard} : null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );

      final service = await _pumpOtp(
        tester,
        const OtpRequest(ttl: 300, channel: OtpChannel.whatsapp),
      );
      await tester.tap(find.byKey(const Key('otp-paste')));
      await tester.pumpAndSettle();
      expect(service.verifiedCode, '482913');
      clipboard = null;
    });

    testWidgets('SMS (today\'s backend): SMS texts, no WhatsApp buttons', (
      tester,
    ) async {
      await _pumpOtp(
        tester,
        const OtpRequest(ttl: 300, channel: OtpChannel.sms),
      );
      expect(find.text('Код из SMS'), findsOneWidget);
      expect(find.byKey(const Key('otp-open-whatsapp')), findsNothing);
      expect(find.byKey(const Key('otp-sms-fallback')), findsNothing);
    });

    testWidgets('fallback notice when the number has no WhatsApp', (
      tester,
    ) async {
      await _pumpOtp(
        tester,
        const OtpRequest(
          ttl: 300,
          channel: OtpChannel.sms,
        ).asWhatsappFallback(),
      );
      expect(find.byKey(const Key('otp-whatsapp-unavailable')), findsOneWidget);
    });
  });
}
