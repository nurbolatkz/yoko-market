import 'package:dio/dio.dart';

import '../config/app_config.dart';
import '../models/checkout_estimate.dart';
import '../models/loyalty.dart';
import '../models/wallet.dart';
import '../utils/codes.dart';
import 'api_client.dart';
import 'checkout_api.dart';
import 'loyalty_api.dart';

/// «Мой кошелёк»: gift balance, YoCoin, monthly cashback, history and
/// gift-card activation. See API_CONTRACT.md (`/wallet`, `/gift-cards/*`).
///
/// Implementation is picked by `--dart-define=MOCK_WALLET` (default `true`
/// until the backend is ready).
abstract class WalletApi {
  factory WalletApi() =>
      AppConfig.mockWallet ? MockWalletApi.shared : HttpWalletApi();

  Future<Wallet> getWallet(String token);

  Future<WalletHistoryPage> getHistory(
    String token, {
    int? cursor,
    int limit = 20,
  });

  /// Throws [GiftCardException] with a user-facing [GiftCardError].
  Future<GiftCardActivation> activateGiftCard(String token, String code);

  Future<List<SentGiftCard>> getSentGiftCards(String token);

  /// Unclaimed certificates bought for this customer's phone. Never throws
  /// for a missing endpoint (older server) — an empty list.
  Future<List<ReceivedGift>> getReceivedGifts(String token);

  /// Puts a received certificate on the gift balance. Throws
  /// [GiftCardException] (already claimed, expired, not this number).
  Future<GiftCardActivation> claimGift(String token, String id);

  /// Gift nominals (API_CONTRACT.md › POST /gift-cards/purchase).
  static const nominals = [5000, 10000, 20000, 50000];

  /// Card backgrounds and occasions for the gift wizard.
  Future<GiftDesigns> getGiftDesigns();

  /// Buys a certificate: to [recipientPhone] (the server texts them at
  /// [sendAt], or right after payment), or — without it — the buyer gets a
  /// code and a link to send themselves.
  Future<GiftCardPurchase> purchaseGiftCard(
    String token, {
    required int amount,
    String? recipientPhone,
    String? message,
    String? backgroundId,
    String? occasionId,
    String? recipientName,
    String? senderName,
    DateTime? sendAt,
    String paymentMethod,
  });

  /// Payment methods offered for a certificate — the same list (and the
  /// same on/off switches) as checkout: `GET /settings/delivery` ›
  /// `payment_methods`. Switched-off ones are dropped.
  Future<List<PaymentMethod>> getPaymentMethods();

  /// Status after paying (code and link once paid) (code and link once paid).
  Future<GiftCardPurchase> getGiftCard(String token, String id);
}

class HttpWalletApi implements WalletApi {
  HttpWalletApi({Dio? dio}) : _dio = dio ?? ApiClient.create();

  final Dio _dio;

  @override
  Future<Wallet> getWallet(String token) async {
    final resp = await _dio.get<dynamic>(
      '/wallet',
      options: ApiClient.bearer(token),
    );
    return Wallet.fromJson(resp.data as Map<String, dynamic>);
  }

  @override
  Future<WalletHistoryPage> getHistory(
    String token, {
    int? cursor,
    int limit = 20,
  }) async {
    final resp = await _dio.get<dynamic>(
      '/wallet/history',
      queryParameters: {'cursor': ?cursor, 'limit': limit},
      options: ApiClient.bearer(token),
    );
    return WalletHistoryPage.fromJson(resp.data as Map<String, dynamic>);
  }

