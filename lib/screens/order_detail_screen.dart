import 'package:flutter/material.dart';

import '../models/checkout_estimate.dart';
import '../models/order.dart';
import '../services/checkout_api.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/checkout/order_payment_panel.dart';
import '../widgets/orders/order_widgets.dart';
import '../widgets/ui/brand_button.dart';
import '../widgets/ui/section_card.dart';
import '../widgets/ui/subpage_header.dart';
import 'reorder_screen.dart';

/// Order details (YO market): status with a timeline from the real status,
/// items, payment breakdown, delivery address, and «Повторить заказ» for
/// finished orders. Every number comes from the order as returned by the
/// API — nothing is recalculated except the items subtotal shown before.
class OrderDetailScreen extends StatelessWidget {
  const OrderDetailScreen({super.key, required this.order, this.api});

  final OrderSummary order;

  /// Injected in tests; the real client otherwise.
  final CheckoutApi? api;

  bool get _completed =>
      order.status == 'delivered' || order.status == 'cancelled';

  bool get _awaitingPayment => order.status == 'pending_payment';

  Future<void> _openPayment(BuildContext context) async {
    final checkout = api ?? CheckoutApi();
    List<PaymentMethod> methods = const [];
    try {
      methods = (await checkout.getCheckoutSettings()).paymentMethods;
    } catch (_) {
      // Offline: the sheet says the manager will confirm payment.
    }
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.peachBottom,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Оплата заказа № ${order.orderNumber}',
                style: AppType.headline.copyWith(color: AppColors.ink),
              ),
              const SizedBox(height: AppSpacing.md),
              OrderPaymentPanel(
                key: const Key('order-pay-panel'),
                orderId: order.id,
                total: order.totalAmount,
                methods: methods,
                api: checkout,
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subtotal = order.items.fold<int>(0, (s, i) => s + i.lineTotal);
    final count = order.items.fold<int>(0, (s, i) => s + i.qty);

    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SubpageHeader(title: 'Заказ № ${order.orderNumber}'),
            Expanded(
              child: ListView(
                key: const Key('order-detail-list'),
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                children: [
                  // ── Status ───────────────────────────────────────────
                  SectionCard(
                    children: [
                      Wrap(
                        spacing: AppSpacing.sm,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          OrderStatusBadge(status: order.status),
                          Text(
                            formatOrderDate(order.createdAt),
                            style: AppType.footnote.copyWith(
                              color: AppColors.navyMuted,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                      if (OrderProgress.reachedStep(order.status) != null) ...[
                        const SizedBox(height: AppSpacing.page),
                        OrderProgress(status: order.status),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.section),

                  // ── Items ────────────────────────────────────────────
                  SectionCard(
                    title: 'Товары · $count шт.',
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.page,
                      vertical: 4,
                    ),
                    children: [
                      for (var i = 0; i < order.items.length; i++) ...[
                        if (i > 0)
                          const Divider(height: 1, color: AppColors.border),
                        _ItemRow(item: order.items[i]),
                      ],
                    ],
                  ),
                  const SizedBox(height: AppSpacing.section),

                  // ── Payment ──────────────────────────────────────────
                  SectionCard(
                    title: 'Оплата',
                    children: [
                      _AmountRow(label: 'Товары', value: formatMoney(subtotal)),
                      if (order.promoDiscount > 0)
                        _AmountRow(
                          label: order.promoCodeUsed != null
                              ? 'Промокод ${order.promoCodeUsed}'
                              : 'Промокод',
                          value: '−${formatMoney(order.promoDiscount)}',
                          color: AppColors.success,
                        ),
                      if (order.bonusUsed > 0)
                        _AmountRow(
                          label: 'Оплачено YoCoin',
                          value: '−${formatMoney(order.bonusUsed)}',
                          color: AppColors.success,
                        ),
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Divider(height: 1, color: AppColors.border),
                      ),
                      _AmountRow(
                        key: const Key('order-total'),
                        label: 'Итого',
                        value: formatMoney(order.totalAmount),
                        strong: true,
                      ),
                    ],
                  ),
                  if (order.address.isNotEmpty) ...[
                    const SizedBox(height: AppSpacing.section),

                    // ── Delivery ───────────────────────────────────────
                    SectionCard(
                      title: 'Доставка',
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 32,
                              height: 32,
                              decoration: BoxDecoration(
                                color: AppColors.peachSoft,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: const Icon(
                                Icons.location_on_rounded,
                                size: 19,
                                color: AppColors.brandRed,
                              ),
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.only(top: 5),
                                child: Text(order.address, style: AppType.body),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            // «Оплатить» / «Повторить заказ» pinned above the home indicator.
            if (_awaitingPayment)
              DecoratedBox(
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: SafeArea(
                  top: false,
                  minimum: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                    child: BrandButton(
                      key: const Key('order-pay'),
                      label: 'Оплатить ${formatMoney(order.totalAmount)}',
                      onPressed: () => _openPayment(context),
                    ),
                  ),
                ),
              ),
            if (_completed)
              DecoratedBox(
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  border: Border(top: BorderSide(color: AppColors.border)),
                ),
                child: SafeArea(
                  top: false,
                  minimum: const EdgeInsets.only(bottom: 8),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                    child: BrandButton(
                      key: const Key('order-reorder'),
                      label: 'Повторить заказ',
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ReorderScreen(order: order),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item});
  final OrderItem item;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            item.name,
            style: AppType.subhead.copyWith(color: AppColors.ink),
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpacing.sm,
            runSpacing: 2,
            children: [
              Text(
                '${item.qty} × ${formatMoney(item.unitPrice)}',
                style: AppType.footnote.copyWith(
                  color: AppColors.navyMuted,
                  fontWeight: FontWeight.w400,
                ),
              ),
              Text(
                formatMoney(item.lineTotal),
                style: AppType.subhead.copyWith(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Label on the left, amount on the right; the amount moves under the label
/// when both do not fit (large text).
class _AmountRow extends StatelessWidget {
  const _AmountRow({
    super.key,
    required this.label,
    required this.value,
    this.color = AppColors.ink,
    this.strong = false,
  });

  final String label;
  final String value;
  final Color color;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final labelStyle = strong
        ? AppType.body.copyWith(fontWeight: FontWeight.w700)
        : AppType.subhead.copyWith(color: AppColors.navyMuted);
    final valueStyle = strong
        ? AppType.body.copyWith(fontWeight: FontWeight.w700, color: color)
        : AppType.subhead.copyWith(color: color, fontWeight: FontWeight.w600);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: AppSpacing.sm,
        runSpacing: 2,
        children: [
          Text(label, style: labelStyle),
          Text(value, style: valueStyle),
        ],
      ),
    );
  }
}
