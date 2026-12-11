import 'package:shared_preferences/shared_preferences.dart';

import 'pending_invite.dart';

/// What the Play Install Referrer API returned (Android only).
typedef InstallReferrerData = ({String? referrer, DateTime? installBegin});

/// Android: carries an invite code through the Play Store install.
///
/// The `/invite/<code>` page links to Google Play with
/// `&referrer=invite_code%3D<code>`. After install, Play hands that string to
/// the app once (Install Referrer API, kept ~90 days). On the first launch we
/// read it, and if it holds a code, save it as a [PendingInvite] — exactly as
/// if the link had opened the app: the welcome screen shows and the code is
/// prefilled after SMS sign-in. No third-party SDK.
///
/// Checked once per install (pref [checkedKey]). Only a fresh install
/// counts ([maxAge]): an existing customer updating the app must not be
/// shown an old invite.
abstract final class InstallReferrerInvite {
  static const checkedKey = 'install_referrer_checked';
  static const maxAge = Duration(days: 7);

  static final _code = RegExp(r'^[A-Z0-9-]{4,20}$');

  /// `invite_code=RQKYRG` (also URL-encoded, or among utm_* params) → code.
  /// Organic installs (`utm_source=google-play&utm_medium=organic`) → null.
  static String? codeFrom(String? referrer) {
    var r = referrer?.trim() ?? '';
    if (r.isEmpty) return null;
    if (!r.contains('=') || r.contains('%3D') || r.contains('%3d')) {
      try {
        r = Uri.decodeComponent(r);
      } catch (_) {
        return null;
      }
    }
    final Map<String, String> params;
    try {
      params = Uri.splitQueryString(r);
    } catch (_) {
      return null;
    }
    final code = (params['invite_code'] ?? params['invite'] ?? '')
        .trim()
        .toUpperCase();
    return _code.hasMatch(code) ? code : null;
  }

  /// Reads the referrer once and saves the code. Never throws.
  static Future<String?> captureOnce({
    required Future<InstallReferrerData> Function() read,
    DateTime Function() now = DateTime.now,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(checkedKey) ?? false) return null;
      final data = await read();
      await prefs.setBool(checkedKey, true);
      final begin = data.installBegin;
      if (begin != null && now().difference(begin) > maxAge) return null;
      final code = codeFrom(data.referrer);
      if (code == null) return null;
      // A link that opened the app wins over the install referrer.
      if (await PendingInvite.peek() != null) return null;
      await PendingInvite.save(code);
      return code;
    } catch (_) {
      // No Play services / not from Play: nothing to carry over.
      return null;
    }
  }
}
