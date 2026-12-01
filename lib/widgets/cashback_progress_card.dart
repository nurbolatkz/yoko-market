import 'package:flutter/material.dart';

import '../models/loyalty.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';

/// «Кэшбэк в ноябре: 3 % · ещё 37 500 ₸ до 5 %» with a progress bar and the
/// preliminary YoCoin amount. Every number comes from [MonthlyCashback]
/// (server-computed) — nothing is calculated here.
class CashbackProgressCard extends StatelessWidget {
  const CashbackProgressCard({super.key, required this.cashback});

  final MonthlyCashback cashback;

  @override
  Widget build(BuildContext context) {
    final c = cashback;
    // monthLabel is nominative («Ноябрь») → «Кэшбэк за ноябрь».
    final month = c.monthLabel.isEmpty
        ? 'этот месяц'
        : c.monthLabel.toLowerCase();
    final days = '${c.daysLeft} ${pluralRu(c.daysLeft, 'день', 'дня', 'дней')}';

    final String subtitle;
    if (c.isTopTier) {
      subtitle = 'Максимальный кэшбэк — осталось $days';
    } else if (c.currentPercent == 0) {
      subtitle =
          'Купите ещё на ${formatMoney(c.leftToNext)} — '
          'получите ${c.nextPercent}% · осталось $days';
    } else {
      subtitle =
          'Ещё ${formatMoney(c.leftToNext)} до ${c.nextPercent}% · '
          'осталось $days';
    }

    final reduce = MediaQuery.disableAnimationsOf(context);
    return Container(
      key: const Key('wallet-cashback'),
      padding: const EdgeInsets.all(AppSpacing.page),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Кэшбэк за $month: ${c.currentPercent}%',
            style: AppType.body.copyWith(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: AppType.subhead.copyWith(color: AppColors.navyMuted),
          ),
          const SizedBox(height: AppSpacing.md),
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
          const SizedBox(height: 6),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: AppSpacing.sm,
            children: [
              Text(
                'Куплено на ${formatMoney(c.monthSpent)}',
                style: AppType.footnote.copyWith(
                  color: AppColors.navyMuted,
                  fontWeight: FontWeight.w400,
                ),
              ),
              if (c.nextThreshold != null)
                Text(
                  formatMoney(c.nextThreshold!),
                  style: AppType.footnote.copyWith(
                    color: AppColors.navyMuted,
                    fontWeight: FontWeight.w400,
                  ),
                ),
            ],
          ),
          if (c.previewAmount > 0) ...[
            const SizedBox(height: AppSpacing.md),
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                color: AppColors.peachSoft,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Предварительно: ~${formatNumber(c.previewAmount)} YoCoin '
                'после окончания месяца',
                style: AppType.footnote.copyWith(color: AppColors.ink),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
