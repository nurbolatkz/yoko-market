class BranchCity {
  const BranchCity({required this.code, required this.name});
  final String code;
  final String name;

  factory BranchCity.fromJson(Map<String, dynamic> j) => BranchCity(
        code: j['code'] as String,
        name: j['name'] as String,
      );
}

/// A way to pay, from `/settings/delivery` → `payment_methods`.
class PaymentMethod {
  const PaymentMethod({
    required this.code,
    required this.name,
    this.testCard,
    this.enabled = true,
    this.url,
  });
  final String code;
  final String name;
  /// Non-null when backend is in testing mode — shows hint card details to QA.
  final TestCard? testCard;

  /// `false` — listed but switched off on the server: shown greyed out,
  /// cannot be chosen. Missing in older responses → enabled.
  final bool enabled;

  /// Kaspi: the shop's Kaspi Pay link. Null for card.
  final String? url;

  static const card = 'freedompay';
  static const kaspi = 'kaspi';

  /// Paid in the app right after the order (hosted card page).
  bool get isCard => code == card;
  bool get isKaspi => code == kaspi;

  factory PaymentMethod.fromJson(Map<String, dynamic> j) => PaymentMethod(
        code: j['code'] as String? ?? '',
        name: j['name'] as String? ?? '',
        enabled: j['enabled'] as bool? ?? true,
        url: (j['url'] as String?)?.trim().isEmpty ?? true
            ? null
            : (j['url'] as String).trim(),
        testCard: j['test_card'] is Map<String, dynamic>
            ? TestCard.fromJson(j['test_card'] as Map<String, dynamic>)
            : null,
      );
}

class TestCard {
  const TestCard({
    required this.number,
    required this.expiry,
    required this.cvv,
    required this.name,
  });
  final String number;
  final String expiry;
  final String cvv;
  final String name;

  factory TestCard.fromJson(Map<String, dynamic> j) => TestCard(
        number: j['number'] as String? ?? '',
        expiry: j['expiry'] as String? ?? '',
        cvv: j['cvv'] as String? ?? '',
        name: j['name'] as String? ?? '',
      );
}

/// The part of `/settings/delivery` the checkout screen uses.
class CheckoutSettings {
  const CheckoutSettings({
    required this.ordersEnabled,
    this.paymentMethods = const [],
  });

  final bool ordersEnabled;
  final List<PaymentMethod> paymentMethods;

  factory CheckoutSettings.fromJson(Map<String, dynamic> j) => CheckoutSettings(
        ordersEnabled: j['orders_enabled'] as bool? ?? false,
        paymentMethods: [
          for (final e in j['payment_methods'] as List<dynamic>? ?? const [])
            if (e is Map<String, dynamic>) PaymentMethod.fromJson(e),
        ].where((m) => m.code.isNotEmpty && m.name.isNotEmpty).toList(),
      );
}

class EstimateItem {
  const EstimateItem({
    required this.productId,
    required this.name,
    required this.serverPrice,
    required this.qty,
    required this.lineTotal,
  });

  final String productId;
  final String name;
  final int serverPrice;
  final int qty;
  final int lineTotal;

  factory EstimateItem.fromJson(Map<String, dynamic> j) => EstimateItem(
        productId: j['product_id'] as String,
        name: j['name'] as String,
        serverPrice: (j['server_price'] as num).toInt(),
        qty: (j['qty'] as num).toInt(),
        lineTotal: (j['line_total'] as num).toInt(),
      );
}

class EstimateDelivery {
  const EstimateDelivery({
    required this.status,
    required this.fee,
    required this.freeAbove,
    required this.shortfall,
  });

  final String status;
  final int? fee;
  final int freeAbove;
  final int shortfall;

  bool get isFree => status == 'free';

  /// Below the free threshold: a fixed fee set in the admin (1 500 ₸ now),
  /// already inside `order_total`.
  bool get isPaid => status == 'paid' && fee != null;

