import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// «− 2 +» quantity stepper in the YO market style (client mockup, cart).
///
/// Each button keeps a 48 × 48 hit area around a 34 dp peach circle.
/// [onIncrement] == null disables «+» (stock limit reached).
class BrandStepper extends StatelessWidget {
  const BrandStepper({
    super.key,
    required this.value,
    required this.onDecrement,
    required this.onIncrement,
    this.keyPrefix,
    this.removesAtOne = true,
  });

  final int value;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;

  /// When set: Keys '$keyPrefix-dec', '$keyPrefix-qty', '$keyPrefix-inc'.
  final String? keyPrefix;

  /// Cart: «−» at 1 removes the line, so it shows a bin. Product page: off.
  final bool removesAtOne;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _StepButton(
          key: keyPrefix == null ? null : Key('$keyPrefix-dec'),
          icon: removesAtOne && value <= 1
              ? Icons.delete_outline_rounded
              : Icons.remove_rounded,
          tooltip: removesAtOne && value <= 1 ? 'Удалить' : 'Меньше',
          onTap: onDecrement,
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 24),
          child: Text(
            '$value',
            key: keyPrefix == null ? null : Key('$keyPrefix-qty'),
            textAlign: TextAlign.center,
            semanticsLabel: 'Количество $value',
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        _StepButton(
          key: keyPrefix == null ? null : Key('$keyPrefix-inc'),
          icon: Icons.add_rounded,
          tooltip: onIncrement == null ? 'Больше нет в наличии' : 'Больше',
          onTap: onIncrement,
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        enabled: enabled,
        label: tooltip,
        excludeSemantics: true,
        child: InkResponse(
          onTap: onTap,
          radius: 24,
          child: SizedBox(
            width: 48,
            height: 48,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                curve: Curves.easeOut,
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: enabled ? AppColors.peachSoft : AppColors.border,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  icon,
                  size: 18,
                  color: enabled ? AppColors.brandRed : AppColors.navyMuted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
