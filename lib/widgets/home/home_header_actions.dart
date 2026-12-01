import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../providers/auth_provider.dart';
import '../../providers/notifications_provider.dart';
import '../../screens/auth/phone_screen.dart';
import '../../screens/notifications_screen.dart';
import '../../screens/wallet_screen.dart';
import '../../screens/yocoin_history_screen.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../ui/pressable_scale.dart';

/// Right side of the Home header: YoCoin balance (or «Войти» for guests)
/// and the notifications bell with the unread count.
///
/// Two items only (HIG › Toolbars: keep bars uncluttered). The balance is the
/// real profile `bonus_balance`; the unread count comes from
/// [NotificationsProvider], the same one Profile uses.
class HomeHeaderActions extends StatefulWidget {
  const HomeHeaderActions({super.key});

  @override
  State<HomeHeaderActions> createState() => _HomeHeaderActionsState();
}

class _HomeHeaderActionsState extends State<HomeHeaderActions> {
  bool _requested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    final auth = context.read<AuthProvider>();
    if (_requested || !auth.isAuthenticated) return;
    _requested = true;
    final np = context.read<NotificationsProvider>();
    if (np.loaded || np.loading) return;
    final token = await auth.getAccessToken();
    if (!mounted || token == null) return;
    np.load(token);
  }

  void _push(Widget screen) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    // Large text: the pill keeps only its icon so the logo is not squeezed.
    final compact = MediaQuery.textScalerOf(context).scale(14) / 14 > 1.3;

    if (!auth.isAuthenticated) {
      return _Pill(
        key: const Key('home-login'),
        icon: Icons.person_rounded,
        label: 'Войти',
        semanticLabel: 'Войти',
        compact: compact,
        onTap: () => _push(const PhoneScreen()),
      );
    }

    _loadNotifications();
    final balance = auth.user?.bonusBalance ?? 0;
    final unread = context.watch<NotificationsProvider>().unreadCount;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Pill(
          key: const Key('home-yocoin'),
          icon: Icons.toll_rounded,
          iconColor: AppColors.brandAmber,
          label: formatNumber(balance),
          semanticLabel: 'YoCoin: ${formatNumber(balance)}',
          compact: compact,
          onTap: () => _push(
            AppConfig.walletVisible
                ? const WalletScreen()
                : const YoCoinHistoryScreen(),
          ),
        ),
        const SizedBox(width: 6),
        _Bell(unread: unread, onTap: () => _push(const NotificationsScreen())),
      ],
    );
  }
}

/// White pill: icon + short label (balance or «Войти»).
class _Pill extends StatelessWidget {
  const _Pill({
    super.key,
    required this.icon,
    required this.label,
    required this.semanticLabel,
    required this.compact,
    required this.onTap,
    this.iconColor = AppColors.brandRed,
  });

  final IconData icon;
  final Color iconColor;
  final String label;
  final String semanticLabel;
  final bool compact;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // 44 pt touch target around a 36 pt pill (HIG).
    return PressableScale(
      onTap: onTap,
      semanticLabel: semanticLabel,
      child: SizedBox(
        height: AppSpacing.minTouch,
        child: Center(
          child: Container(
            constraints: const BoxConstraints(minHeight: 36, minWidth: 36),
            padding: EdgeInsets.symmetric(horizontal: compact ? 8 : 12),
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.92),
              borderRadius: AppRadii.chipBorder,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: iconColor),
                if (!compact) ...[
                  const SizedBox(width: 6),
                  Text(
                    label,
                    maxLines: 1,
                    style: AppType.subhead.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Bell extends StatelessWidget {
  const _Bell({required this.unread, required this.onTap});

  final int unread;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PressableScale(
      onTap: onTap,
      semanticLabel: unread > 0 ? 'Уведомления, $unread новых' : 'Уведомления',
      // 44 × 44 touch target around a 36 pt circle (HIG).
      child: SizedBox(
        key: const Key('home-bell'),
        width: AppSpacing.minTouch,
        height: AppSpacing.minTouch,
        child: Center(
          child: Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.92),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Badge(
              isLabelVisible: unread > 0,
              backgroundColor: AppColors.brandRed,
              label: Text(unread > 99 ? '99+' : '$unread'),
              child: const Icon(
                Icons.notifications_none_rounded,
                size: 22,
                color: AppColors.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