  /// The server knows what delivery costs — the order can be placed.
  bool get isKnown => isFree || isPaid;

  factory EstimateDelivery.fromJson(Map<String, dynamic> j) => EstimateDelivery(
        status: j['status'] as String,
        fee: (j['fee'] as num?)?.toInt(),
        freeAbove: (j['free_above'] as num).toInt(),
        shortfall: (j['shortfall'] as num).toInt(),
      );
}

// Thrown by CheckoutApi.placeOrder when the server returns 409 — an active
// pending order already exists within the 30-minute TTL window.
class PendingOrderException implements Exception {
  const PendingOrderException({
    required this.orderNumber,
    required this.total,
    this.order,
  });
  final String orderNumber;
  final int total;

  /// The unpaid order itself, when the server sent it (Django answers
  /// `POST /checkout` with 200 and that order) — it can be paid right away.
  final PlaceOrderResult? order;
}

// Thrown when the server recalculates a different total than the client confirmed.
// Carries the updated estimate so the screen can refresh without a second round-trip.
class PriceChangedException implements Exception {
  const PriceChangedException({
    required this.newEstimate,
    required this.confirmedTotal,
  });

  /// Null when the server sent no estimate — request a fresh one.
  final CheckoutEstimate? newEstimate;
  final int confirmedTotal;
}

// Successful response from POST /checkout.
class PlaceOrderResult {
  const PlaceOrderResult({
    required this.id,
    required this.orderNumber,
    required this.total,
    required this.notified,
    this.botUsername,
    this.status = '',
    this.items = const [],
  });

  final String id;

  /// `(product_id, qty)` of the order's lines, as the server stored them.
  final List<(String, int)> items;
  /// `pending_payment` right after checkout.
  final String status;
  final String orderNumber;
  final int total;
  // Whether the Telegram bot successfully delivered the order notification.
  final bool notified;
  final String? botUsername;

  factory PlaceOrderResult.fromJson(Map<String, dynamic> j) => PlaceOrderResult(
        id: j['id'] as String? ?? '',
        orderNumber: '${j['order_number'] ?? ''}',
        // Django sends `total_amount`; the contract says `total`.
        total: ((j['total'] ?? j['total_amount']) as num?)?.toInt() ?? 0,
        status: j['status'] as String? ?? '',
        items: [
          for (final i in j['items'] as List<dynamic>? ?? const [])
            if (i is Map && i['product_id'] != null)
              ('${i['product_id']}', (i['qty'] as num?)?.toInt() ?? 0),
        ],
        notified: j['notified'] as bool? ?? false,
        botUsername: j['bot_username'] as String?,
      );
}

class CheckoutEstimate {
  const CheckoutEstimate({
    required this.items,
    required this.subtotal,
    required this.promoDiscount,
    required this.bonusApplied,
    required this.itemsTotal,
    required this.delivery,
    this.promoError,
    this.orderTotal,
  });

  final List<EstimateItem> items;
  final int subtotal;
  final int promoDiscount;
  final int bonusApplied;
  final int itemsTotal;
  final EstimateDelivery delivery;
  final String? promoError;
  // null when delivery cost is unknown — never substitute 0 or treat itemsTotal
  // as the final charge in that case.
  final int? orderTotal;

  factory CheckoutEstimate.fromJson(Map<String, dynamic> j) => CheckoutEstimate(
        items: (j['items'] as List<dynamic>)
            .map((e) => EstimateItem.fromJson(e as Map<String, dynamic>))
            .toList(),
        subtotal: (j['subtotal'] as num).toInt(),
        promoDiscount: (j['promo_discount'] as num).toInt(),
        bonusApplied: (j['bonus_applied'] as num).toInt(),
        itemsTotal: (j['items_total'] as num).toInt(),
        delivery: EstimateDelivery.fromJson(j['delivery'] as Map<String, dynamic>),
        promoError: j['promo_error'] as String?,
        orderTotal: (j['order_total'] as num?)?.toInt(),
      );
}
