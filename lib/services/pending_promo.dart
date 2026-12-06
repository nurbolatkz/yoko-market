import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A promotion or giveaway id from an `https://app.yoko-sun.kz/promo/<id>`
/// link — same lifecycle as [PendingGift]: [save] on a cold start,
/// [consume] once the main screen is up, [incoming] while running.
abstract final class PendingPromo {
  static const _key = 'pending_promo_id';

  static final incoming = ValueNotifier<String?>(null);

  static final _id = RegExp(r'^[A-Za-z0-9_-]{1,64}$');

  /// `/promo/<id>` → id (the banner id), or null.
  static String? idFromUri(Uri uri) {
    final s = uri.pathSegments;
    if (s.length < 2 || s[0] != 'promo') return null;
    return _id.hasMatch(s[1]) ? s[1] : null;
  }

  static Future<void> save(String id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, id);
    } catch (_) {}
  }

  static Future<String?> consume() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final id = prefs.getString(_key);
      if (id != null) await prefs.remove(_key);
      return id;
    } catch (_) {
      return null;
    }
  }
}
