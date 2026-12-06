import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Shared motion for YO market (see the «Анимации YO market» plan):
/// feedback on the first touch, springs instead of linear curves, only
/// scale / offset / opacity, 150–350 ms, and nothing but a plain cut when
/// the system asks to reduce motion.
abstract final class Motion {
  static const press = Duration(milliseconds: 90);
  static const release = Duration(milliseconds: 280);

  /// Springy settle used on release and for pops.
  static const spring = Curves.easeOutBack;

  static bool reduced(BuildContext context) =>
      MediaQuery.maybeDisableAnimationsOf(context) ?? false;
}

/// Shrinks [child] while a finger is down and springs it back on release.
///
/// Listens to raw pointers, so it never competes with the child's own
/// InkWell / GestureDetector — wrap buttons and cards that already handle
/// taps. Pass [enabled] false for disabled controls.
class PressFeedback extends StatefulWidget {
  const PressFeedback({
    super.key,
    required this.child,
    this.scale = 0.97,
    this.enabled = true,
  });

  final Widget child;
  final double scale;
  final bool enabled;

  @override
  State<PressFeedback> createState() => _PressFeedbackState();
}

class _PressFeedbackState extends State<PressFeedback> {
  bool _down = false;

  void _set(bool v) {
    if (_down != v && mounted) setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.enabled && !Motion.reduced(context);
    return Listener(
      onPointerDown: active ? (_) => _set(true) : null,
      onPointerUp: (_) => _set(false),
      onPointerCancel: (_) => _set(false),
      child: AnimatedScale(
        scale: _down && active ? widget.scale : 1,
        duration: _down ? Motion.press : Motion.release,
        curve: _down ? Curves.easeOut : Motion.spring,
        child: widget.child,
      ),
    );
  }
}

/// Heart icon that pops (1 → 1.3 → 1) with six brand sparks when it turns
/// on. Turning off is a plain swap — no celebration for removing.
class FavoriteHeart extends StatefulWidget {
  const FavoriteHeart({
    super.key,
    required this.isFavorite,
    this.size = 22,
    this.offColor = AppColors.ink,
  });

  final bool isFavorite;
  final double size;
  final Color offColor;

  @override
  State<FavoriteHeart> createState() => _FavoriteHeartState();
}

class _FavoriteHeartState extends State<FavoriteHeart>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );

  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 1.3,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 35,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.3,
        end: 1.0,
      ).chain(CurveTween(curve: Motion.spring)),
      weight: 65,
    ),
  ]).animate(_c);

  @override
  void didUpdateWidget(FavoriteHeart old) {
    super.didUpdateWidget(old);
    if (widget.isFavorite && !old.isFavorite && !Motion.reduced(context)) {
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final icon = Icon(
      widget.isFavorite
          ? Icons.favorite_rounded
          : Icons.favorite_border_rounded,
      size: s,
      color: widget.isFavorite ? AppColors.brandRed : widget.offColor,
    );
    return SizedBox(
      width: s,
      height: s,
      child: AnimatedBuilder(
        animation: _c,
        child: icon,
        builder: (context, child) {
          final t = _c.value;
          final sparks = _c.isAnimating && t < 0.9;
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              if (sparks)
                for (var i = 0; i < 6; i++)
                  _Spark(angle: i * math.pi / 3, t: t, reach: s * 0.95),
              Transform.scale(scale: _scale.value, child: child),
            ],
          );
        },
      ),
    );
  }
}

class _Spark extends StatelessWidget {
  const _Spark({required this.angle, required this.t, required this.reach});

  final double angle;
  final double t;
  final double reach;

