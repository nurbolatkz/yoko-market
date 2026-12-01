import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../config/app_config.dart';
import '../models/otp_request.dart';
import '../models/user_profile.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';

enum AuthState { unknown, guest, authenticated, sessionError, sessionExpired }

class AuthProvider with ChangeNotifier {
  AuthProvider({AuthService? authService})
    : _auth = authService ?? AuthService() {
    // Every Dio built by ApiClient refreshes through here on a 401, so a
    // failed refresh also moves the app into sessionExpired/sessionError.
    ApiClient.configure(refresher: ensureFreshToken, reader: getAccessToken);
  }

  final AuthService _auth;

  AuthState _state = AuthState.unknown;
  AuthState get state => _state;
  bool get isAuthenticated => _state == AuthState.authenticated;

  UserProfile? _user;
  UserProfile? get user => _user;

  // Called once from main.dart via AuthProvider()..init().
  Future<void> init() => _tryRestoreSession();

  // Called from the "Повторить" button in ProfileScreen.
  Future<void> retryInit() async {
    _state = AuthState.unknown;
    notifyListeners();
    await _tryRestoreSession();
  }

  Future<void> _tryRestoreSession() async {
    try {
      final hasSession = await _auth.hasSession();
      if (!hasSession) {
        _state = AuthState.guest;
        notifyListeners();
        return;
      }
      final newToken = await _auth.tryRefresh();
      if (newToken == null) {
        // _doRefresh clears tokens on 401; on network error tokens are preserved.
        // sessionExpired = 401 (tokens gone, must re-login).
        // sessionError   = network failure (tokens intact, can retry).
        final stillHasSession = await _auth.hasSession();
        _state = stillHasSession
            ? AuthState.sessionError
            : AuthState.sessionExpired;
        notifyListeners();
        return;
      }
      _user = await _auth.getProfile();
      _state = _user != null ? AuthState.authenticated : AuthState.guest;
    } catch (_) {
      // SecureStorage unavailable (test env) — treat as guest.
      _state = AuthState.guest;
    }
    notifyListeners();
  }

  Future<String?> getAccessToken() => _auth.getAccessToken();

  // Calls the single-flight refresh and updates auth state on failure.
  // Use when an API call returns 401 to attempt silent re-auth before giving up.
  Future<String?> ensureFreshToken() async {
    final newToken = await _auth.tryRefresh();
    if (newToken == null) {
      final stillHasSession = await _auth.hasSession();
      if (!stillHasSession) _user = null;
      _state = stillHasSession
          ? AuthState.sessionError
          : AuthState.sessionExpired;
      notifyListeners();
    }
    return newToken;
  }

  Future<UserProfile> patchUser({String? fullName, String? cityCode}) async {
    final updated = await _auth.patchProfile(fullName: fullName, cityCode: cityCode);
    _user = updated;
    notifyListeners();
    return updated;
  }

  Future<OtpRequest> requestOtp(String phone, {OtpChannel? channel}) =>
      _auth.requestOtp(phone, channel: channel);

  /// Login / confirmation code: WhatsApp first when [AppConfig.otpWhatsapp]
  /// is on, SMS otherwise. A number without WhatsApp
  /// (`whatsapp_not_available`) gets the code by SMS right away. Pass
  /// [channel] to force one (the «Получить код по SMS» button).
  Future<OtpRequest> requestLoginCode(
    String phone, {
    OtpChannel? channel,
  }) async {
    final wanted =
        channel ?? (AppConfig.otpWhatsapp ? OtpChannel.whatsapp : null);
    try {
      return await _auth.requestOtp(phone, channel: wanted);
    } on DioException catch (e) {
      final data = e.response?.data;
      final detail = data is Map ? data['detail'] : null;
      if (wanted == OtpChannel.whatsapp && detail == 'whatsapp_not_available') {
        final sms = await _auth.requestOtp(phone, channel: OtpChannel.sms);
        return sms.asWhatsappFallback();
      }
      rethrow;
    }
  }

  // Verifies the OTP and stores fresh tokens without touching _user / _state.
  // Used when OTP is needed only for identity confirmation (e.g. account deletion)
  // so the UI does not flicker through an auth-state cycle.
  Future<void> verifyOtpSilent(String phone, String code) async {
    await _auth.verifyOtp(phone, code);
  }

  Future<void> login(String phone, String code) async {
    _user = await _auth.verifyOtp(phone, code);
    _state = AuthState.authenticated;
    notifyListeners();
  }

  Future<void> logout() async {
    await _auth.logout();
    _user = null;
    _state = AuthState.guest;
    notifyListeners();
  }

  Future<void> deleteAccount() async {
    await _auth.deleteAccount();
    _user = null;
    _state = AuthState.guest;
    notifyListeners();
  }
}
