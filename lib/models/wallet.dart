import 'package:flutter/painting.dart';

import '../theme/app_theme.dart';
import 'loyalty.dart';

/// «Мой кошелёк»: gift balance (paid money, ₸) and YoCoin (bonus) are kept
/// separately — see API_CONTRACT.md `GET /wallet`.
class Wallet {
  const Wallet({
    required this.giftBalance,
    required this.giftExpiresAt,
    required this.yocoinBalance,
    required this.cashback,
  });

  final int giftBalance;
  final DateTime? giftExpiresAt;
  final int yocoinBalance;
  final MonthlyCashback? cashback;

  factory Wallet.fromJson(Map<String, dynamic> j) => Wallet(
    giftBalance: (j['gift_balance'] as num?)?.toInt() ?? 0,
    giftExpiresAt: DateTime.tryParse(j['gift_expires_at'] as String? ?? ''),
    yocoinBalance: (j['yocoin_balance'] as num?)?.toInt() ?? 0,
    cashback: j['cashback'] is Map<String, dynamic>
        ? MonthlyCashback.fromJson(j['cashback'] as Map<String, dynamic>)
        : null,
  );
}

enum WalletTxKind { gift, yocoin }

class WalletTx {
  const WalletTx({
    required this.id,
    required this.kind,
    required this.amount,
    required this.reason,
    required this.title,
    required this.createdAt,
  });

  final int id;
  final WalletTxKind kind;

  /// Positive = credit, negative = debit.
  final int amount;

  /// e.g. `gift_card_activated`, `order_payment`, `monthly_cashback`,
  /// `referral_reward`, `registration_bonus`, `birthday_bonus`, `expired`.
  final String reason;
  final String title;
  final DateTime createdAt;

  bool get isCredit => amount > 0;

