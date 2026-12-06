import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/codes.dart';

/// A gift-certificate code from an `https://app.yoko-sun.kz/gift/<code>` link.
///
/// Cold start: [save] before the first frame, [consume] once the main screen
/// is up. While running: [incoming] fires so the main screen opens the
/// certificate screen with the code filled in. Survives restarts (a guest
/// signs in first).
abstract final class PendingGift {
  static const _key = 'pending_gift_code';

  /// Latest code from a link while the app runs.
  static final incoming = ValueNotifier<String?>(null);

  /// `/gift/<code>` → normalised 12-char code, or null.
  static String? codeFromUri(Uri uri) {
    final s = uri.pathSegments;
    if (s.length < 2 || s[0] != 'gift') return null;
    final code = Codes.normalize(s[1]);
    return Codes.isGiftCardCode(code) ? code : null;
  }

  static Future<void> save(String code) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, code);
    } catch (_) {}
  }

  static Future<String?> consume() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final code = prefs.getString(_key);
      if (code != null) await prefs.remove(_key);
      return code;
    } catch (_) {
      return null;
    }
  }
}
