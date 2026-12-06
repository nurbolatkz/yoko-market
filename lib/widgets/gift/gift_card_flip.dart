import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/wallet.dart';
import '../../theme/app_theme.dart';
import '../ui/motion.dart';
import 'gift_card_preview.dart';

/// «Карта активирована»: the card turns over — from its back with the code
/// to the front the giver designed, stamped «Активирована».
///
/// Plays once when mounted; with reduce motion the front shows at once.
class GiftCardFlip extends StatefulWidget {
  const GiftCardFlip({super.key, required this.activation, required this.code});

  final GiftCardActivation activation;

  /// Printed on the back, e.g. `K7QM-29XT-H4PB`.
  final String code;

  static const duration = Duration(milliseconds: 900);

  @override
  State<GiftCardFlip> createState() => _GiftCardFlipState();
}

class _GiftCardFlipState extends State<GiftCardFlip>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: GiftCardFlip.duration,
  );

  // A short pause so the sheet settles, then the turn.
  late final Animation<double> _turn = CurvedAnimation(
    parent: _c,
    curve: const Interval(0.2, 1, curve: Curves.easeInOutCubic),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status != AnimationStatus.dismissed) return;
    if (Motion.reduced(context)) {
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
    final a = widget.activation;
    final front = Stack(
      children: [
        GiftCardPreview(
          amount: a.amount,
          background: a.background,
          occasion: a.occasion,
        ),
        const Positioned(top: 14, right: 14, child: _Stamp()),
      ],
    );
    return AnimatedBuilder(
      animation: _turn,
      child: front,
      builder: (context, front) {
        final t = _turn.value;
        final angle = math.pi * t;
        final showBack = angle < math.pi / 2;
        // Lifts a little while edge-on, like a card picked up and turned.
        final lift = 1 + 0.05 * math.sin(math.pi * t);
        final m = Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..rotateY(showBack ? angle : angle - math.pi);
        return Transform.scale(
          scale: lift,
          child: Transform(
            transform: m,
            alignment: Alignment.center,
            child: showBack
                ? Stack(
                    children: [
                      // Same size as the front, never seen.
                      Opacity(
                        opacity: 0,
                        child: ExcludeSemantics(child: front),
                      ),
                      Positioned.fill(child: _Back(code: widget.code)),
                    ],
                  )
                : front,
          ),
        );
      },
    );
  }
}

/// The back: dark, a stripe and the code — what was hidden under the
/// scratch layer.
class _Back extends StatelessWidget {
  const _Back({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: DecoratedBox(
        key: const Key('gift-flip-back'),
        decoration: const BoxDecoration(
          color: AppColors.ink,
          borderRadius: AppRadii.cardBorder,
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(height: 28, color: AppColors.navyMuted),
              const Spacer(),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    code,
                    style: AppType.title2.copyWith(
                      color: AppColors.surface,
                      letterSpacing: 2,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Text(
                  'YO market',
                  style: AppType.footnote.copyWith(
                    color: AppColors.surface.withValues(alpha: 0.6),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stamp extends StatelessWidget {
  const _Stamp();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('gift-flip-stamp'),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.successSoft,
        borderRadius: AppRadii.chipBorder,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.check_rounded, size: 14, color: AppColors.success),
          const SizedBox(width: 4),
          Text(
            'Активирована',
            style: AppType.footnote.copyWith(
              color: AppColors.success,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
