import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'motion.dart';

/// Primary action in the YO market style: brand gradient, white label.
/// Disabled = flat border colour with muted label (onPressed == null).
/// [loading] keeps the gradient, shows a spinner and ignores taps.
class BrandButton extends StatelessWidget {
  const BrandButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final enabled = onPressed != null || loading;
    return PressFeedback(enabled: enabled && !loading, child: _button(enabled));
  }

  Widget _button(bool enabled) {
    return Semantics(
      button: true,
      enabled: enabled && !loading,
      label: loading ? '$label, выполняется' : null,
      child: Material(
        borderRadius: AppRadii.buttonBorder,
        clipBehavior: Clip.antiAlias,
        color: enabled ? Colors.transparent : AppColors.border,
        child: Ink(
          decoration: BoxDecoration(
            gradient: enabled ? AppGradients.brand : null,
          ),
          child: InkWell(
            onTap: loading ? null : onPressed,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Center(
                // Height = content (min 52), not whatever the parent offers.
                heightFactor: 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: loading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            color: AppColors.surface,
                          ),
                        )
                      : Text(
                          label,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: enabled
                                ? AppColors.surface
                                : AppColors.navyMuted,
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
