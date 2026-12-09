import 'package:flutter/material.dart';

import '../models/checkout_estimate.dart';
import '../services/checkout_api.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/checkout/order_payment_panel.dart';
import '../widgets/push/push_prompt.dart';
import '../widgets/ui/celebration.dart';
import 'orders_screen.dart';

class OrderConfirmationScreen extends StatefulWidget {
  const OrderConfirmationScreen({
    super.key,
    required this.result,
    this.expectedTotal,
    this.paymentMethods = const [],
    this.paymentMethod,
    this.api,
    this.openUrl,
  });

  final PlaceOrderResult result;
  final int? expectedTotal;
  final List<PaymentMethod> paymentMethods;

  /// Code chosen at checkout (`freedompay`, `kaspi`).
  final String? paymentMethod;
  final CheckoutApi? api;
  final UrlOpener? openUrl;

  @override
  State<OrderConfirmationScreen> createState() =>
      _OrderConfirmationScreenState();
}

class _OrderConfirmationScreenState extends State<OrderConfirmationScreen> {
  OrderPayState _pay = OrderPayState.idle;

  bool get _payOnline =>
      widget.result.id.isNotEmpty &&
      widget.paymentMethods.any((m) => m.enabled);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final priceAdjusted =
        widget.expectedTotal != null &&
        widget.result.total > 0 &&
        widget.expectedTotal != widget.result.total;
    final paid = _pay == OrderPayState.paid;
    final title = switch (_pay) {
      OrderPayState.paid => 'Заказ оплачен',
      OrderPayState.cancelled => 'Заказ отменён',
      _ => _payOnline ? 'Заказ создан — осталось оплатить' : 'Заказ оформлен',
    };
    final total = widget.result.total > 0
        ? widget.result.total
        : (widget.expectedTotal ?? 0);

    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: ConfettiBurst(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  key: const Key('confirm-scroll'),
                  padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(
                        child: SuccessCheck(key: Key('confirm-check')),
                      ),
                      if (!_payOnline || paid) const PushAskOnce(),
                      const SizedBox(height: 24),
                      Text(
                        title,
                        key: const Key('confirm-title'),
                        textAlign: TextAlign.center,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: AppColors.ink,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '№ ${widget.result.orderNumber}',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: AppColors.navyMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (_payOnline && _pay == OrderPayState.idle ||
                          _pay == OrderPayState.waiting) ...[
                        const SizedBox(height: 6),
                        Text(
                          'Неоплаченный заказ отменится через 30 минут.',
                          textAlign: TextAlign.center,
                          style: AppType.footnote.copyWith(
                            color: AppColors.navyMuted,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                      ],
                      const SizedBox(height: 20),
                      _AmountCard(
                        total: total,
                        paid: paid,
                        priceAdjusted: priceAdjusted,
                      ),
                      const SizedBox(height: 16),
                      if (_payOnline)
                        OrderPaymentPanel(
                          orderId: widget.result.id,
                          total: total,
                          methods: widget.paymentMethods,
                          initialMethod: widget.paymentMethod,
                          autoStart: true,
                          api: widget.api,
                          openUrl: widget.openUrl,
                          onStateChanged: (s) => setState(() => _pay = s),
                        )
                      else
                        Text(
                          'Менеджер свяжется с вами, подтвердит заказ и '
                          'способ оплаты.',
                          textAlign: TextAlign.center,
                          style: AppType.footnote.copyWith(
                            color: AppColors.navyMuted,
                            fontWeight: FontWeight.w400,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    OutlinedButton(
                      key: const Key('confirm-view-orders'),
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const OrdersScreen()),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text(
                        'Мои заказы',
                        style: TextStyle(fontSize: 16),
                      ),
                    ),
                    // Unpaid: no «later» exit — the order waits in «Мои
                    // заказы» and is cancelled after 30 minutes anyway.
                    if (!_payOnline ||
                        _pay != OrderPayState.idle &&
                            _pay != OrderPayState.waiting) ...[
                      const SizedBox(height: 10),
                      TextButton(
                        key: const Key('confirm-done'),
                        onPressed: () =>
                            Navigator.of(context).popUntil((r) => r.isFirst),
                        child: const Text(
                          'Вернуться в магазин',
                          style: TextStyle(fontSize: 16),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Amount card ────────────────────────────────────────────────────────────────

class _AmountCard extends StatelessWidget {
  const _AmountCard({
    required this.total,
    required this.paid,
    required this.priceAdjusted,
  });
  final int total;
  final bool paid;
  final bool priceAdjusted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.cardBorder,
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (priceAdjusted) ...[
            Row(
              children: [
                const Icon(
                  Icons.info_outline,
                  size: 14,
                  color: AppColors.navyMuted,
                ),
                const SizedBox(width: 6),
                Text(
                  'Сумма уточнена сервером',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: AppColors.navyMuted,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                paid ? 'Оплачено' : 'К оплате',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: AppColors.navyMuted,
                ),
              ),
              Text(
                formatMoney(total),
                key: const Key('confirm-total'),
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
