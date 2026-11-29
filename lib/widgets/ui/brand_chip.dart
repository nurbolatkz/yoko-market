import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Selectable pill (product lines, sizes). Selected = brand gradient.
/// Visual height 36, touch target ≥ 44 thanks to the vertical padding.
class BrandChip extends StatelessWidget {
  const BrandChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            curve: Curves.ease,
            constraints: const BoxConstraints(minHeight: 36, minWidth: 44),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              gradient: selected ? AppGradients.brand : null,
              color: selected ? null : AppColors.surface,
              borderRadius: AppRadii.chipBorder,
              border: Border.all(
                color: selected ? Colors.transparent : AppColors.peachSoft,
              ),
            ),
            child: Text(
              textAlign: TextAlign.center,
              label,
              maxLines: 1,
              style: TextStyle(
                color: selected ? AppColors.surface : AppColors.ink,
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
