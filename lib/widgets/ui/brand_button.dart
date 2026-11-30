import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Primary action in the YO market style: brand gradient, white label.
/// Disabled = flat border colour with muted label (onPressed == null).
class BrandButton extends StatelessWidget {
  const BrandButton({super.key, required this.label, required this.onPressed});

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null;
    return Semantics(
      button: true,
      enabled: enabled,
      child: Material(
        borderRadius: AppRadii.buttonBorder,
        clipBehavior: Clip.antiAlias,
        color: enabled ? Colors.transparent : AppColors.border,
        child: Ink(
          decoration: BoxDecoration(
            gradient: enabled ? AppGradients.brand : null,
          ),
          child: InkWell(
            onTap: onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Center(
                // Height = content (min 52), not whatever the parent offers.
                heightFactor: 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: enabled ? AppColors.surface : AppColors.navyMuted,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
