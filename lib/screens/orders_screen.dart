import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/order.dart';
import '../providers/auth_provider.dart';
import '../providers/orders_provider.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/orders/order_widgets.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/skeleton.dart';
import '../widgets/ui/subpage_header.dart';
import 'order_detail_screen.dart';
import 'reorder_screen.dart';
import '../widgets/ui/motion.dart';

/// «Мои заказы» (YO market): white order cards on the warm page — number,
/// status, date, what was bought, total, and «Повторить» for finished
/// orders. Data and actions are unchanged (`OrdersProvider`).
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  void _load() {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    context.read<OrdersProvider>().fetchOrders(auth);
  }

  @override
  Widget build(BuildContext context) {
    final prov = context.watch<OrdersProvider>();
    final auth = context.watch<AuthProvider>();

    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SubpageHeader(title: 'Мои заказы'),
            Expanded(child: _body(context, prov, auth)),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, OrdersProvider prov, AuthProvider auth) {
    if (!auth.isAuthenticated) {
      return const SingleChildScrollView(
        child: EmptyState(
          illustration: Illustrations.stateSignIn,
          icon: Icon(
            Icons.lock_outline_rounded,
            size: 56,
            color: AppColors.brandOrange,
          ),
          headline: 'Войдите в аккаунт',
          body: 'Войдите, чтобы видеть заказы и их статусы.',
        ),
      );
    }

    if (prov.loading) return const _ListSkeleton();

    if (prov.error != null) {
      return SingleChildScrollView(
        child: EmptyState(
          key: const Key('orders-error'),
          illustration: Illustrations.stateOffline,
          icon: const Icon(
            Icons.cloud_off_rounded,
            size: 56,
            color: AppColors.brandOrange,
          ),
          headline: prov.error == 'auth'
              ? 'Сессия истекла'
              : 'Не получилось загрузить',
          body: prov.error == 'auth'
              ? 'Войдите снова, чтобы увидеть заказы.'
              : prov.error!,
          actionLabel: 'Повторить',
          brandAction: true,
          onAction: _load,
        ),
      );
    }

    if (prov.orders.isEmpty) {
      return SingleChildScrollView(
        child: EmptyState(
          illustration: Illustrations.emptyOrders,
          icon: const Icon(
            Icons.receipt_long_outlined,
            size: 56,
            color: AppColors.brandOrange,
          ),
          headline: 'Первая покупка впереди',
          body:
              'Здесь появятся ваши заказы, статусы доставки и возможность '
              'повторить покупку.',
          actionLabel: 'Открыть каталог',
          brandAction: true,
          onAction: () => Navigator.pop(context),
        ),
      );
    }

    return RefreshIndicator(
      color: AppColors.brandOrange,
      onRefresh: () => context.read<OrdersProvider>().fetchOrders(
        context.read<AuthProvider>(),
      ),
      child: StaggerScope(
        child: ListView.separated(
          key: const Key('orders-list'),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          itemCount: prov.orders.length,
          separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
          itemBuilder: (context, i) {
            final order = prov.orders[i];
            final isCompleted =
                order.status == 'delivered' || order.status == 'cancelled';
            return StaggeredEntrance(
              index: i,
              child: OrderCard(
                key: Key('order-${order.id}'),
                order: order,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => OrderDetailScreen(order: order),
                  ),
                ),
                onReorder: isCompleted
                    ? () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ReorderScreen(order: order),
                        ),
                      )
                    : null,
              ),
            );
          },
        ),
      ),
    );
  }
}

/// One order in the list. The whole card opens the order; «Повторить» is a
/// separate 44 pt button for delivered / cancelled orders.
class OrderCard extends StatelessWidget {
  const OrderCard({
    super.key,
    required this.order,
    required this.onTap,
    this.onReorder,
  });

  final OrderSummary order;
  final VoidCallback onTap;
  final VoidCallback? onReorder;

  @override
  Widget build(BuildContext context) {
    final count = order.items.fold<int>(0, (s, i) => s + i.qty);
    final countText = '$count ${pluralRu(count, 'товар', 'товара', 'товаров')}';
    final names = order.items.map((i) => i.name).toList();
    final preview = names.isEmpty
        ? null
        : names.length == 1
        ? names.first
        : '${names.first} и ещё ${names.length - 1}';

    return Material(
      color: AppColors.surface,
      borderRadius: AppRadii.cardBorder,
      child: InkWell(
        borderRadius: AppRadii.cardBorder,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                button: true,
                label:
                    'Заказ ${order.orderNumber}, ${order.statusLabel}, '
                    '${formatOrderDate(order.createdAt, withTime: false)}, '
                    '$countText, ${formatMoney(order.totalAmount)}',
                excludeSemantics: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Number and status; the badge moves under the number
                    // when they do not fit side by side.
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(
                          'Заказ № ${order.orderNumber}',
                          style: AppType.body.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        OrderStatusBadge(status: order.status),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatOrderDate(order.createdAt),
                      style: AppType.footnote.copyWith(
                        color: AppColors.navyMuted,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                    if (preview != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        preview,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.subhead.copyWith(
                          color: AppColors.navyMuted,
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: AppSpacing.sm,
                      runSpacing: 4,
                      children: [
                        Text(
                          countText,
                          style: AppType.subhead.copyWith(
                            color: AppColors.navyMuted,
                          ),
                        ),
                        Text(
                          formatMoney(order.totalAmount),
                          style: AppType.body.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              if (onReorder != null) ...[
                const SizedBox(height: 10),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    key: Key('reorder-${order.id}'),
                    onPressed: onReorder,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.brandRed,
                      minimumSize: const Size(
                        AppSpacing.minTouch,
                        AppSpacing.minTouch,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                    ),
                    icon: const Icon(Icons.replay_rounded, size: 18),
                    label: Text(
                      'Повторить заказ',
                      style: AppType.subhead.copyWith(
                        color: AppColors.brandRed,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ],
            ],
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
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      physics: const NeverScrollableScrollPhysics(),
      itemCount: 4,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (_, _) => const Skeleton(height: 128, radius: AppRadii.card),
    );
  }
}