  @override
  Future<GiftCardActivation> activateGiftCard(String token, String code) async {
    try {
      final resp = await _dio.post<dynamic>(
        '/gift-cards/activate',
        data: {'code': Codes.formatGiftCard(code)},
        options: ApiClient.bearer(token),
      );
      return GiftCardActivation.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 429) {
        throw const GiftCardException(GiftCardError.tooManyAttempts);
      }
      final data = e.response?.data;
      // 400 (contract) or the server's 404 not_found / 409 already_used,
      // expired / 422 code_required.
      if ((status == 400 || status == 404 || status == 409 || status == 422) &&
          data is Map) {
        throw GiftCardException(
          GiftCardError.fromCode(data['detail'] as String?),
        );
      }
      rethrow; // network / 401 / 5xx — handled by the caller's ErrorState
    }
  }

  @override
  Future<List<ReceivedGift>> getReceivedGifts(String token) async {
    try {
      final resp = await _dio.get<dynamic>(
        '/gift-cards/received',
        options: ApiClient.bearer(token),
      );
      final data = resp.data;
      final list = data is Map ? data['results'] : data;
      return (list as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ReceivedGift.fromJson)
          .toList();
    } on DioException catch (e) {
      if (e.response?.statusCode == 404) return const [];
      rethrow;
    }
  }

  @override
  Future<GiftCardActivation> claimGift(String token, String id) async {
    try {
      final resp = await _dio.post<dynamic>(
        '/gift-cards/$id/claim',
        options: ApiClient.bearer(token),
      );
      return GiftCardActivation.fromJson(resp.data as Map<String, dynamic>);
    } on DioException catch (e) {
      final data = e.response?.data;
      final status = e.response?.statusCode ?? 0;
      if (status >= 400 && status < 500 && data is Map) {
        throw GiftCardException(
          GiftCardError.fromCode(data['detail'] as String?),
        );
      }
      rethrow;
    }
  }

  @override
  Future<GiftCardPurchase> purchaseGiftCard(
    String token, {
    required int amount,
    String? recipientPhone,
    String? message,
    String? backgroundId,
    String? occasionId,
    String? recipientName,
    String? senderName,
    DateTime? sendAt,
    String paymentMethod = PaymentMethod.kaspi,
  }) async {
    final resp = await _dio.post<dynamic>(
      '/gift-cards/purchase',
      data: {
        'amount': amount,
        'recipient_phone': ?recipientPhone,
        'message': ?message,
        'background_id': ?backgroundId,
        'occasion_id': ?occasionId,
        'recipient_name': ?recipientName,
        'sender_name': ?senderName,
        'send_at': ?sendAt?.toUtc().toIso8601String(),
        'payment_method': paymentMethod,
      },
      options: ApiClient.bearer(token),
    );
    return GiftCardPurchase.fromJson(resp.data as Map<String, dynamic>);
  }

  @override
  Future<List<PaymentMethod>> getPaymentMethods() async {
    final s = await CheckoutApi(dio: _dio).getCheckoutSettings();
    return s.paymentMethods.where((m) => m.enabled).toList();
  }

  @override
  Future<GiftDesigns> getGiftDesigns() async {
    final resp = await _dio.get<dynamic>('/gift-cards/designs');
    return GiftDesigns.fromJson(resp.data as Map<String, dynamic>);
  }

  @override
  Future<GiftCardPurchase> getGiftCard(String token, String id) async {
    final resp = await _dio.get<dynamic>(
      '/gift-cards/$id',
      options: ApiClient.bearer(token),
    );
    return GiftCardPurchase.fromJson(resp.data as Map<String, dynamic>);
  }

  @override
  Future<List<SentGiftCard>> getSentGiftCards(String token) async {
    final resp = await _dio.get<dynamic>(
      '/gift-cards/sent',
      options: ApiClient.bearer(token),
    );
    return (resp.data as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(SentGiftCard.fromJson)
        .toList();
  }
}

/// In-memory stand-in for the backend, shared across screens so an
/// activation in one place shows up everywhere. 500 ms latency (AGENTS.md).
///
/// Demo codes (dashes and Cyrillic look-alikes are accepted):
/// - `K7QM-29XT-H4PB` → 20 000 ₸ from «Асель»
/// - `DEMA-5555-CARD` → 5 000 ₸
/// - `USED-USED-USED` → already activated
/// - `EXPD-EXPD-EXPD` → expired
/// - any other code → not found; 5 failures → too many attempts
class MockWalletApi implements WalletApi {
  MockWalletApi({
    this.delay = const Duration(milliseconds: 500),
    DateTime Function()? clock,
    LoyaltyRules? rules,
  }) : _clock = clock ?? DateTime.now,
       _rules = rules ?? MockLoyaltyApi.rules {
    _seedHistory();
  }

