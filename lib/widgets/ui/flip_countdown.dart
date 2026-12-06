import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import 'motion.dart';

/// «До конца розыгрыша»: days · hours · minutes on dark tiles; a digit
/// that changes flips over (rotateX) like a split-flap board.
///
/// Updates on each minute boundary — no per-second rebuilds. Screen readers
/// hear one summary, not every tick.
class FlipCountdown extends StatefulWidget {
  const FlipCountdown({super.key, required this.until, this.now, this.onDone});

  final DateTime until;

  /// Clock (tests).
  final DateTime Function()? now;

  /// Called once when the time runs out.
  final VoidCallback? onDone;

  @override
  State<FlipCountdown> createState() => _FlipCountdownState();
}

class _FlipCountdownState extends State<FlipCountdown> {
  Timer? _timer;
  late Duration _left = _remaining();

  DateTime get _now => (widget.now ?? DateTime.now)();

  Duration _remaining() {
    final d = widget.until.difference(_now);
    return d.isNegative ? Duration.zero : d;
  }

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  @override
  void didUpdateWidget(FlipCountdown old) {
    super.didUpdateWidget(old);
    if (old.until != widget.until) _tick();
  }

  void _schedule() {
    _timer?.cancel();
    if (_left == Duration.zero) return;
    // Wake at the next minute boundary of the remaining time.
    final s = _left.inSeconds % 60;
    final ms = _left.inMilliseconds % 1000;
    final wait = Duration(seconds: s, milliseconds: ms);
    _timer = Timer(
      wait == Duration.zero ? const Duration(minutes: 1) : wait,
      _tick,
    );
  }

  void _tick() {
    if (!mounted) return;
    setState(() => _left = _remaining());
    if (_left == Duration.zero) {
      widget.onDone?.call();
    }
    _schedule();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Round up: «0 минут» only when it is really over.
    final totalMin = (_left.inSeconds + 59) ~/ 60;
    final days = totalMin ~/ (24 * 60);
    final hours = totalMin ~/ 60 % 24;
    final minutes = totalMin % 60;
    final label = [
      '$days ${pluralRu(days, 'день', 'дня', 'дней')}',
      '$hours ${pluralRu(hours, 'час', 'часа', 'часов')}',
      '$minutes ${pluralRu(minutes, 'минута', 'минуты', 'минут')}',
    ].join(' ');
    return Semantics(
      label: 'Осталось $label',
      excludeSemantics: true,
      child: Wrap(
        spacing: AppSpacing.md,
        runSpacing: AppSpacing.sm,
        children: [
          _Group(
            key: const Key('countdown-days'),
            value: days,
            caption: pluralRu(days, 'день', 'дня', 'дней'),
          ),
          _Group(
            key: const Key('countdown-hours'),
            value: hours,
            caption: pluralRu(hours, 'час', 'часа', 'часов'),
          ),
          _Group(
            key: const Key('countdown-minutes'),
            value: minutes,
            caption: 'мин',
          ),
        ],
      ),
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({super.key, required this.value, required this.caption});

  final int value;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final digits = value.toString().padLeft(2, '0');
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < digits.length; i++) ...[
              if (i > 0) const SizedBox(width: 3),
              // Keyed by position from the right, so «10» → «9» flips the
              // units and drops the tens cleanly.
              FlipDigit(key: ValueKey(digits.length - i), digit: digits[i]),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Text(
          caption,
          style: AppType.footnote.copyWith(
            color: AppColors.navyMuted,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }
}

/// One split-flap digit: the old one folds away from the top, the new one
/// falls into place. With reduce motion — a plain swap.
class FlipDigit extends StatefulWidget {
  const FlipDigit({super.key, required this.digit});

  final String digit;

  @override
  State<FlipDigit> createState() => _FlipDigitState();
}

class _FlipDigitState extends State<FlipDigit>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 360),
    value: 1,
  );
  String? _prev;

  @override
  void didUpdateWidget(FlipDigit old) {
    super.didUpdateWidget(old);
    if (old.digit != widget.digit && !Motion.reduced(context)) {
      _prev = old.digit;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _tile(String d) {
    final h = MediaQuery.textScalerOf(context).scale(44).clamp(44.0, 72.0);
    return Container(
      width: h * 0.75,
      height: h,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.ink,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text(
            d,
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              color: AppColors.surface,
              fontSize: h * 0.5,
              fontWeight: FontWeight.w800,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
          // The split-flap hinge.
          Container(
            height: 1,
            color: AppColors.navyMuted.withValues(alpha: 0.6),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = KeyedSubtree(
      key: const Key('flip-digit-current'),
      child: _tile(widget.digit),
    );
    return AnimatedBuilder(
      animation: _c,
      child: current,
      builder: (context, current) {
        final prev = _prev;
        if (!_c.isAnimating || prev == null) return current!;
        final t = Curves.easeInOut.transform(_c.value);
        // First half: old digit folds to edge-on; second: new one lands.
        final first = t < 0.5;
        final angle = first ? t * math.pi : (t - 1) * math.pi;
        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.004)
            ..rotateX(angle),
          child: first ? ExcludeSemantics(child: _tile(prev)) : current,
        );
      },
    );
  }
}
