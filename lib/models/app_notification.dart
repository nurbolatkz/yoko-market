/// One entry of «Уведомления» — `GET /notifications`
/// (waiting-backend-endpoints/notifications.md).
enum AppNotificationType {
  /// Order moved to a new status; [AppNotification.orderId] is set.
  orderStatus,

  /// Monthly cashback credited / cashback level changed.
  cashback,

  /// A gift card was activated or a sent card was used.
  giftCard,

  /// Marketing message (banner, promo code).
  promo,

  other;

  static AppNotificationType parse(String? v) => switch (v) {
    'order_status' => orderStatus,
    'cashback' => cashback,
    'gift_card' => giftCard,
    'promo' => promo,
    _ => other,
  };
}

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.isRead,
    this.orderId,
    this.orderNumber,
    this.orderStatus,
  });

  final String id;
  final AppNotificationType type;
  final String title;
  final String body;
  final DateTime createdAt;
  final bool isRead;

  /// For [AppNotificationType.orderStatus]: which order and its new status
  /// (`confirmed`, `shipped`, `delivered`, `cancelled`, …).
  final String? orderId;
  final String? orderNumber;
  final String? orderStatus;

  AppNotification copyWith({bool? isRead}) => AppNotification(
    id: id,
    type: type,
    title: title,
    body: body,
    createdAt: createdAt,
    isRead: isRead ?? this.isRead,
    orderId: orderId,
    orderNumber: orderNumber,
    orderStatus: orderStatus,
  );

  factory AppNotification.fromJson(Map<String, dynamic> j) {
    final order = j['order'];
    return AppNotification(
      id: '${j['id']}',
      type: AppNotificationType.parse(j['type'] as String?),
      title: j['title'] as String? ?? '',
      body: j['body'] as String? ?? '',
      createdAt:
          DateTime.tryParse(j['created_at'] as String? ?? '')?.toLocal() ??
          DateTime.now(),
      isRead: j['is_read'] as bool? ?? false,
      orderId: order is Map ? order['id'] as String? : null,
      orderNumber: order is Map ? order['order_number'] as String? : null,
      orderStatus: order is Map ? order['status'] as String? : null,
    );
  }
}

class NotificationsPage {
  const NotificationsPage({
    required this.items,
    required this.unreadCount,
    this.nextCursor,
  });

  final List<AppNotification> items;
  final int unreadCount;

  /// Pass back as `cursor` for older items; null = no more.
  final String? nextCursor;

  factory NotificationsPage.fromJson(Map<String, dynamic> j) =>
      NotificationsPage(
        items: [
          for (final e in j['items'] as List<dynamic>? ?? const [])
            if (e is Map<String, dynamic>) AppNotification.fromJson(e),
        ],
        unreadCount: (j['unread_count'] as num?)?.toInt() ?? 0,
        nextCursor: j['next_cursor'] as String?,
      );
}