  factory WalletTx.fromJson(Map<String, dynamic> j) => WalletTx(
    id: (j['id'] as num).toInt(),
    kind: j['kind'] == 'gift' ? WalletTxKind.gift : WalletTxKind.yocoin,
    amount: (j['amount'] as num).toInt(),
    reason: j['reason'] as String? ?? '',
    title: j['title'] as String? ?? '',
    createdAt:
        DateTime.tryParse(j['created_at'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
  );
}

class WalletHistoryPage {
  const WalletHistoryPage({required this.items, required this.nextCursor});

  final List<WalletTx> items;

  /// Null when there are no more pages.
  final int? nextCursor;

  factory WalletHistoryPage.fromJson(Map<String, dynamic> j) =>
      WalletHistoryPage(
        items: (j['items'] as List<dynamic>? ?? const [])
            .whereType<Map<String, dynamic>>()
            .map(WalletTx.fromJson)
            .toList(),
        nextCursor: (j['next_cursor'] as num?)?.toInt(),
      );
}

class GiftCardActivation {
  const GiftCardActivation({
    required this.amount,
    required this.giftBalance,
    required this.expiresAt,
    this.fromName,
    this.message,
    this.background,
    this.occasion,
  });

  final int amount;
  final int giftBalance;
  final DateTime? expiresAt;
  final String? fromName;
  final String? message;

  /// The design the giver chose; null — the brand card.
  final GiftBackground? background;
  final GiftOccasion? occasion;

  factory GiftCardActivation.fromJson(Map<String, dynamic> j) =>
      GiftCardActivation(
        amount: (j['amount'] as num).toInt(),
        giftBalance: (j['gift_balance'] as num?)?.toInt() ?? 0,
        expiresAt: DateTime.tryParse(j['expires_at'] as String? ?? ''),
        fromName: j['from_name'] as String? ?? j['sender_name'] as String?,
        message: j['message'] as String?,
        background: j['background'] is Map<String, dynamic>
            ? GiftBackground.fromJson(j['background'] as Map<String, dynamic>)
            : null,
        occasion: j['occasion'] is Map<String, dynamic>
            ? GiftOccasion.fromJson(j['occasion'] as Map<String, dynamic>)
            : null,
      );
}

/// A certificate someone bought for this customer's phone number, not
/// claimed yet (`GET /gift-cards/received`). Claiming puts it on the gift
/// balance (`POST /gift-cards/{id}/claim`).
class ReceivedGift {
  const ReceivedGift({
    required this.id,
    required this.amount,
    this.fromName,
    this.message,
    this.background,
    this.occasion,
    this.recipientName,
  });

  final String id;
  final int amount;
  final String? fromName;
  final String? message;
  final GiftBackground? background;
  final GiftOccasion? occasion;

  /// How the giver addressed them («Асель»), shown on the card.
  final String? recipientName;

  factory ReceivedGift.fromJson(Map<String, dynamic> j) => ReceivedGift(
    id: '${j['id'] ?? j['gift_card_id']}',
    amount: (j['amount'] as num?)?.toInt() ?? 0,
    fromName: j['from_name'] as String? ?? j['sender_name'] as String?,
    message: j['message'] as String?,
    recipientName: j['recipient_name'] as String?,
    background: j['background'] is Map<String, dynamic>
        ? GiftBackground.fromJson(j['background'] as Map<String, dynamic>)
        : null,
    occasion: j['occasion'] is Map<String, dynamic>
        ? GiftOccasion.fromJson(j['occasion'] as Map<String, dynamic>)
        : null,
  );
}

class SentGiftCard {
  const SentGiftCard({
    required this.id,
    required this.amount,
    required this.recipientLabel,
    required this.status,
    required this.createdAt,
    this.sendAt,
  });

  /// UUID on the server.
  final String id;
  final int amount;
  final String recipientLabel;

  /// Delivery to the recipient is scheduled for this moment (`scheduled`).
  final DateTime? sendAt;

  /// `issued` | `scheduled` | `sold` | `activated` | `partially_used` |
  /// `used` | `expired` | `blocked`; the server also sends `active`
  /// (activated) and `depleted` (spent).
  final String status;
  final DateTime createdAt;

  factory SentGiftCard.fromJson(Map<String, dynamic> j) => SentGiftCard(
    id: '${j['id']}',
    amount: (j['amount'] as num).toInt(),
    recipientLabel:
        j['recipient_label'] as String? ??
        _join([j['recipient_name'], _maskPhone(j['recipient_phone'])]),
    status: j['status'] as String? ?? '',
    createdAt:
        DateTime.tryParse(j['created_at'] as String? ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0),
    sendAt: DateTime.tryParse(j['send_at'] as String? ?? '')?.toLocal(),
  );
}

/// Gift-card activation failures, with the Russian UI text from the contract.
enum GiftCardError {
  invalidCode('invalid_code', 'Карта не найдена — проверьте код'),
  alreadyActivated('already_activated', 'Карта уже активирована'),
  notSold('not_sold', 'Карта ещё не активна — обратитесь к продавцу'),
  notYours('not_recipient', 'Этот подарок предназначен другому номеру'),
  expired('expired', 'Срок действия карты истёк'),
  blocked('blocked', 'Карта заблокирована'),
  tooManyAttempts(
    'too_many_attempts',
    'Слишком много попыток, попробуйте через час',
  ),
  unknown('unknown', 'Не удалось активировать карту. Попробуйте ещё раз');

  const GiftCardError(this.code, this.message);

  final String code;
  final String message;

  static GiftCardError fromCode(String? code) {
    // The server's names for the same cases.
    final c = switch (code) {
      'not_found' || 'code_required' => 'invalid_code',
      'already_used' || 'already_claimed' => 'already_activated',
      _ => code,
    };
    return GiftCardError.values.firstWhere(
      (e) => e.code == c,
      orElse: () => GiftCardError.unknown,
    );
  }
}

class GiftCardException implements Exception {
  const GiftCardException(this.error);

  final GiftCardError error;

  @override
  String toString() => 'GiftCardException(${error.code})';
}

/// A gift certificate bought by this customer (`POST /gift-cards/purchase`,
/// `GET /gift-cards/{id}`).
class GiftCardPurchase {
  const GiftCardPurchase({
    required this.id,
    required this.amount,
    required this.status,
    this.paymentUrl,
    this.kaspiPaymentUrl,
    this.code,
    this.shareUrl,
    this.recipientLabel,
  });

  /// UUID on the server.
  final String id;
  final int amount;

  /// `pending_payment` | `sold` | `scheduled` (paid, delivery to the
  /// phone waits for `send_at`) | `activated` | `used` | `expired`.
  final String status;

  /// Page for the chosen `payment_method` (card: the bank's hosted page);
  /// null when already paid.
  final String? paymentUrl;

  /// Older servers: a Kaspi Pay link whatever was chosen. Used only when
  /// Kaspi was chosen — never opened for a card payment.
  final String? kaspiPaymentUrl;

  /// Only after payment and only when the buyer sends it themselves.
  final String? code;

  /// `https://app.yoko-sun.kz/gift/<code>` — opens the app on the
  /// activation sheet with the code filled in.
  final String? shareUrl;

  /// «+7 701 ••• 45 67» when sent to a number by the server.
  final String? recipientLabel;

  bool get paid => status != 'pending_payment';

  factory GiftCardPurchase.fromJson(Map<String, dynamic> j) => GiftCardPurchase(
    id: '${j['gift_card_id'] ?? j['id']}',
    amount: (j['amount'] as num?)?.toInt() ?? 0,
    status: j['status'] as String? ?? 'pending_payment',
    paymentUrl: j['payment_url'] as String?,
    kaspiPaymentUrl: j['kaspi_payment_url'] as String?,
    code: j['code'] as String?,
    shareUrl: j['share_url'] as String?,
    recipientLabel: j['recipient_label'] as String?,
  );
}

/// Card background from `GET /gift-cards/designs`: a two-colour gradient.
class GiftBackground {
  const GiftBackground({
    required this.id,
    required this.label,
    required this.start,
    required this.end,
    this.lightText = true,
  });

  final String id;
  final String label;
  final Color start;
  final Color end;

  /// White text on this background (false → ink).
  final bool lightText;

  factory GiftBackground.fromJson(Map<String, dynamic> j) {
    final colors = (j['colors'] as List<dynamic>? ?? const [])
        .whereType<String>()
        .map(_hex)
        .nonNulls
        .toList();
    // The server sends one `bg_color`: the gradient runs from it to a
    // deeper shade of it.
    final single = j['bg_color'] is String
        ? _hex(j['bg_color'] as String)
        : null;
    if (colors.isEmpty && single != null) {
      colors
        ..add(single)
        ..add(Color.lerp(single, const Color(0xFF000000), 0.25)!);
    }
    final start = colors.isNotEmpty ? colors.first : AppColors.brandOrange;
    final text = j['text'] as String?;
    return GiftBackground(
      id: '${j['id']}',
      label: j['label'] as String? ?? j['label_ru'] as String? ?? '',
      start: start,
      end: colors.length > 1 ? colors[1] : AppColors.brandRed,
      lightText: text != null
          ? text == 'light'
          : start.computeLuminance() < 0.55,
    );
  }

  /// `#RRGGBB` or `#AARRGGBB`; anything else is skipped.
  static Color? _hex(String s) {
    final h = s.replaceFirst('#', '');
    if (h.length != 6 && h.length != 8) return null;
    final v = int.tryParse(h.length == 6 ? 'FF$h' : h, radix: 16);
    return v == null ? null : Color(v);
  }
}

/// Occasion («С днём рождения», «Наурыз», …): a greeting printed on the card
/// and, once the client sends illustrations, a sticker image.
class GiftOccasion {
  const GiftOccasion({
    required this.id,
    required this.title,
    this.greeting,
    this.imageUrl,
  });

  final String id;

  /// Chip label.
  final String title;

  /// Printed on the card; null — nothing printed («Без повода»).
  final String? greeting;

  final String? imageUrl;

  factory GiftOccasion.fromJson(Map<String, dynamic> j) {
    final id = '${j['id']}';
    return GiftOccasion(
      id: id,
      title: j['title'] as String? ?? j['label_ru'] as String? ?? '',
      greeting:
          j['greeting'] as String? ??
          j['greeting_ru'] as String? ??
          _greetings[localId(id)],
      imageUrl: j['image_url'] as String?,
    );
  }

  /// The server's ids carry an `occ_` prefix and a few other names
  /// (`occ_newborn`); the app's — and the sticker files' — are short:
  /// `occ_newborn` → `baby`.
  static String localId(String id) {
    final s = id.startsWith('occ_') ? id.substring(4) : id;
    return const {
          'newborn': 'baby',
          'navruz': 'nauryz',
          'no_reason': 'none',
        }[s] ??
        s;
  }

  /// Printed on the card until the server sends `greeting`.
  static const _greetings = {
    'birthday': 'С днём рождения!',
    'birthday_kk': 'Туған күніңмен!',
    'baby': 'С рождением малыша!',
    'new_year': 'С Новым годом!',
    'nauryz': 'Наурыз құтты болсын!',
    'march8': 'С 8 Марта!',
    'thanks': 'Спасибо!',
  };
}

/// `GET /gift-cards/designs`.
class GiftDesigns {
  const GiftDesigns({required this.backgrounds, required this.occasions});

  final List<GiftBackground> backgrounds;
  final List<GiftOccasion> occasions;

  factory GiftDesigns.fromJson(Map<String, dynamic> j) => GiftDesigns(
    backgrounds: (j['backgrounds'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(GiftBackground.fromJson)
        .toList(),
    occasions: (j['occasions'] as List<dynamic>? ?? const [])
        .whereType<Map<String, dynamic>>()
        .map(GiftOccasion.fromJson)
        .toList(),
  );
}

String _join(List<Object?> parts) => parts
    .whereType<String>()
    .map((p) => p.trim())
    .where((p) => p.isNotEmpty)
    .join(' · ');

/// `+77011234567` → `+7 701 ••• 45 67`.
String? _maskPhone(Object? phone) {
  if (phone is! String) return null;
  final d = phone.replaceAll(RegExp(r'\D'), '');
  if (d.length != 11) return phone.isEmpty ? null : phone;
  return '+${d[0]} ${d.substring(1, 4)} ••• ${d.substring(7, 9)} ${d.substring(9)}';
}
