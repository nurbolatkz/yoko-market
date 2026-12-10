import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists a pending referral invite code across cold starts and screen transitions.
///
/// Lifecycle:
///   1. App opens via deep link `/invite/{code}` → [save] stores the code.
///   2. After OTP: [consume] returns the code and clears it atomically.
///   3. If user skips the invite step: [clear] removes it.
///
/// Uses SharedPreferences so the code survives process restarts.
abstract final class PendingInvite {
  static const _key = 'pending_invite_code';

  /// A `/invite/<code>` link opened while the app runs; [MainScreen] shows
  /// the welcome for the invited person and resets it to null.
  static final incoming = ValueNotifier<String?>(null);

  /// The stored code without removing it (the welcome screen shows it;
  /// the code is used up only after sign-up).
  static Future<String?> peek() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_key);
  }

  static Future<void> save(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, code.trim().toUpperCase());
  }

  /// Returns the stored code and removes it atomically, or null if none.
  static Future<String?> consume() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(_key);
    if (code != null) await prefs.remove(_key);
    return code;
  }

  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
