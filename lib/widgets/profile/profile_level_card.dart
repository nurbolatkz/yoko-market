import 'package:flutter/material.dart';

import '../../models/loyalty.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../ui/pressable_scale.dart';

/// «Ваш уровень»: this month's cashback level, progress to the next one,
/// the level ladder from [LoyaltyRules] and the balances.
///
/// Every number comes from the server (`/wallet` → `cashback`,
/// `/loyalty/rules`, profile `bonus_balance`); nothing is calculated here.
/// Without [cashback] (wallet not available yet) it shows the balance and
/// «до N % кэшбэка» from the rules.
class ProfileLevelCard extends StatelessWidget {
  const ProfileLevelCard({
    super.key,
    required this.yocoin,
    required this.onTap,
    this.giftBalance = 0,
    this.cashback,
    this.rules,
  });

  final int yocoin;
  final int giftBalance;
  final MonthlyCashback? cashback;
  final LoyaltyRules? rules;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = cashback;
    final tiers = rules?.tiers ?? const <CashbackTier>[];
    final reduce = MediaQuery.disableAnimationsOf(context);

    final String headline;
    final String? caption;
    if (c != null) {
      headline = c.currentPercent > 0
          ? 'Кэшбэк ${c.currentPercent} %'
          : 'Кэшбэк пока 0 %';
      final days =
          '${c.daysLeft} ${pluralRu(c.daysLeft, 'день', 'дня', 'дней')}';
      caption = c.isTopTier
          ? 'Максимальный уровень · до конца месяца $days'
          : 'Ещё ${formatMoney(c.leftToNext)} до ${c.nextPercent} % · '
                'осталось $days';
    } else if ((rules?.maxPercent ?? 0) > 0) {
      headline = 'До ${rules!.maxPercent} % кэшбэка';
      caption = 'Уровень зависит от суммы покупок за месяц';
    } else {
      headline = 'Мои YoCoin';
      caption = null;
    }

    return PressableScale(
      onTap: onTap,
      semanticLabel: [
        headline,
        ?caption,
        'YoCoin ${formatNumber(yocoin)}',
        if (giftBalance > 0) 'подарочный баланс ${formatMoney(giftBalance)}',
      ].join('. '),
      child: Container(
        key: const Key('profile-level-card'),
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        decoration: BoxDecoration(
          gradient: AppGradients.level,
          borderRadius: AppRadii.cardBorder,
          boxShadow: [
            BoxShadow(
              color: AppColors.brandMagenta.withValues(alpha: 0.25),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    c != null && c.monthLabel.isNotEmpty
                        ? 'Ваш уровень · ${c.monthLabel.toLowerCase()}'
                        : 'Ваш уровень',
                    style: TextStyle(
                      color: AppColors.surface.withValues(alpha: 0.85),
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.surface.withValues(alpha: 0.85),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              headline,
              key: const Key('profile-level-headline'),
              style: const TextStyle(
                color: AppColors.surface,
                fontSize: 26,
                fontWeight: FontWeight.w900,
                height: 1.15,
              ),
            ),
            if (c != null && !c.isTopTier) ...[
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: 0, end: c.progress),
                  duration: reduce
                      ? Duration.zero
                      : const Duration(milliseconds: 600),
                  curve: Curves.easeOutCubic,
                  builder: (_, v, _) => LinearProgressIndicator(
                    value: v,
                    minHeight: 8,
                    color: AppColors.brandYellow,
                    backgroundColor: AppColors.surface.withValues(alpha: 0.25),
                  ),
                ),
              ),
            ],
            if (caption != null) ...[
              const SizedBox(height: 8),
              Text(
                caption,
                key: const Key('profile-level-caption'),
                style: TextStyle(
                  color: AppColors.surface.withValues(alpha: 0.92),
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
            ],
            if (tiers.isNotEmpty) ...[
              const SizedBox(height: 12),
              _Ladder(tiers: tiers, current: c?.currentPercent),
            ],
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _Pill(
                  key: const Key('profile-yocoin'),
                  icon: Icons.toll_rounded,
                  text: 'YoCoin ${formatNumber(yocoin)}',
                ),
                if (giftBalance > 0)
                  _Pill(
                    key: const Key('profile-gift-balance'),
                    icon: Icons.card_giftcard_rounded,
                    text: 'Подарочный ${formatMoney(giftBalance)}',
                  ),
                if (c != null && c.previewAmount > 0)
                  _Pill(
                    icon: Icons.schedule_rounded,
                    text: 'Ожидается +${formatNumber(c.previewAmount)}',
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// «3 % · 5 % · 10 %» with the reached levels filled.
class _Ladder extends StatelessWidget {
  const _Ladder({required this.tiers, required this.current});
  final List<CashbackTier> tiers;
  final int? current;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (var i = 0; i < tiers.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: _Step(
              tier: tiers[i],
              reached: current != null && current! >= tiers[i].percent,
              isCurrent: current == tiers[i].percent,
            ),
          ),
        ],
      ],
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({
    required this.tier,
    required this.reached,
    required this.isCurrent,
  });

  final CashbackTier tier;
  final bool reached;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      decoration: BoxDecoration(
        color: reached
            ? AppColors.surface
            : AppColors.surface.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          Text(
            '${tier.percent} %',
            style: TextStyle(
              color: reached ? AppColors.brandRed : AppColors.surface,
              fontSize: 15,
              fontWeight: FontWeight.w900,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'от ${formatMoney(tier.minMonthlySpend)}',
              maxLines: 1,
              style: TextStyle(
                color: reached
                    ? AppColors.ink
                    : AppColors.surface.withValues(alpha: 0.9),
                fontSize: 11,
                fontWeight: isCurrent ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({super.key, required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.18),
        borderRadius: AppRadii.chipBorder,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.surface),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: const TextStyle(
                color: AppColors.surface,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
