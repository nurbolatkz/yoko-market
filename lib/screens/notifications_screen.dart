import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../models/app_notification.dart';
import '../models/order.dart';
import '../providers/auth_provider.dart';
import '../providers/notifications_provider.dart';
import '../providers/orders_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/skeleton.dart';
import 'order_detail_screen.dart';
import 'orders_screen.dart';
import 'wallet_screen.dart';
import '../widgets/ui/motion.dart';

/// «Уведомления» — order statuses first of all, plus cashback, gift cards
/// and promos. Layout after the Sandyq list the client liked (white cards:
/// icon, bold title, grey text, date), grouped by day, unread marked with a
/// dot. Tapping an order notification opens that order.
///
/// Data: [NotificationsProvider] → `GET /notifications` (mock until the
/// backend has it — waiting-backend-endpoints/notifications.md).
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key, this.now});

  /// Fixed «today» for tests.
  final DateTime? now;

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    final token = await context.read<AuthProvider>().getAccessToken();
    if (!mounted || token == null) return;
    await context.read<NotificationsProvider>().load(token);
  }

  Future<void> _markAll() async {
    final token = await context.read<AuthProvider>().getAccessToken();
    if (!mounted || token == null) return;
    await context.read<NotificationsProvider>().markAllRead(token);
  }

  Future<void> _open(AppNotification n) async {
    final auth = context.read<AuthProvider>();
    final token = await auth.getAccessToken();
    if (!mounted) return;
    if (token != null) {
      context.read<NotificationsProvider>().markRead(token, n);
    }
    switch (n.type) {
      case AppNotificationType.orderStatus:
        await _openOrder(n);
      case AppNotificationType.cashback:
      case AppNotificationType.giftCard:
        if (AppConfig.walletVisible) {
          Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => const WalletScreen()));
        }
      case AppNotificationType.promo:
      case AppNotificationType.other:
        break;
    }
  }

  Future<void> _openOrder(AppNotification n) async {
    final orders = context.read<OrdersProvider>();
    if (orders.orders.isEmpty && !orders.loading) {
      await orders.fetchOrders(context.read<AuthProvider>());
      if (!mounted) return;
    }
    OrderSummary? order;
    for (final o in orders.orders) {
      if (o.id == n.orderId || o.orderNumber == n.orderNumber) order = o;
    }
    final found = order;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => found != null
            ? OrderDetailScreen(order: found)
            : const OrdersScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final np = context.watch<NotificationsProvider>();
    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Header(onMarkAll: np.unreadCount > 0 ? _markAll : null),
            Expanded(child: _body(np)),
          ],
        ),
      ),
    );
  }

  Widget _body(NotificationsProvider np) {
    if (!np.loaded && np.error == null) return const _ListSkeleton();
    if (np.error != null && np.items.isEmpty) {
      return SingleChildScrollView(
        child: EmptyState(
          illustration: Illustrations.stateOffline,
          icon: const Icon(
            Icons.cloud_off_rounded,
            size: 56,
            color: AppColors.brandOrange,
          ),
          headline: 'Не получилось загрузить',
          body: np.error!,
          actionLabel: 'Повторить',
          brandAction: true,
          onAction: _load,
        ),
      );
    }
    if (np.items.isEmpty) {
      return const SingleChildScrollView(
        child: EmptyState(
          illustration: Illustrations.emptyNotifications,
          icon: Icon(
            Icons.notifications_none_rounded,
            size: 56,
            color: AppColors.brandOrange,
          ),
          headline: 'Пока тихо',
          body:
              'Здесь появятся статусы заказов, начисления кэшбэка и '
              'подарочные карты.',
        ),
      );
    }

    final now = widget.now ?? DateTime.now();
    final groups = <String, List<AppNotification>>{};
    for (final n in np.items) {
      groups.putIfAbsent(_dayLabel(n.createdAt, now), () => []).add(n);
    }

    var card = 0;
    return RefreshIndicator(
      color: AppColors.brandOrange,
      onRefresh: _load,
      child: StaggerScope(
        child: ListView(
          key: const Key('notifications-list'),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            for (final e in groups.entries) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 12, 4, 8),
                child: Text(
                  e.key,
                  style: const TextStyle(
                    color: AppColors.navyMuted,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              for (final n in e.value) ...[
                StaggeredEntrance(
                  index: card++,
                  child: _NotificationCard(
                    notification: n,
                    now: now,
                    onTap: () => _open(n),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],
            ],
          ],
        ),
      ),
    );
  }

  static String _dayLabel(DateTime d, DateTime now) {
    final day = DateTime(d.year, d.month, d.day);
    final today = DateTime(now.year, now.month, now.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'Сегодня';
    if (diff == 1) return 'Вчера';
    return '${d.day} ${_months[d.month - 1]}'
        '${d.year == now.year ? '' : ' ${d.year}'}';
  }
}

const _months = [
  'января', 'февраля', 'марта', 'апреля', 'мая', 'июня', //
  'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря',
];

class _Header extends StatelessWidget {
  const _Header({required this.onMarkAll});
  final VoidCallback? onMarkAll;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Назад',
              icon: const Icon(Icons.arrow_back_ios_new_rounded),
              color: AppColors.ink,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            const Expanded(
              child: Text(
                'Уведомления',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.ink,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            if (onMarkAll != null)
              TextButton(
                key: const Key('notifications-read-all'),
                onPressed: onMarkAll,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.brandRed,
                  minimumSize: const Size(48, 44),
                ),
                child: const Text(
                  'Прочитать все',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _NotificationCard extends StatelessWidget {
  const _NotificationCard({
    required this.notification,
    required this.now,
    required this.onTap,
  });

  final AppNotification notification;
  final DateTime now;
  final VoidCallback onTap;

  ({IconData icon, Color color}) get _look {
    final n = notification;
    switch (n.type) {
      case AppNotificationType.orderStatus:
        return switch (n.orderStatus) {
          'delivered' => (icon: Icons.home_rounded, color: AppColors.success),
          'shipped' => (
            icon: Icons.local_shipping_rounded,
            color: AppColors.brandOrange,
          ),
          'cancelled' => (icon: Icons.cancel_rounded, color: AppColors.error),
          'payment_received' => (
            icon: Icons.payments_rounded,
            color: AppColors.brandOrange,
          ),
          _ => (icon: Icons.receipt_long_rounded, color: AppColors.brandOrange),
        };
      case AppNotificationType.cashback:
        return (icon: Icons.toll_rounded, color: AppColors.brandAmber);
      case AppNotificationType.giftCard:
        return (
          icon: Icons.card_giftcard_rounded,
          color: AppColors.brandMagenta,
        );
      case AppNotificationType.promo:
        return (icon: Icons.local_offer_rounded, color: AppColors.brandRed);
      case AppNotificationType.other:
        return (icon: Icons.notifications_rounded, color: AppColors.navyMuted);
    }
  }

  String get _time {
    final d = notification.createdAt;
    final mins = now.difference(d).inMinutes;
    if (mins < 1) return 'только что';
    if (mins < 60) return '$mins мин назад';
    return '${d.hour.toString().padLeft(2, '0')}:'
        '${d.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final n = notification;
    final look = _look;
    final unread = !n.isRead;
    return Semantics(
      button: true,
      label: '${unread ? 'Непрочитанное. ' : ''}${n.title}. ${n.body}',
      excludeSemantics: true,
      child: Material(
        key: Key('notification-${n.id}'),
        color: AppColors.surface,
        borderRadius: AppRadii.cardBorder,
        child: InkWell(
          borderRadius: AppRadii.cardBorder,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: look.color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(look.icon, color: look.color, size: 21),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              n.title,
                              style: TextStyle(
                                color: AppColors.ink,
                                fontSize: 15,
                                fontWeight: unread
                                    ? FontWeight.w800
                                    : FontWeight.w700,
                                height: 1.25,
                              ),
                            ),
                          ),
                          if (unread)
                            Container(
                              key: Key('unread-${n.id}'),
                              width: 9,
                              height: 9,
                              margin: const EdgeInsets.only(left: 8, top: 5),
                              decoration: const BoxDecoration(
                                color: AppColors.brandRed,
                                shape: BoxShape.circle,
                              ),
                            ),
                        ],
                      ),
                      if (n.body.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          n.body,
                          style: const TextStyle(
                            color: AppColors.navyMuted,
                            fontSize: 13.5,
                            height: 1.35,
                          ),
                        ),
                      ],
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: n.orderStatus == null
                                  ? const SizedBox.shrink()
                                  : Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: look.color.withValues(
                                          alpha: 0.12,
                                        ),
                                        borderRadius: AppRadii.chipBorder,
                                      ),
                                      child: Text(
                                        orderStatusLabel(n.orderStatus!),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: look.color,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            _time,
                            style: const TextStyle(
                              color: AppColors.navyMuted,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        for (var i = 0; i < 5; i++) ...[
          const Skeleton(height: 92, radius: AppRadii.card),
          const SizedBox(height: AppSpacing.sm),
        ],
      ],
    );
  }
}
