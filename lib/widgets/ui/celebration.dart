import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';
import 'motion.dart';

/// «Заказ оформлен»: the success circle draws itself, then the tick, with a
/// success haptic as the tick lands. With reduce motion — drawn at once.
class SuccessCheck extends StatefulWidget {
  const SuccessCheck({super.key, this.size = 88, this.haptic = true});

  final double size;
  final bool haptic;

  @override
  State<SuccessCheck> createState() => _SuccessCheckState();
}

class _SuccessCheckState extends State<SuccessCheck>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 750),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status != AnimationStatus.dismissed) return;
    if (Motion.reduced(context)) {
      _c.value = 1;
      return;
    }
    _c.forward().whenComplete(() {
      if (widget.haptic && mounted) HapticFeedback.mediumImpact();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Готово',
      image: true,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = _c.value;
          // Circle 0–55 %, then a small spring pop while the tick draws.
          final circle = Curves.easeOut.transform((t / 0.55).clamp(0.0, 1.0));
          final tick = Curves.easeOut.transform(
            ((t - 0.45) / 0.55).clamp(0.0, 1.0),
          );
          final pop = t < 0.45
              ? 0.85 + 0.15 * circle
              : 1 + 0.08 * math.sin(math.pi * tick);
          return Transform.scale(
            scale: pop,
            child: CustomPaint(
              size: Size.square(widget.size),
              painter: _CheckPainter(circle: circle, tick: tick),
            ),
          );
        },
      ),
    );
  }
}

class _CheckPainter extends CustomPainter {
  _CheckPainter({required this.circle, required this.tick});

  final double circle;
  final double tick;

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width / 2;
    final c = Offset(r, r);
    canvas.drawCircle(
      c,
      r * circle,
      Paint()..color = AppColors.successSoft.withValues(alpha: circle),
    );
    final ring = Paint()
      ..color = AppColors.success
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.06
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCircle(center: c, radius: r * 0.9),
      -math.pi / 2,
      2 * math.pi * circle,
      false,
      ring,
    );
    if (tick <= 0) return;
    final path = Path()
      ..moveTo(size.width * 0.29, size.height * 0.52)
      ..lineTo(size.width * 0.44, size.height * 0.66)
      ..lineTo(size.width * 0.72, size.height * 0.37);
    final metric = path.computeMetrics().first;
    canvas.drawPath(
      metric.extractPath(0, metric.length * tick),
      ring..strokeWidth = size.width * 0.08,
    );
  }

  @override
  bool shouldRepaint(_CheckPainter old) =>
      old.circle != circle || old.tick != tick;
}

/// One burst of confetti in the brand colours falling over [child]; plays
/// once, never blocks touches, skipped with reduce motion.
class ConfettiBurst extends StatefulWidget {
  const ConfettiBurst({
    super.key,
    required this.child,
    this.pieces = 42,
    this.delay = const Duration(milliseconds: 350),
    this.seed = 7,
  });

  final Widget child;
  final int pieces;

  /// Starts as the success tick finishes drawing.
  final Duration delay;
  final int seed;

  @override
  State<ConfettiBurst> createState() => _ConfettiBurstState();
}

class _ConfettiBurstState extends State<ConfettiBurst>
    with SingleTickerProviderStateMixin {
  static const _fall = 1600;

  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: widget.delay.inMilliseconds + _fall),
  );
  late final List<_Piece> _pieces = _Piece.scatter(widget.pieces, widget.seed);
  bool _play = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status != AnimationStatus.dismissed || _play) return;
    _play = !Motion.reduced(context);
    if (_play) _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_play) return widget.child;
    final start = widget.delay.inMilliseconds / _c.duration!.inMilliseconds;
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: ExcludeSemantics(
              child: AnimatedBuilder(
                animation: _c,
                builder: (context, _) {
                  final t = ((_c.value - start) / (1 - start)).clamp(0.0, 1.0);
                  if (t <= 0 || t >= 1) return const SizedBox.shrink();
                  return CustomPaint(painter: _ConfettiPainter(_pieces, t));
                },
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Piece {
  _Piece(this.x, this.vx, this.vy, this.spin, this.size, this.color);

  /// Start x as a fraction of the width; velocities in widths/heights.
  final double x, vx, vy, spin, size;
  final Color color;

  static const _colors = [
    AppColors.brandRed,
    AppColors.brandOrange,
    AppColors.brandAmber,
    AppColors.brandYellow,
    AppColors.brandMagenta,
  ];

  static List<_Piece> scatter(int n, int seed) {
    final r = math.Random(seed);
    return List.generate(
      n,
      (i) => _Piece(
        0.5 + (r.nextDouble() - 0.5) * 0.3,
        (r.nextDouble() - 0.5) * 1.1,
        0.55 + r.nextDouble() * 0.5,
        (r.nextDouble() - 0.5) * 14,
        5 + r.nextDouble() * 5,
        _colors[i % _colors.length],
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.pieces, this.t);

  final List<_Piece> pieces;
  final double t;

  @override
  void paint(Canvas canvas, Size size) {
    final fade = t > 0.75 ? (1 - t) / 0.25 : 1.0;
    for (final p in pieces) {
      // Shot up and out from the top third, then gravity.
      final x = (p.x + p.vx * t) * size.width;
      final y = size.height * (0.3 - p.vy * 0.6 * t + 1.4 * t * t);
      canvas
        ..save()
        ..translate(x, y)
        ..rotate(p.spin * t);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: p.size,
            height: p.size * 0.55,
          ),
          const Radius.circular(1.5),
        ),
        Paint()..color = p.color.withValues(alpha: fade),
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter old) => old.t != t;
}
