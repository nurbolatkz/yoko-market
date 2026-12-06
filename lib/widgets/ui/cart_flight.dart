import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../product_image.dart';
import 'motion.dart';

/// «Товар летит в корзину»: a small copy of the product photo arcs from the
/// add button to the Cart tab, and the tab's badge bounces when it lands.
///
/// The Cart tab registers [target] on its icon. A flight only starts when
/// that tab bar is on screen (the root route is current) and motion is not
/// reduced; otherwise adding to the cart stays as it was.
abstract final class CartFlight {
  static final target = GlobalKey(debugLabel: 'cart-tab-icon');

  /// Bumps when a flight lands — the Cart badge bounces.
  static final landed = ValueNotifier<int>(0);

  static int _inFlight = 0;

  /// True while a photo is on its way (the badge waits for the landing).
  static bool get inFlight => _inFlight > 0;

  static const duration = Duration(milliseconds: 560);
  static const _size = 48.0;

  static void launch(BuildContext from, {required String imageUrl}) {
    if (Motion.reduced(from)) return;
    final targetContext = target.currentContext;
    if (targetContext == null) return;
    if (!(ModalRoute.of(targetContext)?.isCurrent ?? true)) return;
    final fromBox = from.findRenderObject();
    final toBox = targetContext.findRenderObject();
    if (fromBox is! RenderBox || toBox is! RenderBox) return;
    if (!fromBox.attached || !toBox.attached) return;
    final overlay = Overlay.maybeOf(from, rootOverlay: true);
    if (overlay == null) return;

    final start = fromBox.localToGlobal(fromBox.size.center(Offset.zero));
    final end = toBox.localToGlobal(toBox.size.center(Offset.zero));

    final controller = AnimationController(vsync: overlay, duration: duration);
    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => _Flight(
        animation: controller,
        start: start,
        end: end,
        imageUrl: imageUrl,
      ),
    );
    _inFlight++;
    overlay.insert(entry);
    controller.forward().whenComplete(() {
      entry.remove();
      controller.dispose();
      _inFlight--;
      landed.value++;
    });
  }
}

class _Flight extends AnimatedWidget {
  const _Flight({
    required Animation<double> animation,
    required this.start,
    required this.end,
    required this.imageUrl,
  }) : super(listenable: animation);

  final Offset start;
  final Offset end;
  final String imageUrl;

  @override
  Widget build(BuildContext context) {
    final t = (listenable as Animation<double>).value;
    final p = Curves.easeInOutCubic.transform(t);
    // Quadratic arc that rises above both points before dropping in.
    final control = Offset(
      (start.dx + end.dx) / 2,
      (start.dy < end.dy ? start.dy : end.dy) - 120,
    );
    final pos =
        start * ((1 - p) * (1 - p)) +
        control * (2 * (1 - p) * p) +
        end * (p * p);
    final scale = lerpDouble(1, 0.35, Curves.easeIn.transform(t))!;
    const s = CartFlight._size;
    return Positioned(
      left: pos.dx - s / 2,
      top: pos.dy - s / 2,
      width: s,
      height: s,
      // Never catches taps meant for the page underneath.
      child: IgnorePointer(
        child: Opacity(
          opacity: t > 0.85 ? (1 - t) / 0.15 : 1,
          child: Transform.scale(
            scale: scale,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.brandOrange.withValues(alpha: 0.25),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(9),
                  child: ProductImage(
                    imageUrl: imageUrl,
                    background: AppColors.surface,
                    padding: EdgeInsets.zero,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Bounces its child (1 → 1.25 → 1) when a cart flight lands, or when
/// [count] grows with no flight in the air.
class CartBadgeBounce extends StatefulWidget {
  const CartBadgeBounce({super.key, required this.count, required this.child});

  final int count;
  final Widget child;

  @override
  State<CartBadgeBounce> createState() => _CartBadgeBounceState();
}

class _CartBadgeBounceState extends State<CartBadgeBounce>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
  );

  late final Animation<double> _scale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 1.0,
        end: 1.25,
      ).chain(CurveTween(curve: Curves.easeOut)),
      weight: 35,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.25,
        end: 1.0,
      ).chain(CurveTween(curve: Motion.spring)),
      weight: 65,
    ),
  ]).animate(_c);

  @override
  void initState() {
    super.initState();
    CartFlight.landed.addListener(_bounce);
  }

  @override
  void didUpdateWidget(CartBadgeBounce old) {
    super.didUpdateWidget(old);
    if (widget.count > old.count && !CartFlight.inFlight) _bounce();
  }

  void _bounce() {
    if (!mounted || Motion.reduced(context)) return;
    _c.forward(from: 0);
  }

  @override
  void dispose() {
    CartFlight.landed.removeListener(_bounce);
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ScaleTransition(scale: _scale, child: widget.child);
}
