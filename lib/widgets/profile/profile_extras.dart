import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../ui/pressable_scale.dart';

/// «Пригласите друга» banner (client mockup): gradient strip with a gift.
/// [subtitle] carries the real bonus from the loyalty rules.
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
        padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
        decoration: const BoxDecoration(
          gradient: AppGradients.brand,
          borderRadius: AppRadii.cardBorder,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Пригласите друга',
                    style: TextStyle(
                      color: AppColors.surface,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AppColors.surface,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppColors.surface.withValues(alpha: 0.2),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.redeem_rounded,
                color: AppColors.brandYellow,
                size: 28,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Half-width white tile with an icon (mockup: «Мои заказы», «Избранное»).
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
        constraints: const BoxConstraints(minHeight: 56),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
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
              child: Icon(icon, color: AppColors.brandRed, size: 24),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
