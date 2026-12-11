import 'package:dio/dio.dart';

import '../config/app_config.dart';
import 'api_client.dart';

class ReferralInfo {
  const ReferralInfo({
    required this.code,
    required this.inviteLink,
    required this.bonusReferrer,
    required this.bonusUser,
  });

  final String code;
  final String inviteLink;
  final int bonusReferrer;
  final int bonusUser;

  factory ReferralInfo.fromJson(Map<String, dynamic> j) {
    final code = j['referral_code'] as String? ?? '';
    return ReferralInfo(
      code: code,
      // Built here, not taken from the server: the app owns the link domain
      // (the server sent the old yoko-sun.kz, which the app doesn't catch).
      inviteLink: code.isNotEmpty
          ? '${AppConfig.inviteDomain}/invite/$code'
          : j['invite_link'] as String? ?? '',
      bonusReferrer: (j['bonus_referrer'] as num?)?.toInt() ?? 300,
      bonusUser: (j['bonus_user'] as num?)?.toInt() ?? 1000,
    );
  }
}

class ReferralStats {
  const ReferralStats({
    required this.referredCount,
    required this.bonusesEarned,
    required this.team,
  });

  final int referredCount;
  final int bonusesEarned;
  final List<ReferralTeamMember> team;

  factory ReferralStats.fromJson(Map<String, dynamic> j) => ReferralStats(
        referredCount: (j['referred_count'] as num?)?.toInt() ?? 0,
        bonusesEarned: (j['bonuses_earned'] as num?)?.toInt() ?? 0,
        team: (j['team'] as List<dynamic>? ?? [])
            .map((e) => ReferralTeamMember.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class ReferralTeamMember {
  const ReferralTeamMember({
    required this.name,
    required this.orders,
    required this.total,
  });

  final String name;
  final int orders;
  final int total;

  factory ReferralTeamMember.fromJson(Map<String, dynamic> j) =>
      ReferralTeamMember(
        name: j['name'] as String? ?? 'Пользователь',
        orders: (j['orders'] as num?)?.toInt() ?? 0,
        total: (j['total'] as num?)?.toInt() ?? 0,
      );
}

/// What an invited person sees before signing up
/// (`GET /referral/invite/{code}`, no auth).
class InvitePreview {
  const InvitePreview({
    required this.code,
    this.referrerName,
    this.bonusUser = 1000,
    this.bonusReferrer = 300,
    this.valid = true,
  });

  final String code;

  /// First name of the inviter («Айгерим»); null → «Друг».
  final String? referrerName;

  /// YoCoin the invited person gets right after sign-up.
  final int bonusUser;

  /// YoCoin the inviter gets after the friend's first paid order.
  final int bonusReferrer;

  /// False when the server says the code does not exist.
  final bool valid;

  factory InvitePreview.fromJson(String code, Map<String, dynamic> j) {
    final name = (j['referrer_name'] as String?)?.trim();
    return InvitePreview(
      code: code,
      referrerName: name == null || name.isEmpty ? null : name,
      bonusUser: (j['bonus_user'] as num?)?.toInt() ?? 1000,
      bonusReferrer: (j['bonus_referrer'] as num?)?.toInt() ?? 300,
      valid: j['valid'] as bool? ?? true,
    );
  }
}

class ReferralApi {
  ReferralApi({Dio? dio})
      : _dio = dio ?? ApiClient.create();

  final Dio _dio;

  Options _auth(String token) =>
      Options(headers: {'Authorization': 'Bearer $token'});

  Future<ReferralInfo> getOrCreateCode(String token) async {
    final resp = await _dio.post<dynamic>(
      '/profile/referral-code',
      options: _auth(token),
    );
    return ReferralInfo.fromJson(resp.data as Map<String, dynamic>);
  }

  Future<ReferralStats> getStats(String token) async {
    final resp = await _dio.get<dynamic>(
      '/profile/referral-stats',
      options: _auth(token),
    );
    return ReferralStats.fromJson(resp.data as Map<String, dynamic>);
  }

  /// Applies a referral code for the current user and accrues the sign-up bonus.
  /// Returns bonus earned. Throws DioException on invalid_code / already_referred.
  Future<int> activateReferral(String token, String code) async {
    final resp = await _dio.post<dynamic>(
      '/profile/activate-referral',
      data: {'code': code.trim().toUpperCase()},
      options: _auth(token),
    );
    final data = resp.data as Map<String, dynamic>;
    return (data['bonus_earned'] as num?)?.toInt() ?? 0;
  }

  /// Inviter's name and both bonuses for the welcome screen. Never throws:
  /// offline or an older server → defaults (1 000 / 300, «Друг»); 404 →
  /// [InvitePreview.valid] false.
  Future<InvitePreview> getInvite(String code) async {
    final c = code.trim().toUpperCase();
    try {
      final resp = await _dio.get<dynamic>('/referral/invite/$c');
      final data = resp.data;
      if (data is Map<String, dynamic>) return InvitePreview.fromJson(c, data);
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) {
        final d = e.response?.data;
        final detail = d is Map ? d['detail'] : null;
        if (detail == 'invalid_code') {
          return InvitePreview(code: c, valid: false);
        }
      }
    } catch (_) {}
    return InvitePreview(code: c);
  }
}
