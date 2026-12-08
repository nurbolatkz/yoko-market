import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/wallet.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../ui/app_illustration.dart';
import '../ui/motion.dart';

/// The certificate as the recipient will see it: chosen background, the
/// occasion's greeting (or its sticker image, once the client sends them),
/// amount, and «Для Асель» when a name is given.
///
/// Changing the design cross-fades with a small settle; the amount rolls.
class GiftCardPreview extends StatelessWidget {
  const GiftCardPreview({
    super.key,
    required this.amount,
    this.background,
    this.occasion,
    this.recipientName,
  });

  final int amount;

  /// Null — the brand gradient.
  final GiftBackground? background;
  final GiftOccasion? occasion;
  final String? recipientName;

  @override
  Widget build(BuildContext context) {
    // Card proportions at normal text; with large text the card grows to
    // fit instead of clipping.
    final large = MediaQuery.textScalerOf(context).scale(10) / 10 > 1.3;
    final bg = background;
    final light = bg?.lightText ?? true;
    final fg = light ? AppColors.surface : AppColors.ink;
    final greeting = occasion?.greeting;
    final name = recipientName?.trim() ?? '';
    final image = occasion?.imageUrl;
    // No sticker from the backend → the bundled one, when the designer's
    // `occasion_<id>.png` is in the build.
    final local = image == null && occasion != null
        ? Illustrations.path(
            Illustrations.occasion(GiftOccasion.localId(occasion!.id)),
          )
        : null;

    final card = AnimatedContainer(
      duration: Motion.reduced(context)
          ? Duration.zero
          : const Duration(milliseconds: 300),
      curve: Curves.easeOut,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: bg == null
            ? AppGradients.brand
            : LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [bg.start, bg.end],
              ),
        borderRadius: AppRadii.cardBorder,
      ),
      child: Stack(
        children: [
          // With large text the amount needs the whole width.
          if (!large || image != null || local != null)
            Positioned(
              right: -8,
              bottom: -12,
              child: local != null
                  ? Image.asset(
                      local,
                      width: 130,
                      height: 130,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    )
                  : image != null
                  ? SizedBox(
                      width: 130,
                      height: 130,
                      child: Image.network(
                        image,
                        fit: BoxFit.contain,
                        errorBuilder: (_, _, _) => const SizedBox.shrink(),
                      ),
                    )
                  : Icon(
                      Icons.card_giftcard_rounded,
                      size: 110,
                      color: fg.withValues(alpha: 0.2),
                    ),
            ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('YO market', style: AppType.headline.copyWith(color: fg)),
              Text(
                'Подарочный сертификат',
                style: AppType.footnote.copyWith(
                  color: fg.withValues(alpha: 0.85),
                ),
              ),
              if (greeting != null) ...[
                const SizedBox(height: AppSpacing.sm),
                _Greeting(text: greeting, color: fg),
              ],
              if (large)
                const SizedBox(height: AppSpacing.section)
              else
                const Spacer(),
              if (name.isNotEmpty)
                Text(
                  'Для $name',
                  key: const Key('gift-preview-name'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.subhead.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: CountUpText(
                  value: amount,
                  format: formatMoney,
                  fromZero: false,
                  duration: const Duration(milliseconds: 300),
                  textKey: const Key('gift-preview-amount'),
                  style: TextStyle(
                    color: fg,
                    fontSize: 36,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    return Semantics(
      label: [
        'Подарочный сертификат YO market на ${formatMoney(amount)}',
        ?greeting,
        if (name.isNotEmpty) 'для $name',
      ].join(', '),
      excludeSemantics: true,
      child: large ? card : AspectRatio(aspectRatio: 1.75, child: card),
    );
  }
}

/// The greeting, slightly tilted like a handwritten sticker; a new one
/// drops in with a small spring.
class _Greeting extends StatelessWidget {
  const _Greeting({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final reduce = Motion.reduced(context);
    return AnimatedSwitcher(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 280),
      switchInCurve: Motion.spring,
      switchOutCurve: Curves.easeIn,
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: ScaleTransition(
          // From 0.8, never from nothing.
          scale: Tween(begin: 0.8, end: 1.0).animate(a),
          alignment: Alignment.centerLeft,
          child: child,
        ),
      ),
      layoutBuilder: (current, previous) => Stack(
        alignment: Alignment.centerLeft,
        children: [...previous, ?current],
      ),
      child: Transform.rotate(
        key: ValueKey(text),
        angle: -3 * math.pi / 180,
        alignment: Alignment.centerLeft,
        child: Text(
          text,
          key: const Key('gift-preview-greeting'),
          maxLines: 2,
          style: AppType.title2.copyWith(
            color: color,
            fontWeight: FontWeight.w800,
            fontStyle: FontStyle.italic,
          ),
        ),
      ),
    );
  }
}