  @override
  Widget build(BuildContext context) {
    final k = Curves.easeOut.transform(t);
    final d = reach * (0.35 + 0.65 * k);
    return Transform.translate(
      offset: Offset(math.cos(angle) * d, math.sin(angle) * d),
      child: Opacity(
        opacity: (1 - k).clamp(0.0, 1.0),
        child: Container(
          width: 5,
          height: 5,
          decoration: BoxDecoration(
            color: angle.round().isEven
                ? AppColors.brandOrange
                : AppColors.brandAmber,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

/// A number that counts to [value] — from 0 the first time when [fromZero],
/// and from the previous value on every change.
class CountUpText extends StatefulWidget {
  const CountUpText({
    super.key,
    required this.value,
    required this.format,
    this.style,
    this.fromZero = true,
    this.duration = const Duration(milliseconds: 650),
    this.textAlign,
    this.textKey,
    this.maxLines,
    this.from,
  });

  /// Start of the first count (e.g. the balance before a top-up);
  /// overrides [fromZero].
  final int? from;

  final int? maxLines;

  /// Key on the inner [Text] (tests read the shown value through it).
  final Key? textKey;
  final int value;
  final String Function(int) format;
  final TextStyle? style;
  final bool fromZero;
  final Duration duration;
  final TextAlign? textAlign;

  @override
  State<CountUpText> createState() => _CountUpTextState();
}

class _CountUpTextState extends State<CountUpText> {
  late int _from = widget.from ?? (widget.fromZero ? 0 : widget.value);

  @override
  void didUpdateWidget(CountUpText old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value) _from = old.value;
  }

  @override
  Widget build(BuildContext context) {
    final reduce = Motion.reduced(context);
    return Semantics(
      // Screen readers get the final value, not every frame.
      label: widget.format(widget.value),
      excludeSemantics: true,
      child: TweenAnimationBuilder<double>(
        key: ValueKey(widget.value),
        tween: Tween(
          begin: reduce ? widget.value.toDouble() : _from.toDouble(),
          end: widget.value.toDouble(),
        ),
        duration: reduce ? Duration.zero : widget.duration,
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => Text(
          widget.format(v.round()),
          key: widget.textKey,
          maxLines: widget.maxLines,
          style: widget.style,
          textAlign: widget.textAlign,
        ),
      ),
    );
  }
}

/// Marks the moment content replaced its skeleton. [StaggeredEntrance]
/// children mounted in the first 600 ms fade in one after another; items
/// scrolled into view later appear at once (no re-animation on scroll).
class StaggerScope extends StatefulWidget {
  const StaggerScope({super.key, required this.child});

  final Widget child;

  @override
  State<StaggerScope> createState() => _StaggerScopeState();
}

class _StaggerScopeState extends State<StaggerScope> {
  final _start = DateTime.now();

  @override
  Widget build(BuildContext context) =>
      _StaggerStart(start: _start, child: widget.child);
}

class _StaggerStart extends InheritedWidget {
  const _StaggerStart({required this.start, required super.child});

  final DateTime start;

  @override
  bool updateShouldNotify(_StaggerStart old) => old.start != start;
}

/// Fades [child] in and lifts it 8 pt, [index] × 30 ms after its
/// [StaggerScope] appeared. Only scale-free opacity and offset — cheap.
class StaggeredEntrance extends StatefulWidget {
  const StaggeredEntrance({
    super.key,
    required this.index,
    required this.child,
  });

  final int index;
  final Widget child;

  @override
  State<StaggeredEntrance> createState() => _StaggeredEntranceState();
}

class _StaggeredEntranceState extends State<StaggeredEntrance>
    with SingleTickerProviderStateMixin {
  static const _window = Duration(milliseconds: 600);
  static const _step = 30;
  static const _length = 220;

  AnimationController? _c;
  Animation<double>? _a;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c != null) return;
    final scope = context
        .dependOnInheritedWidgetOfExactType<_StaggerStart>()
        ?.start;
    final fresh = scope == null || DateTime.now().difference(scope) < _window;
    if (!fresh || Motion.reduced(context)) return;
    final delay = _step * widget.index.clamp(0, 8);
    final c = AnimationController(
      vsync: this,
      duration: Duration(milliseconds: delay + _length),
    );
    _c = c;
    _a = CurvedAnimation(
      parent: c,
      // The delay is the empty start of the interval — no Timer to cancel.
      curve: Interval(delay / (delay + _length), 1, curve: Curves.easeOut),
    );
    c.forward();
  }

  @override
  void dispose() {
    _c?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = _a;
    if (a == null) return widget.child;
    return FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(
          begin: const Offset(0, 0.04),
          end: Offset.zero,
        ).animate(a),
        child: widget.child,
      ),
    );
  }
}

/// A small number that rolls: up when it grows, down when it shrinks
/// (cart quantities). Only the current value carries [textKey], so tests and
/// screen readers always see one number.
class RollingNumber extends StatefulWidget {
  const RollingNumber({
    super.key,
    required this.value,
    required this.style,
    this.textKey,
    this.semanticsLabel,
    this.textAlign = TextAlign.center,
  });

  final int value;
  final TextStyle style;
  final Key? textKey;
  final String? semanticsLabel;
  final TextAlign textAlign;

  @override
  State<RollingNumber> createState() => _RollingNumberState();
}

class _RollingNumberState extends State<RollingNumber>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
    value: 1,
  );
  int? _prev;
  double _dir = 1;

  @override
  void didUpdateWidget(RollingNumber old) {
    super.didUpdateWidget(old);
    if (old.value != widget.value && !Motion.reduced(context)) {
      _prev = old.value;
      _dir = widget.value > old.value ? 1 : -1;
      _c.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = Text(
      '${widget.value}',
      key: widget.textKey,
      textAlign: widget.textAlign,
      semanticsLabel: widget.semanticsLabel,
      style: widget.style,
    );
    return ClipRect(
      child: AnimatedBuilder(
        animation: _c,
        child: current,
        builder: (context, child) {
          final prev = _prev;
          if (!_c.isAnimating || prev == null) return child!;
          final t = Curves.easeOutCubic.transform(_c.value);
          return Stack(
            alignment: Alignment.center,
            children: [
              FractionalTranslation(
                // New value comes from below when growing, from above when
                // shrinking.
                translation: Offset(0, _dir * (1 - t)),
                child: child,
              ),
              FractionalTranslation(
                translation: Offset(0, -_dir * t),
                child: ExcludeSemantics(
                  child: Opacity(
                    opacity: 1 - t,
                    child: Text(
                      '$prev',
                      textAlign: widget.textAlign,
                      style: widget.style,
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
