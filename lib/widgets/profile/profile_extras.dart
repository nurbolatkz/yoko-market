import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../ui/pressable_scale.dart';

/// «Пригласите друга»: soft peach card with the gift, a secondary
/// description (the real bonus from the loyalty rules) and a chevron. The
/// whole card is the tap target.
class InviteBanner extends StatelessWidget {
  const InviteBanner({super.key, required this.subtitle, required this.onTap});

  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      semanticLabel: 'Пригласите друга. $subtitle',
      child: Container(
        key: const Key('profile-invite'),
        constraints: const BoxConstraints(minHeight: AppSpacing.minTouch),
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
        decoration: const BoxDecoration(
          color: AppColors.peachSoft,
          borderRadius: AppRadii.cardBorder,
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(
                gradient: AppGradients.brand,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.redeem_rounded,
                color: AppColors.brandYellow,
                size: 24,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Пригласите друга',
                    style: AppType.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AppType.subhead.copyWith(color: AppColors.navyMuted),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded, color: AppColors.navyMuted),
          ],
        ),
      ),
    );
  }
}

/// «Мои заказы» and «Уведомления» as two balanced white cards; stacked
/// when the pair does not fit (narrow phones, large text).
class ProfileQuickTiles extends StatelessWidget {
  const ProfileQuickTiles({super.key, required this.tiles});

  final List<ProfileQuickTile> tiles;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final scaler = MediaQuery.textScalerOf(context);
        final half = (c.maxWidth - AppSpacing.md) / 2;
        // Side by side only when the longest word of every label fits next
        // to the icon — never «Уведомлени|я».
        var longest = 0.0;
        for (final t in tiles) {
          for (final word in t.label.split(' ')) {
            final tp = TextPainter(
              text: TextSpan(
                text: word,
                style: DefaultTextStyle.of(context).style
                    .merge(ProfileQuickTile.labelStyle),
              ),
              textScaler: scaler,
              textDirection: Directionality.of(context),
            )..layout();
            if (tp.width > longest) longest = tp.width;
            tp.dispose();
          }
        }
        // padding 2×10 + icon 32 + gap 10 (the badge overhang stays in the gap).
        final stacked = half < longest + 2 * 10 + 32 + 10;
        if (stacked) {
          final fits = c.maxWidth >= longest + 2 * 10 + 32 + 10;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpacing.sm),
                fits ? tiles[i] : tiles[i]._shrunk(),
              ],
            ],
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(width: AppSpacing.md),
                Expanded(child: tiles[i]),
              ],
            ],
          ),
        );
      },
    );
  }
}

/// White card with an icon tile and a label; optional unread badge.
class ProfileQuickTile extends StatelessWidget {
  const ProfileQuickTile({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge = 0,
    this.shrinkToFit = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int badge;

  /// Set by [ProfileQuickTiles] when a word of the label is wider than the
  /// card itself.
  final bool shrinkToFit;

  ProfileQuickTile _shrunk() => ProfileQuickTile(
    key: key,
    icon: icon,
    label: label,
    onTap: onTap,
    badge: badge,
    shrinkToFit: true,
  );

  static final labelStyle = AppType.subhead.copyWith(
    color: AppColors.ink,
    fontWeight: FontWeight.w600,
  );

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      semanticLabel: badge > 0 ? '$label, $badge новых' : label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadii.cardBorder,
        ),
        child: Row(
          children: [
            // Badge digits grow only a little with text size, so the pill
            // stays on the icon and never runs into the label.
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Badge(
                isLabelVisible: badge > 0,
                backgroundColor: AppColors.brandRed,
                label: Text(badge > 99 ? '99+' : '$badge'),
                child: ProfileIconTile(icon: icon),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              // A single word wider than the card (200 % text on a 320 pt
              // phone) is scaled down instead of split mid-word.
              child: shrinkToFit
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(label, maxLines: 1, style: labelStyle),
                    )
                  : Text(label, style: labelStyle),
            ),
          ],
        ),
      ),
    );
  }
}

/// The one icon background used on Profile: 32 pt peach rounded square.
class ProfileIconTile extends StatelessWidget {
  const ProfileIconTile({
    super.key,
    required this.icon,
    this.destructive = false,
  });

  final IconData icon;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: destructive ? AppColors.errorSoft : AppColors.peachSoft,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Icon(
        icon,
        size: 19,
        color: destructive ? AppColors.error : AppColors.brandRed,
      ),
    );
  }
}
