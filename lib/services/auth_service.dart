import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../config/app_config.dart';
import '../models/otp_request.dart';
import '../models/user_profile.dart';

class AuthService {
  AuthService({Dio? dio})
    : _dio = dio ?? Dio(
        BaseOptions(
          baseUrl: AppConfig.apiBaseUrl,
          connectTimeout: const Duration(seconds: 8),
          receiveTimeout: const Duration(seconds: 8),
          responseType: ResponseType.json,
        ),
      );

  final Dio _dio;
  static const _storage = FlutterSecureStorage();
  static const _accessKey = 'yoko_access';
  static const _refreshKey = 'yoko_refresh';

  // Serialises concurrent callers so only one HTTP refresh is in-flight at a time.
  // Single-use refresh tokens mean a second parallel attempt would send the already-
  // rotated token, getting a 401 and erroneously clearing the freshly-saved pair.
  Completer<String?>? _refreshInFlight;

  /// Asks for a login code. [channel] null → the server picks (today: SMS).
  /// The answer says where the code really went.
  Future<OtpRequest> requestOtp(String phone, {OtpChannel? channel}) async {
    final resp = await _dio.post<dynamic>(
      '/auth/request-otp',
      data: {'phone': phone, 'channel': ?channel?.apiValue},
    );
    return OtpRequest.fromJson(resp.data as Map<String, dynamic>);
  }

  Future<UserProfile> verifyOtp(String phone, String code) async {
    final resp = await _dio.post<dynamic>(
      '/auth/verify-otp',
      data: {'phone': phone, 'code': code},
    );
    final data = resp.data as Map<String, dynamic>;
    await _saveTokens(
      data['access_token'] as String,
      data['refresh_token'] as String,
    );
    return UserProfile.fromJson(data['user'] as Map<String, dynamic>);
  }

  /// Stores the tokens of a session obtained elsewhere (password sign-in).
  Future<void> saveSession(String access, String refresh) =>
      _saveTokens(access, refresh);

  Future<String?> tryRefresh() async {
    // If a refresh is already in flight, piggyback on it instead of starting another.
    if (_refreshInFlight != null) return _refreshInFlight!.future;

    final completer = Completer<String?>();
    _refreshInFlight = completer;

    try {
      final result = await _doRefresh();
      completer.complete(result);
      return result;
    } catch (e, st) {
      completer.completeError(e, st);
      rethrow;
    } finally {
      if (_refreshInFlight == completer) _refreshInFlight = null;
    }
  }

  Future<String?> _doRefresh() async {
    final refreshToken = await _storage.read(key: _refreshKey);
    if (refreshToken == null) return null;
    try {
      final resp = await _dio.post<dynamic>(
        '/auth/refresh',
        data: {'refresh_token': refreshToken},
      );
      final data = resp.data as Map<String, dynamic>;
      final newAccess = data['access_token'] as String;
      final newRefresh = data['refresh_token'] as String;
      await _saveTokens(newAccess, newRefresh);
      return newAccess;
    } on DioException catch (e) {
      if ((e.response?.statusCode ?? 0) == 401) {
        // Refresh token is invalid or expired — clear both tokens so the next
        // app start presents the login screen rather than looping on 401s.
        await clearTokens();
      }
      return null;
    }
  }

  Future<UserProfile> patchProfile({String? fullName, String? cityCode}) async {
    final token = await _storage.read(key: _accessKey);
    if (token == null) throw Exception('no_token');
    final data = <String, dynamic>{
      'full_name': ?fullName,
      'city': ?cityCode,
    };
    await _dio.patch<dynamic>(
      '/profile',
      data: data,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    // PATCH returns {ok: true}, not a profile — re-fetch to get updated fields.
    final updated = await getProfile();
    if (updated == null) throw Exception('profile_unavailable');
    return updated;
  }

  Future<UserProfile?> getProfile() async {
    final token = await _storage.read(key: _accessKey);
    if (token == null) return null;
    try {
      final resp = await _dio.get<dynamic>(
        '/profile',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      return UserProfile.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      if ((e.response?.statusCode ?? 0) == 401) return null;
      rethrow;
    }
  }

  Future<void> logout() async {
    final refreshToken = await _storage.read(key: _refreshKey);
    await clearTokens();
    if (refreshToken != null) {
      try {
        await _dio.post<dynamic>(
          '/auth/logout',
          data: {'refresh_token': refreshToken},
        );
      } catch (_) {}
    }
  }

  Future<void> deleteAccount() async {
    final token = await _storage.read(key: _accessKey);
    if (token == null) throw Exception('no_token');
    await _dio.delete<dynamic>(
      '/auth/account',
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
    await clearTokens();
  }

  Future<String?> getAccessToken() => _storage.read(key: _accessKey);

  Future<bool> hasSession() async =>
      await _storage.read(key: _refreshKey) != null;

  Future<void> _saveTokens(String access, String refresh) async {
    await _storage.write(key: _accessKey, value: access);
    await _storage.write(key: _refreshKey, value: refresh);
  }

  Future<void> clearTokens() async {
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
  }
}
