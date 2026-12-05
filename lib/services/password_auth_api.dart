import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../models/otp_request.dart';
import '../models/user_profile.dart';

/// Why a code is requested (`purpose` of `POST /auth/request-otp`).
enum CodePurpose {
  login,
  register,
  reset;

  String get apiValue => name;
}

/// `/auth/check-phone` answer.
class PhoneStatus {
  const PhoneStatus({required this.exists, required this.hasPassword});

  final bool exists;

  /// False for customers who only ever signed in with a code.
  final bool hasPassword;

  factory PhoneStatus.fromJson(Map<String, dynamic> j) => PhoneStatus(
    exists: j['exists'] as bool? ?? false,
    hasPassword: j['has_password'] as bool? ?? (j['exists'] as bool? ?? false),
  );
}

/// Tokens + profile, as returned by `/auth/verify-otp`, `/auth/login`,
/// `/auth/register`, `/auth/reset-password`.
class AuthSession {
  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.user,
  });

  final String accessToken;
  final String refreshToken;
  final UserProfile user;

  factory AuthSession.fromJson(Map<String, dynamic> j) => AuthSession(
    accessToken: j['access_token'] as String,
    refreshToken: j['refresh_token'] as String,
    user: UserProfile.fromJson(j['user'] as Map<String, dynamic>),
  );
}

/// Password sign-in (waiting-backend-endpoints/password-auth.md).
///
/// Errors are [DioException]s with `{"detail": …}` bodies — the same shape
/// the code screen already understands (`invalid_code`, `too_many_requests`
/// with `retry_after`, `invalid_credentials` with `attempts_left`,
/// `account_locked` with `retry_after`, …).
abstract class PasswordAuthApi {
  factory PasswordAuthApi() => AppConfig.mockPasswordAuth
      ? MockPasswordAuthApi()
      : HttpPasswordAuthApi();

  Future<PhoneStatus> checkPhone(String phone);

  Future<OtpRequest> requestCode(
    String phone, {
    required CodePurpose purpose,
    OtpChannel? channel,
  });

  /// Checks a register / reset code; returns a one-time ticket.
  Future<String> verifyCode(String phone, String code, CodePurpose purpose);

  Future<AuthSession> register(String phone, String ticket, String password);

  Future<AuthSession> login(String phone, String password);

  Future<AuthSession> resetPassword(
    String phone,
    String ticket,
    String password,
  );
}

class HttpPasswordAuthApi implements PasswordAuthApi {
  HttpPasswordAuthApi({Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: AppConfig.apiBaseUrl,
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 8),
              responseType: ResponseType.json,
            ),
          );

  final Dio _dio;

  Future<Map<String, dynamic>> _post(
    String path,
    Map<String, dynamic> body,
  ) async {
    final resp = await _dio.post<dynamic>(path, data: body);
    return resp.data as Map<String, dynamic>;
  }

  @override
  Future<PhoneStatus> checkPhone(String phone) async =>
      PhoneStatus.fromJson(await _post('/auth/check-phone', {'phone': phone}));

  @override
  Future<OtpRequest> requestCode(
    String phone, {
    required CodePurpose purpose,
    OtpChannel? channel,
  }) async => OtpRequest.fromJson(
    await _post('/auth/request-otp', {
      'phone': phone,
      'purpose': purpose.apiValue,
      'channel': ?channel?.apiValue,
    }),
  );

  @override
  Future<String> verifyCode(
    String phone,
    String code,
    CodePurpose purpose,
  ) async =>
      (await _post('/auth/verify-code', {
            'phone': phone,
            'code': code,
            'purpose': purpose.apiValue,
          }))['ticket']
          as String;

  @override
  Future<AuthSession> register(
    String phone,
    String ticket,
    String password,
  ) async => AuthSession.fromJson(
    await _post('/auth/register', {
      'phone': phone,
      'ticket': ticket,
      'password': password,
    }),
  );

  @override
  Future<AuthSession> login(String phone, String password) async =>
      AuthSession.fromJson(
        await _post('/auth/login', {'phone': phone, 'password': password}),
      );

  @override
  Future<AuthSession> resetPassword(
    String phone,
    String ticket,
    String password,
  ) async => AuthSession.fromJson(
    await _post('/auth/reset-password', {
      'phone': phone,
      'ticket': ticket,
      'password': password,
    }),
  );
}

/// In-memory backend following password-auth.md: one existing customer
/// (+7 701 234 56 78 / `yoko2026a`), code `123456`, growing resend pauses
/// (60 → 120 → 300 s, then 429 for an hour), lock after 5 wrong passwords.
class MockPasswordAuthApi implements PasswordAuthApi {
  MockPasswordAuthApi({
    this.delay = const Duration(milliseconds: 500),
    DateTime Function()? clock,
    Map<String, String>? passwords,
    this.noWhatsapp = const {},
  }) : _clock = clock ?? DateTime.now,
       _passwords = passwords ?? {'+77012345678': 'yoko2026a'};

  static const code = '123456';

  final Duration delay;
  final DateTime Function() _clock;
  final Map<String, String> _passwords;

  /// Numbers without WhatsApp — codes go by SMS.
  final Set<String> noWhatsapp;

  final _sends = <String, List<DateTime>>{};
  final _wrongPasswords = <String, int>{};
  final _lockedUntil = <String, DateTime>{};
  final _tickets = <String, (String phone, CodePurpose purpose)>{};
  var _ticketSeq = 0;

