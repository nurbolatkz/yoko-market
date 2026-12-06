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
        fromName: j['from_name'] as String?,
        message: j['message'] as String?,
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

  final int id;
  final int amount;
  final String recipientLabel;

  /// Delivery to the recipient is scheduled for this moment (`scheduled`).
  final DateTime? sendAt;

  /// `issued` | `scheduled` | `sold` | `activated` | `partially_used` |
  /// `used` | `expired` | `blocked`.
  final String status;
  final DateTime createdAt;

  factory SentGiftCard.fromJson(Map<String, dynamic> j) => SentGiftCard(
    id: (j['id'] as num).toInt(),
    amount: (j['amount'] as num).toInt(),
    recipientLabel: j['recipient_label'] as String? ?? '',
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

  static GiftCardError fromCode(String? code) => GiftCardError.values
      .firstWhere((e) => e.code == code, orElse: () => GiftCardError.unknown);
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
    this.code,
    this.shareUrl,
    this.recipientLabel,
  });

  final int id;
  final int amount;

  /// `pending_payment` | `sold` | `scheduled` (paid, delivery to the
  /// phone waits for `send_at`) | `activated` | `used` | `expired`.
  final String status;

  /// Kaspi page to pay on; null when already paid.
  final String? paymentUrl;

  /// Only after payment and only when the buyer sends it themselves.
  final String? code;

  /// `https://app.yoko-sun.kz/gift/<code>` — opens the app on the
  /// activation sheet with the code filled in.
  final String? shareUrl;

  /// «+7 701 ••• 45 67» when sent to a number by the server.
  final String? recipientLabel;

  bool get paid => status != 'pending_payment';

  factory GiftCardPurchase.fromJson(Map<String, dynamic> j) => GiftCardPurchase(
    id: (j['gift_card_id'] as num? ?? j['id'] as num).toInt(),
    amount: (j['amount'] as num?)?.toInt() ?? 0,
    status: j['status'] as String? ?? 'pending_payment',
    paymentUrl: j['payment_url'] as String?,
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
    return GiftBackground(
      id: j['id'] as String,
      label: j['label'] as String? ?? '',
      start: colors.isNotEmpty ? colors.first : AppColors.brandOrange,
      end: colors.length > 1 ? colors[1] : AppColors.brandRed,
      lightText: (j['text'] as String? ?? 'light') == 'light',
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

  factory GiftOccasion.fromJson(Map<String, dynamic> j) => GiftOccasion(
    id: j['id'] as String,
    title: j['title'] as String? ?? '',
    greeting: j['greeting'] as String?,
    imageUrl: j['image_url'] as String?,
  );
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
