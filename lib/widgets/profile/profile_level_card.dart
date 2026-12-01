import 'package:flutter/material.dart';

import '../../models/loyalty.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../ui/pressable_scale.dart';

/// Loyalty dashboard on Profile: the available YoCoin balance first, then
/// this month's **actual** cashback with progress to the next level, and the
/// level ladder with the **maximum** cashback kept visibly separate.
///
/// Every number comes from the server (`/wallet` → `cashback`,
/// `/loyalty/rules`, profile `bonus_balance`); nothing is calculated or
/// invented here. Without [cashback] (monthly spend not available) only the
/// informational ladder «3 % · 5 % · 10 %» from the rules is shown.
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
    final maxPercent = rules?.maxPercent ?? 0;
    final reduce = MediaQuery.disableAnimationsOf(context);

    String? headline;
    String? caption;
    if (c != null) {
      headline = c.currentPercent > 0
          ? 'Кэшбэк ${c.currentPercent} %'
          : 'Кэшбэк пока 0 %';
      final days =
          '${c.daysLeft} ${pluralRu(c.daysLeft, 'день', 'дня', 'дней')}';
      caption = c.isTopTier
          ? 'Максимальный уровень · до конца месяца ${_nb(days)}'
          : 'Ещё ${_nb(formatMoney(c.leftToNext))} '
                'до ${_nb('${c.nextPercent} %')} · осталось ${_nb(days)}';
    }
    final monthTitle = c != null && c.monthLabel.isNotEmpty
        ? 'Ваш кэшбэк · ${c.monthLabel.toLowerCase()}'
        : 'Ваш кэшбэк';
    final spent = c != null && c.nextThreshold != null
        ? 'Покупки за месяц: ${_nb(formatMoney(c.monthSpent))} '
              'из ${_nb(formatMoney(c.nextThreshold!))}'
        : null;

    return PressableScale(
      onTap: onTap,
      semanticLabel: [
        'Доступно ${formatNumber(yocoin)} YoCoin',
        if (giftBalance > 0) 'подарочный баланс ${formatMoney(giftBalance)}',
        if (headline != null) '$monthTitle: $headline',
        ?spent,
        ?caption,
        if (c != null && c.previewAmount > 0)
          'ожидается ${formatNumber(c.previewAmount)} YoCoin',
        if (maxPercent > 0) 'максимальный кэшбэк $maxPercent %',
      ].join('. '),
      child: Container(
        key: const Key('profile-level-card'),
        padding: const EdgeInsets.all(AppSpacing.page),
        decoration: const BoxDecoration(
          gradient: AppGradients.loyalty,
          borderRadius: AppRadii.cardBorder,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Balance: the main information ─────────────────────────
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Доступно YoCoin',
                    style: AppType.footnote.copyWith(
                      color: AppColors.navyMuted,
                    ),
                  ),
                ),
                const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.navyMuted,
                ),
              ],
            ),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                const Icon(
                  Icons.toll_rounded,
                  color: AppColors.brandOrange,
                  size: 28,
                ),
                Text(
                  formatNumber(yocoin),
                  key: const Key('profile-yocoin'),
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 34,
                    height: 1.15,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
              ],
            ),
            if (giftBalance > 0 || (c != null && c.previewAmount > 0)) ...[
              const SizedBox(height: AppSpacing.sm),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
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

            // ── Actual cashback this month (only with server data) ────
            if (c != null) ...[
              const SizedBox(height: AppSpacing.md),
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.surface.withValues(alpha: 0.75),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      monthTitle,
                      style: AppType.footnote.copyWith(
                        color: AppColors.navyMuted,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      headline!,
                      key: const Key('profile-level-headline'),
                      style: AppType.title2,
                    ),
                    if (!c.isTopTier) ...[
                      const SizedBox(height: AppSpacing.sm),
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
                            minHeight: 6,
                            color: AppColors.brandRed,
                            backgroundColor: AppColors.peachSoft,
                          ),
                        ),
                      ),
                    ],
                    if (spent != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        spent,
                        key: const Key('profile-level-spent'),
                        style: AppType.footnote.copyWith(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                    const SizedBox(height: 2),
                    Text(
                      caption!,
                      key: const Key('profile-level-caption'),
                      style: AppType.footnote.copyWith(
                        color: AppColors.navyMuted,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
              ),
            ],

            // ── Levels: informational, the maximum is labelled as such ─
            if (tiers.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.md),
              Text(
                c == null && maxPercent > 0
                    ? 'До $maxPercent % кэшбэка · уровень зависит от суммы '
                          'покупок за месяц'
                    : 'Уровни кэшбэка · максимум $maxPercent %',
                key: c == null ? const Key('profile-level-headline') : null,
                style: AppType.footnote.copyWith(color: AppColors.navyMuted),
              ),
              const SizedBox(height: 6),
              _Ladder(tiers: tiers, current: c?.currentPercent),
            ],
          ],
        ),
      ),
    );
  }
}

/// Keeps «100 000 ₸», «5 %», «30 дней» on one line when the text wraps.
String _nb(String s) => s.replaceAll(' ', '\u00A0');

/// «3 % · 5 % · 10 %» with thresholds; the current level is outlined.
/// Wraps to rows when the chips do not fit (narrow screen, large text).
class _Ladder extends StatelessWidget {
  const _Ladder({required this.tiers, required this.current});
  final List<CashbackTier> tiers;
  final int? current;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        const gap = 6.0;
        final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
        final perRow = (c.maxWidth / (92 * scale)).floor().clamp(
          1,
          tiers.length,
        );
        final w = (c.maxWidth - gap * (perRow - 1)) / perRow;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final t in tiers)
              SizedBox(
                width: w,
                child: _Step(tier: t, isCurrent: current == t.percent),
              ),
          ],
        );
      },
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.tier, required this.isCurrent});

  final CashbackTier tier;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: isCurrent ? 1 : 0.6),
        borderRadius: BorderRadius.circular(12),
        border: isCurrent
            ? Border.all(color: AppColors.brandRed, width: 1.5)
            : null,
      ),
      child: Column(
        children: [
          Text(
            '${tier.percent} %',
            textAlign: TextAlign.center,
            style: AppType.headline.copyWith(
              color: isCurrent ? AppColors.brandRed : AppColors.ink,
              fontSize: 17,
            ),
          ),
          Text(
            'от ${formatMoney(tier.minMonthlySpend)}',
            textAlign: TextAlign.center,
            style: AppType.caption.copyWith(color: AppColors.navyMuted),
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
        color: AppColors.surface.withValues(alpha: 0.75),
        borderRadius: AppRadii.chipBorder,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: AppColors.brandRed),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: AppType.footnote.copyWith(color: AppColors.ink),
            ),
          ),
        ],
      ),
    );
  }
}