  Future<void> _wait() => delay == Duration.zero
      ? Future<void>.value()
      : Future<void>.delayed(delay);

  Never _fail(int status, Map<String, dynamic> body) {
    final ro = RequestOptions(path: '/auth');
    throw DioException(
      requestOptions: ro,
      response: Response(requestOptions: ro, statusCode: status, data: body),
      type: DioExceptionType.badResponse,
    );
  }

  @override
  Future<PhoneStatus> checkPhone(String phone) async {
    await _wait();
    final exists = _passwords.containsKey(phone);
    return PhoneStatus(exists: exists, hasPassword: exists);
  }

  @override
  Future<OtpRequest> requestCode(
    String phone, {
    required CodePurpose purpose,
    OtpChannel? channel,
  }) async {
    await _wait();
    final now = _clock();
    final key = '$phone/${purpose.name}';
    final recent = (_sends[key] ?? [])
        .where((t) => now.difference(t) < const Duration(hours: 1))
        .toList();
    if (recent.length >= 3) {
      final retry = recent.first.add(const Duration(hours: 1)).difference(now);
      _fail(429, {
        'detail': 'too_many_requests',
        'retry_after': retry.inSeconds,
      });
    }
    recent.add(now);
    _sends[key] = recent;
    const pauses = [60, 120, 300];
    final viaWhatsapp =
        channel == OtpChannel.whatsapp && !noWhatsapp.contains(phone);
    return OtpRequest(
      ttl: 300,
      resendAfter: pauses[recent.length - 1],
      channel: viaWhatsapp ? OtpChannel.whatsapp : OtpChannel.sms,
    );
  }

  @override
  Future<String> verifyCode(
    String phone,
    String code,
    CodePurpose purpose,
  ) async {
    await _wait();
    if (code != MockPasswordAuthApi.code) {
      _fail(422, {'detail': 'invalid_code'});
    }
    final ticket = 'vc_${++_ticketSeq}';
    _tickets[ticket] = (phone, purpose);
    return ticket;
  }

  void _useTicket(String ticket, String phone, CodePurpose purpose) {
    final t = _tickets.remove(ticket);
    if (t == null || t.$1 != phone || t.$2 != purpose) {
      _fail(422, {'detail': 'invalid_ticket'});
    }
  }

  void _checkStrength(String phone, String password) {
    final reason = passwordProblem(password, phone: phone);
    if (reason != null) {
      _fail(422, {'detail': 'weak_password', 'reason': reason});
    }
  }

  AuthSession _session(String phone, {String? name}) => AuthSession(
    accessToken: 'mock-access-$phone',
    refreshToken: 'mock-refresh-$phone',
    user: UserProfile(
      id: 'mock-$phone',
      phone: phone,
      fullName: name,
      bonusBalance: 1000,
      isRegistered: true,
    ),
  );

  @override
  Future<AuthSession> register(
    String phone,
    String ticket,
    String password,
  ) async {
    await _wait();
    _useTicket(ticket, phone, CodePurpose.register);
    if (_passwords.containsKey(phone)) _fail(409, {'detail': 'phone_taken'});
    _checkStrength(phone, password);
    _passwords[phone] = password;
    return _session(phone);
  }

  @override
  Future<AuthSession> login(String phone, String password) async {
    await _wait();
    final now = _clock();
    final locked = _lockedUntil[phone];
    if (locked != null && locked.isAfter(now)) {
      _fail(423, {
        'detail': 'account_locked',
        'retry_after': locked.difference(now).inSeconds,
      });
    }
    if (_passwords[phone] != password) {
      final wrong = (_wrongPasswords[phone] ?? 0) + 1;
      _wrongPasswords[phone] = wrong;
      if (wrong >= 5) {
        _wrongPasswords[phone] = 0;
        _lockedUntil[phone] = now.add(const Duration(minutes: 15));
        _fail(423, {'detail': 'account_locked', 'retry_after': 900});
      }
      _fail(401, {'detail': 'invalid_credentials', 'attempts_left': 5 - wrong});
    }
    _wrongPasswords[phone] = 0;
    return _session(phone, name: 'Айгерим Бекова');
  }

  @override
  Future<AuthSession> resetPassword(
    String phone,
    String ticket,
    String password,
  ) async {
    await _wait();
    _useTicket(ticket, phone, CodePurpose.reset);
    _checkStrength(phone, password);
    _passwords[phone] = password;
    _wrongPasswords[phone] = 0;
    _lockedUntil.remove(phone);
    return _session(phone, name: 'Айгерим Бекова');
  }
}

/// Latin, Cyrillic and Kazakh letters.
final passwordLetter = RegExp(r'[A-Za-zА-Яа-яЁёӘәҒғҚқҢңӨөҰұҮүҺһІі]');

/// Password rules (password-auth.md): null when OK, otherwise the server's
/// `reason` code.
String? passwordProblem(String password, {String? phone}) {
  if (password.length < 8) return 'too_short';
  if (!RegExp(r'\d').hasMatch(password)) return 'no_digit';
  if (!passwordLetter.hasMatch(password)) {
    return 'no_letter';
  }
  final digits = phone?.replaceAll(RegExp(r'\D'), '') ?? '';
  if (digits.isNotEmpty &&
      (password == digits ||
          password == phone ||
          password == digits.substring(1))) {
    return 'same_as_phone';
  }
  return null;
}
