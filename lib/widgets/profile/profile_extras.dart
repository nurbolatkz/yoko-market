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
        final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
        final half = (c.maxWidth - AppSpacing.md) / 2;
        // Icon + longest label at this text size must fit in half a row.
        final stacked = scale > 1.3 || half < 150 * scale;
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < tiles.length; i++) ...[
                if (i > 0) const SizedBox(height: AppSpacing.sm),
                tiles[i],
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
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      semanticLabel: badge > 0 ? '$label, $badge новых' : label,
      child: Container(
        constraints: const BoxConstraints(minHeight: 60),
        padding: const EdgeInsets.all(AppSpacing.md),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadii.cardBorder,
        ),
        child: Row(
          children: [
            Badge(
              isLabelVisible: badge > 0,
              backgroundColor: AppColors.brandRed,
              label: Text(badge > 99 ? '99+' : '$badge'),
              child: ProfileIconTile(icon: icon),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Text(
                label,
                style: AppType.body.copyWith(fontWeight: FontWeight.w600),
              ),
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
