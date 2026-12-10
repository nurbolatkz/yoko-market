import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'pending_gift.dart';
import 'pending_promo.dart';

/// Where a tapped push leads.
sealed class PushTarget {
  const PushTarget();

  /// Reads the `data` of a push (waiting-backend-endpoints/push.md):
  /// `link` (an app.yoko-sun.kz deep link) wins, then `type` + ids.
  /// Anything unknown opens the notifications feed.
  static PushTarget fromData(Map<String, dynamic> data) {
    final link = Uri.tryParse('${data['link'] ?? ''}');
    if (link != null && link.pathSegments.isNotEmpty) {
      final gift = PendingGift.codeFromUri(link);
      if (gift != null) return GiftTarget(gift);
      final promo = PendingPromo.idFromUri(link);
      if (promo != null) return PromoTarget(promo);
    }
    final type = '${data['type'] ?? ''}';
    String? str(String k) {
      final v = data[k];
      return v == null || '$v'.isEmpty ? null : '$v';
    }

    switch (type) {
      case 'order_status':
        final id = str('order_id');
        final number = str('order_number');
        if (id != null || number != null) {
          return OrderTarget(id: id, number: number);
        }
      case 'promo':
        final id = str('promo_id');
        if (id != null) return PromoTarget(id);
      case 'referral_bonus':
        final amount = int.tryParse(str('amount') ?? '');
        if (amount != null && amount > 0) {
          return ReferralBonusTarget(amount, friendName: str('friend_name'));
        }
        return const WalletTarget();
      case 'gift_received':
        return ReceivedGiftTarget(str('gift_id'));
      case 'cashback':
      case 'gift_card':
        return const WalletTarget();
    }
    return const FeedTarget();
  }
}

class OrderTarget extends PushTarget {
  const OrderTarget({this.id, this.number});
  final String? id;
  final String? number;
}

class GiftTarget extends PushTarget {
  const GiftTarget(this.code);
  final String code;
}

class PromoTarget extends PushTarget {
  const PromoTarget(this.id);
  final String id;
}

/// The inviter is paid for a friend's first order: «+N YoCoin» celebration.
class ReferralBonusTarget extends PushTarget {
  const ReferralBonusTarget(this.amount, {this.friendName});
  final int amount;
  final String? friendName;
}

/// Someone bought a certificate for this customer's number: «Вам подарок».
class ReceivedGiftTarget extends PushTarget {
  const ReceivedGiftTarget(this.id);

  /// Null → the first unclaimed gift.
  final String? id;
}

class WalletTarget extends PushTarget {
  const WalletTarget();
}

class FeedTarget extends PushTarget {
  const FeedTarget();
}

/// One received push.
class PushMessage {
  const PushMessage({this.title, this.body, this.data = const {}});

  final String? title;
  final String? body;
  final Map<String, dynamic> data;

  PushTarget get target => PushTarget.fromData(data);
}

enum PushPermission { notAsked, granted, denied }

/// The messaging platform (Firebase in the app, a fake in tests).
abstract class PushMessaging {
  Future<void> init();
  Future<PushPermission> permission();

  /// Shows the system prompt (once per install on iOS).
  Future<PushPermission> requestPermission();
  Future<String?> token();
  Future<void> deleteToken();
  Stream<String> get onTokenRefresh;

  /// Pushes received while the app is open.
  Stream<PushMessage> get onForeground;

  /// Pushes tapped while the app was in the background.
  Stream<PushMessage> get onOpened;

  /// The push that cold-started the app, if any.
  Future<PushMessage?> initialMessage();
}

/// `POST /mobile/push-token` / `DELETE` (already in Django).
abstract class PushTokenApi {
  factory PushTokenApi() = HttpPushTokenApi;
  Future<void> register(String authToken, String pushToken);
  Future<void> unregister(String authToken);
}

class HttpPushTokenApi implements PushTokenApi {
  HttpPushTokenApi({Dio? dio}) : _dio = dio ?? ApiClient.create();
  final Dio _dio;

  @override
  Future<void> register(String authToken, String pushToken) async {
    await _dio.post<dynamic>(
      '/mobile/push-token',
      data: {'token': pushToken, 'platform': 'fcm'},
      options: ApiClient.bearer(authToken),
    );
  }

  @override
  Future<void> unregister(String authToken) async {
    await _dio.delete<dynamic>(
      '/mobile/push-token',
      options: ApiClient.bearer(authToken),
    );
  }
}

/// Push for the whole app: permission, the device token on the server,
/// taps and pushes received while open. [instance] is null when the build
/// has no Firebase keys (AppConfig.pushConfigured) — every caller then
/// skips push quietly.
class PushService {
  PushService(this._messaging, {PushTokenApi? api})
    : _api = api ?? PushTokenApi();

  static PushService? instance;

  /// Tapped pushes waiting for the main screen.
  static final incoming = ValueNotifier<PushTarget?>(null);

  final PushMessaging _messaging;
  final PushTokenApi _api;

  final _foreground = StreamController<PushMessage>.broadcast();
  StreamSubscription<String>? _refreshSub;
  String? _authToken;
  PushMessage? _initial;

  static const _askedKey = 'push_prompt_shown';

  /// Pushes received while the app is open — the main screen shows a banner.
  Stream<PushMessage> get foreground => _foreground.stream;

  Future<void> start() async {
    await _messaging.init();
    _messaging.onForeground.listen(_foreground.add);
    _messaging.onOpened.listen((m) => incoming.value = m.target);
    _initial = await _messaging.initialMessage();
  }

  /// The push that opened the app, once.
  PushTarget? takeInitial() {
    final m = _initial;
    _initial = null;
    return m?.target;
  }

  Future<PushPermission> permission() => _messaging.permission();

  /// Signed in: send the device token to the server, and again whenever
  /// Firebase rotates it. No-op until the customer allowed push.
  Future<void> signedIn(String authToken) async {
    _authToken = authToken;
    if (await _messaging.permission() != PushPermission.granted) return;
    try {
      final token = await _messaging.token();
      if (token != null) await _api.register(authToken, token);
    } catch (_) {}
    _refreshSub ??= _messaging.onTokenRefresh.listen((t) async {
      final auth = _authToken;
      if (auth == null) return;
      try {
        await _api.register(auth, t);
      } catch (_) {}
    });
  }

  /// Before the session is cleared: stop pushes to this phone.
  Future<void> signedOut(String? authToken) async {
    _authToken = null;
    await _refreshSub?.cancel();
    _refreshSub = null;
    try {
      if (authToken != null) await _api.unregister(authToken);
    } catch (_) {}
    try {
      await _messaging.deleteToken();
    } catch (_) {}
  }

  /// System prompt, then the token goes to the server.
  Future<PushPermission> enable(String? authToken) async {
    final p = await _messaging.requestPermission();
    if (p == PushPermission.granted && authToken != null) {
      await signedIn(authToken);
    }
    return p;
  }

  /// The soft ask («Сообщим, когда заказ в пути») is shown once, and only
  /// while the system prompt has not been answered.
  Future<bool> shouldAsk() async {
    if (await _messaging.permission() != PushPermission.notAsked) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      return !(prefs.getBool(_askedKey) ?? false);
    } catch (_) {
      return false;
    }
  }

  Future<void> markAsked() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_askedKey, true);
    } catch (_) {}
  }
}