  static final shared = MockWalletApi();

  final Duration delay;
  final DateTime Function() _clock;
  final LoyaltyRules _rules;

  static const maxFailedAttempts = 5;
  static const _monthSpent = 62500;

  /// code → (amount, from, message, background id, occasion id).
  static final _cards = <String, (int, String?, String?, String?, String?)>{
    'K7QM29XTH4PB': (
      20000,
      'Асель',
      'С днём рождения малыша!',
      'berry',
      'baby',
    ),
    'DEMA5555CARD': (5000, null, null, null, null),
  };

  final List<SentGiftCard> _sent = [];
  final Map<String, GiftCardPurchase> _purchases = {};
  int _codeSeq = 0;

  int _giftBalance = 0;
  DateTime? _giftExpiresAt;
  final int _yocoinBalance = 1250;
  int _failedAttempts = 0;
  int _nextId = 100;
  final Set<String> _activated = {'USEDUSEDUSED'};
  final List<WalletTx> _history = [];

  void _seedHistory() {
    final now = _clock();
    _history.addAll([
      WalletTx(
        id: _nextId++,
        kind: WalletTxKind.yocoin,
        amount: 140,
        reason: 'monthly_cashback',
        title: 'Кэшбэк за прошлый месяц',
        createdAt: DateTime(now.year, now.month, 1, 0, 5),
      ),
      WalletTx(
        id: _nextId++,
        kind: WalletTxKind.yocoin,
        amount: 300,
        reason: 'referral_reward',
        title: 'Друг сделал первый заказ',
        createdAt: now.subtract(const Duration(days: 9)),
      ),
      WalletTx(
        id: _nextId++,
        kind: WalletTxKind.yocoin,
        amount: 1000,
        reason: 'registration_bonus',
        title: 'Бонус за регистрацию',
        createdAt: now.subtract(const Duration(days: 30)),
      ),
    ]);
    _history.sort((a, b) => b.createdAt.compareTo(a.createdAt));
  }

  @override
  Future<Wallet> getWallet(String token) async {
    await Future<void>.delayed(delay);
    return Wallet(
      giftBalance: _giftBalance,
      giftExpiresAt: _giftExpiresAt,
      yocoinBalance: _yocoinBalance,
      cashback: _cashback(),
    );
  }

  /// What the server would compute for the current month.
  MonthlyCashback _cashback() {
    final now = _clock();
    final tiers = _rules.tiers;
    final reached = tiers.where((t) => t.minMonthlySpend <= _monthSpent);
    final current = reached.isEmpty ? null : reached.last;
    final upcoming = tiers.where((t) => t.minMonthlySpend > _monthSpent);
    final next = upcoming.isEmpty ? null : upcoming.first;
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final percent = current?.percent ?? 0;
    return MonthlyCashback(
      monthLabel: _months[now.month - 1],
      monthSpent: _monthSpent,
      currentPercent: percent,
      nextPercent: next?.percent,
      nextThreshold: next?.minMonthlySpend,
      leftToNext: next == null ? 0 : next.minMonthlySpend - _monthSpent,
      daysLeft: daysInMonth - now.day,
      previewAmount: _monthSpent * percent ~/ 100,
    );
  }

  @override
  Future<WalletHistoryPage> getHistory(
    String token, {
    int? cursor,
    int limit = 20,
  }) async {
    await Future<void>.delayed(delay);
    final start = cursor == null
        ? 0
        : _history.indexWhere((t) => t.id == cursor).clamp(0, _history.length);
    final end = (start + limit).clamp(0, _history.length);
    return WalletHistoryPage(
      items: _history.sublist(start, end),
      nextCursor: end < _history.length ? _history[end].id : null,
    );
  }

