import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

class StepHeader extends StatelessWidget {
  const StepHeader({
    super.key,
    required this.current,
    required this.total,
    this.label,
  });

  final int current;
  final int total;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      label ?? 'Шаг $current из $total',
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: AppColors.navyMuted,
      ),
    );
    // Large text: the label gets its own line above a full-width bar.
    if (MediaQuery.textScalerOf(context).scale(10) / 10 > 1.3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [text, const SizedBox(height: 6), _bar()],
      );
    }
    return Row(
      children: [
        Flexible(child: text),
        const SizedBox(width: AppSpacing.md),
        Expanded(child: _bar()),
      ],
    );
  }

  Widget _bar() {
    return Row(
      children: List.generate(total, (i) {
        return Expanded(
          child: Container(
            height: 4,
            margin: EdgeInsets.only(right: i < total - 1 ? 4 : 0),
            decoration: BoxDecoration(
              color: i < current ? AppColors.brandRed : AppColors.peachSoft,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
        );
      }),
    );
  }
}
