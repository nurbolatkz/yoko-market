import 'package:flutter/material.dart';

import '../../models/order.dart';
import '../../theme/app_theme.dart';

/// Colour tone of an order status (YO market): in progress → brand, done →
/// green, cancelled → red, waiting for payment → amber.
({Color bg, Color fg, IconData icon}) orderStatusTone(String status) =>
    switch (status) {
      'delivered' => (
        bg: AppColors.successSoft,
        fg: AppColors.success,
        icon: Icons.check_circle_rounded,
      ),
      'cancelled' => (
        bg: AppColors.errorSoft,
        fg: AppColors.error,
        icon: Icons.cancel_rounded,
      ),
      'pending_payment' => (
        bg: AppColors.warnSoft,
        fg: AppColors.warn,
        icon: Icons.schedule_rounded,
      ),
      'shipped' => (
        bg: AppColors.peachSoft,
        fg: AppColors.brandRed,
        icon: Icons.local_shipping_rounded,
      ),
      _ => (
        bg: AppColors.peachSoft,
        fg: AppColors.brandRed,
        icon: Icons.receipt_long_rounded,
      ),
    };

/// Pill with the status label («В доставке»). Text wraps at large sizes.
class OrderStatusBadge extends StatelessWidget {
  const OrderStatusBadge({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final tone = orderStatusTone(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: tone.bg,
        borderRadius: AppRadii.chipBorder,
      ),
      child: Text(
        orderStatusLabel(status),
        style: AppType.footnote.copyWith(
          color: tone.fg,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Where the order is now, as a short vertical timeline:
/// Оформлен → Подтверждён → В доставке → Доставлен.
///
/// Built from the order's `status` only — no estimated dates or extra
/// stages are invented. Not shown for cancelled orders.
class OrderProgress extends StatelessWidget {
  const OrderProgress({super.key, required this.status});

  final String status;

  static const _steps = ['Оформлен', 'Подтверждён', 'В доставке', 'Доставлен'];

  /// Index of the reached step, or null when the order has no timeline.
  static int? reachedStep(String status) => switch (status) {
    'pending_payment' => 0,
    'payment_received' || 'confirmed' => 1,
    'shipped' => 2,
    'delivered' => 3,
    _ => null,
  };

  @override
  Widget build(BuildContext context) {
    final reached = reachedStep(status);
    if (reached == null) return const SizedBox.shrink();
    return Semantics(
      label: 'Этап: ${_steps[reached]}, ${reached + 1} из ${_steps.length}',
      excludeSemantics: true,
      child: Column(
        key: const Key('order-progress'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < _steps.length; i++)
            _Step(
              label: i == 0 && status == 'pending_payment'
                  ? 'Оформлен · ожидает оплаты'
                  : _steps[i],
              done: i < reached,
              current: i == reached,
              last: i == _steps.length - 1,
            ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.label,
    required this.done,
    required this.current,
    required this.last,
  });

  final String label;
  final bool done;
  final bool current;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final active = done || current;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                const SizedBox(height: 2),
                Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: active ? AppColors.brandRed : AppColors.surface,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: active ? AppColors.brandRed : AppColors.border,
                      width: 2,
                    ),
                  ),
                  child: done
                      ? const Icon(
                          Icons.check_rounded,
                          size: 14,
                          color: AppColors.surface,
                        )
                      : null,
                ),
                if (!last)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 2),
                      color: done ? AppColors.brandRed : AppColors.border,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: last ? 0 : AppSpacing.md),
              child: Text(
                label,
                style: AppType.subhead.copyWith(
                  color: active ? AppColors.ink : AppColors.navyMuted,
                  fontWeight: current ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// White rounded section card used on the order screens.
class OrderSection extends StatelessWidget {
  const OrderSection({
    super.key,
    required this.children,
    this.title,
    this.padding = const EdgeInsets.all(AppSpacing.page),
  });

  final String? title;
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: padding,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
    if (title == null) return card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Semantics(
            header: true,
            child: Text(
              title!,
              style: AppType.footnote.copyWith(
                color: AppColors.navyMuted,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        ),
        card,
      ],
    );
  }
}

/// «20 ноября 2026 · 15:00» (local time).
String formatOrderDate(DateTime dt, {bool withTime = true}) {
  const months = [
    'января', 'февраля', 'марта', 'апреля', 'мая', 'июня', //
    'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря',
  ];
  final d = dt.toLocal();
  final date = '${d.day} ${months[d.month - 1]} ${d.year}';
  if (!withTime) return date;
  final t =
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  return '$date · $t';
}