  @override
  Future<GiftCardActivation> activateGiftCard(String token, String code) async {
    await Future<void>.delayed(delay);
    if (_failedAttempts >= maxFailedAttempts) {
      throw const GiftCardException(GiftCardError.tooManyAttempts);
    }
    final c = Codes.normalize(code);
    GiftCardError? error;
    if (_activated.contains(c)) {
      error = GiftCardError.alreadyActivated;
    } else if (c == 'EXPDEXPDEXPD') {
      error = GiftCardError.expired;
    } else if (!Codes.isGiftCardCode(c) || !_cards.containsKey(c)) {
      error = GiftCardError.invalidCode;
    }
    if (error != null) {
      _failedAttempts++;
      throw GiftCardException(error);
    }

    final (amount, fromName, message, bgId, occasionId) = _cards[c]!;
    final now = _clock();
    _activated.add(c);
    _giftBalance += amount;
    _giftExpiresAt = DateTime(now.year + 1, now.month, now.day);
    _history.insert(
      0,
      WalletTx(
        id: _nextId++,
        kind: WalletTxKind.gift,
        amount: amount,
        reason: 'gift_card_activated',
        title: fromName != null ? 'Подарок от $fromName' : 'Подарочная карта',
        createdAt: now,
      ),
    );
    return GiftCardActivation(
      amount: amount,
      giftBalance: _giftBalance,
      expiresAt: _giftExpiresAt,
      fromName: fromName,
      message: message,
      background: designs.backgrounds.where((b) => b.id == bgId).firstOrNull,
      occasion: designs.occasions.where((o) => o.id == occasionId).firstOrNull,
    );
  }

  /// id → code of certificates «bought for this phone» (demo and tests).
  final _received = <String, String>{};

  /// Pretends someone bought [code] (a demo code) for this customer.
  void addReceived(String code, {String? id}) {
    _received[id ?? 'r${_received.length + 1}'] = Codes.normalize(code);
  }

  @override
  Future<List<ReceivedGift>> getReceivedGifts(String token) async {
    await Future<void>.delayed(delay);
    return [
      for (final MapEntry(key: id, value: code) in _received.entries)
        if (_cards[code] case (
          final amount,
          final from,
          final message,
          final bgId,
          final occasionId,
        ))
          ReceivedGift(
            id: id,
            amount: amount,
            fromName: from,
            message: message,
            background: designs.backgrounds
                .where((b) => b.id == bgId)
                .firstOrNull,
            occasion: designs.occasions
                .where((o) => o.id == occasionId)
                .firstOrNull,
          ),
    ];
  }

  @override
  Future<GiftCardActivation> claimGift(String token, String id) async {
    final code = _received.remove(id);
    if (code == null) {
      await Future<void>.delayed(delay);
      throw const GiftCardException(GiftCardError.alreadyActivated);
    }
    return activateGiftCard(token, code);
  }

  @override
  Future<List<SentGiftCard>> getSentGiftCards(String token) async {
    await Future<void>.delayed(delay);
    return [
      ..._sent.reversed,
      SentGiftCard(
        id: '314',
        amount: 10000,
        recipientLabel: '+7 701 ••• 45 67',
        status: 'activated',
        createdAt: _clock().subtract(const Duration(days: 3)),
      ),
    ];
  }

  /// Same list the backend will serve (gift-cards.md › Дизайн). Colours are
  /// data here, as they will be in the API response; occasion stickers
  /// arrive later as images from the client.
  static final designs = GiftDesigns.fromJson(const {
    'backgrounds': [
      {
        'id': 'brand',
        'label': 'YO',
        'colors': ['#F25A1D', '#E3222F'],
      },
      {
        'id': 'sunny',
        'label': 'Солнце',
        'colors': ['#FFD425', '#FCAF03'],
        'text': 'dark',
      },
      {
        'id': 'peach',
        'label': 'Персик',
        'colors': ['#FCE9DF', '#F7B9A0'],
        'text': 'dark',
      },
      {
        'id': 'berry',
        'label': 'Ягода',
        'colors': ['#CC0966', '#E3222F'],
      },
      {
        'id': 'mint',
        'label': 'Мята',
        'colors': ['#2BB673', '#1B7F86'],
      },
      {
        'id': 'night',
        'label': 'Ночь',
        'colors': ['#2E3A8C', '#5B2E8C'],
      },
    ],
    'occasions': [
      {
        'id': 'birthday',
        'title': 'День рождения',
        'greeting': 'С днём рождения!',
      },
      {
        'id': 'birthday_kk',
        'title': 'Туған күн',
        'greeting': 'Туған күніңмен!',
      },
      {
        'id': 'baby',
        'title': 'Рождение малыша',
        'greeting': 'С рождением малыша!',
      },
      {'id': 'new_year', 'title': 'Новый год', 'greeting': 'С Новым годом!'},
      {'id': 'nauryz', 'title': 'Наурыз', 'greeting': 'Наурыз құтты болсын!'},
      {'id': 'march8', 'title': '8 Марта', 'greeting': 'С 8 Марта!'},
      {'id': 'thanks', 'title': 'Спасибо', 'greeting': 'Спасибо!'},
      {'id': 'none', 'title': 'Без повода'},
    ],
  });

