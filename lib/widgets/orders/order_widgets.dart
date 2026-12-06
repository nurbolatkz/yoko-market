import 'dart:math' as math;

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
class OrderProgress extends StatefulWidget {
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
  State<OrderProgress> createState() => _OrderProgressState();
}

/// The red line draws from the first step down to the reached one (250 ms a
/// step), then the current dot pulses twice. Reduce motion: drawn at once.
class _OrderProgressState extends State<OrderProgress>
    with SingleTickerProviderStateMixin {
  static const _perStep = 250;
  static const _pulse = 900;

  late final int _reached = OrderProgress.reachedStep(widget.status) ?? 0;
  late final int _draw = _perStep * _reached;
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: _draw + _pulse),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status != AnimationStatus.dismissed) return;
    if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reached = OrderProgress.reachedStep(widget.status);
    if (reached == null) return const SizedBox.shrink();
    const steps = OrderProgress._steps;
    final total = _draw + _pulse;
    return Semantics(
      label: 'Этап: ${steps[reached]}, ${reached + 1} из ${steps.length}',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final ms = _c.value * total;
          // Progress in steps: 0 … reached.
          final p = _draw == 0
              ? reached.toDouble()
              : Curves.easeInOut.transform((ms / _draw).clamp(0.0, 1.0)) *
                    reached;
          final pulse = ms <= _draw || _c.value >= 1
              ? 0.0
              : ((ms - _draw) / _pulse * 2) % 1;
          return Column(
            key: const Key('order-progress'),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < steps.length; i++)
                _Step(
                  index: i,
                  pop: (p - i).clamp(0.0, 1.0),
                  label: i == 0 && widget.status == 'pending_payment'
                      ? 'Оформлен · ожидает оплаты'
                      : steps[i],
                  done: i < reached,
                  current: i == reached,
                  last: i == steps.length - 1,
                  lit: p >= i - 0.001 && i <= reached,
                  lineFill: i < reached ? (p - i).clamp(0.0, 1.0) : 0,
                  pulse: i == reached ? pulse : 0,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.index,
    required this.pop,
    required this.label,
    required this.done,
    required this.current,
    required this.last,
    required this.lit,
    required this.lineFill,
    required this.pulse,
  });

  final int index;

  /// 0…1 since the line reached this dot — drives a small pop.
  final double pop;
  final String label;
  final bool done;
  final bool current;
  final bool last;

  /// The line has reached this dot.
  final bool lit;

  /// How much of the line below is red (0…1).
  final double lineFill;

  /// 0…1 ring around the current dot; 0 = none.
  final double pulse;

  @override
  Widget build(BuildContext context) {
    final active = done || current;
    final on = active && lit;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 24,
            child: Column(
              children: [
                const SizedBox(height: 2),
                SizedBox(
                  width: 20,
                  height: 20,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.center,
                    children: [
                      if (pulse > 0)
                        Transform.scale(
                          scale: 1 + pulse,
                          child: Container(
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.brandRed.withValues(
                                  alpha: (1 - pulse) * 0.6,
                                ),
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      Transform.scale(
                        // Pops 1 → 1.2 → 1 as the line arrives.
                        scale: on && pop < 0.4
                            ? 1 + 0.2 * math.sin(math.pi * pop / 0.4)
                            : 1,
                        child: Container(
                          key: ValueKey('order-dot-$index'),
                          decoration: BoxDecoration(
                            color: on ? AppColors.brandRed : AppColors.surface,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: on ? AppColors.brandRed : AppColors.border,
                              width: 2,
                            ),
                          ),
                          child: done && on
                              ? const Icon(
                                  Icons.check_rounded,
                                  size: 14,
                                  color: AppColors.surface,
                                )
                              : null,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!last)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: CustomPaint(
                        painter: _LinePainter(lineFill),
                        child: const SizedBox(width: 2),
                      ),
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

/// Grey track with the red part drawn [fill] (0…1) from the top.
class _LinePainter extends CustomPainter {
  _LinePainter(this.fill);

  final double fill;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppColors.border);
    if (fill <= 0) return;
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height * fill),
      Paint()..color = AppColors.brandRed,
    );
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.fill != fill;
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
