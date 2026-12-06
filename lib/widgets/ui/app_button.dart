import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'motion.dart';

enum AppButtonVariant { primary, secondary, disabled }

/// Full-width action button in the YO market style (same look as
/// [BrandButton]): primary — orange→red gradient; secondary — pale peach
/// with red text; disabled — neutral grey. Height grows with the text.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.loading = false,
    this.icon,
    this.fullWidth = true,
    this.height = 52,
  });

  final String label;
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final bool loading;
  final Widget? icon;
  final bool fullWidth;
  final double height;

  @override
  Widget build(BuildContext context) {
    final disabled =
        variant == AppButtonVariant.disabled || (onPressed == null && !loading);
    final primary = variant == AppButtonVariant.primary && !disabled;
    final secondary = variant == AppButtonVariant.secondary && !disabled;

    final fg = primary
        ? AppColors.surface
        : secondary
        ? AppColors.brandRed
        : AppColors.navyMuted;
    final textStyle = TextStyle(
      color: fg,
      fontSize: 16,
      fontWeight: FontWeight.w700,
    );

    Widget child = loading
        ? SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5, color: fg),
          )
        : Text(label, textAlign: TextAlign.center, style: textStyle);
    if (!loading && icon != null) {
      child = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconTheme.merge(
            data: IconThemeData(color: fg),
            child: icon!,
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(label, textAlign: TextAlign.center, style: textStyle),
          ),
        ],
      );
    }

    final button = Semantics(
      button: true,
      enabled: !disabled && !loading,
      label: loading ? '$label, выполняется' : null,
      child: Material(
        borderRadius: AppRadii.buttonBorder,
        clipBehavior: Clip.antiAlias,
        color: primary
            ? Colors.transparent
            : secondary
            ? AppColors.peachSoft
            : AppColors.border,
        child: Ink(
          decoration: BoxDecoration(
            gradient: primary ? AppGradients.brand : null,
          ),
          child: InkWell(
            onTap: disabled || loading ? null : onPressed,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: height,
                minWidth: fullWidth ? double.infinity : 48,
              ),
              child: Center(
                heightFactor: 1,
                widthFactor: fullWidth ? null : 1,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return PressFeedback(enabled: !disabled && !loading, child: button);
  }
}