  @override
  Future<List<PaymentMethod>> getPaymentMethods() async {
    await Future<void>.delayed(delay);
    return const [
      PaymentMethod(code: PaymentMethod.card, name: 'Банковская карта'),
      PaymentMethod(code: PaymentMethod.kaspi, name: 'Kaspi Pay'),
    ];
  }

  @override
  Future<GiftDesigns> getGiftDesigns() async {
    await Future<void>.delayed(delay);
    return designs;
  }

  /// Mock payment succeeds at once; the minted code can then be activated
  /// (try it from another account: the link fills it in).
  @override
  Future<GiftCardPurchase> purchaseGiftCard(
    String token, {
    required int amount,
    String? recipientPhone,
    String? message,
    String? backgroundId,
    String? occasionId,
    String? recipientName,
    String? senderName,
    DateTime? sendAt,
    String paymentMethod = PaymentMethod.kaspi,
  }) async {
    await Future<void>.delayed(delay);
    if (!WalletApi.nominals.contains(amount)) {
      final ro = RequestOptions(path: '/gift-cards/purchase');
      throw DioException(
        requestOptions: ro,
        response: Response(
          requestOptions: ro,
          statusCode: 422,
          data: {'detail': 'invalid_amount'},
        ),
      );
    }
    const a = Codes.alphabet;
    final n = 1000003 * (++_codeSeq) + _clock().millisecondsSinceEpoch;
    final code = List.generate(
      12,
      (i) => a[(n ~/ (i + 1) + i * 7) % a.length],
    ).join();
    _cards[code] = (
      amount,
      senderName ?? 'Айгерим',
      message,
      backgroundId,
      occasionId,
    );
    final id = '${400 + _codeSeq}';
    final label = recipientPhone == null ? null : _mask(recipientPhone);
    final scheduled =
        recipientPhone != null && sendAt != null && sendAt.isAfter(_clock());
    _sent.add(
      SentGiftCard(
        id: id,
        amount: amount,
        recipientLabel: [
          if (recipientName != null && recipientName.isNotEmpty) recipientName,
          label ?? 'Ссылкой',
        ].join(' · '),
        status: scheduled ? 'scheduled' : 'sold',
        createdAt: _clock(),
        sendAt: scheduled ? sendAt : null,
      ),
    );
    final formatted = Codes.formatGiftCard(code);
    final p = GiftCardPurchase(
      id: id,
      amount: amount,
      status: scheduled ? 'scheduled' : 'sold',
      code: recipientPhone == null ? formatted : null,
      shareUrl: recipientPhone == null
          ? '${AppConfig.inviteDomain}/gift/$formatted'
          : null,
      recipientLabel: label,
    );
    _purchases[id] = p;
    return p;
  }

  @override
  Future<GiftCardPurchase> getGiftCard(String token, String id) async {
    await Future<void>.delayed(delay);
    return _purchases[id] ??
        GiftCardPurchase(id: id, amount: 0, status: 'pending_payment');
  }

  static String _mask(String phone) {
    final d = phone.replaceAll(RegExp(r'\D'), '');
    if (d.length < 4) return phone;
    return '+7 ${d.substring(1, 4)} ••• ${d.substring(d.length - 4, d.length - 2)} '
        '${d.substring(d.length - 2)}';
  }

  static const _months = [
    'Январь',
    'Февраль',
    'Март',
    'Апрель',
    'Май',
    'Июнь',
    'Июль',
    'Август',
    'Сентябрь',
    'Октябрь',
    'Ноябрь',
    'Декабрь',
  ];
}
