import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'app_button.dart';
import 'app_illustration.dart';
import 'brand_button.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    this.title,
    required this.headline,
    required this.body,
    this.actionLabel,
    this.onAction,
    this.bottom,
    this.icon,
    this.illustration,
    this.brandAction = false,
  });

  final String? title;
  final String headline;
  final String body;
  final String? actionLabel;
  final VoidCallback? onAction;
  final Widget? bottom;
  final Widget? icon;

  /// Designer's picture from [Illustrations] (160 pt). Shown instead of
  /// [icon] once its file is in `assets/illustrations/`.
  final String? illustration;

  /// YO market screens: gradient [BrandButton] instead of the purple one.
  final bool brandAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.screenH,
        vertical: AppSpacing.x3l,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Text(
              title!,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w800,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: AppSpacing.x3l),
          ],
          if (icon != null || illustration != null) ...[
            Center(
              child: illustration == null
                  ? icon!
                  : AppIllustration(
                      illustration!,
                      width: 160,
                      height: 160,
                      fallback: icon ?? const SizedBox.shrink(),
                    ),
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
          Text(
            headline,
            style: const TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.ink,
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            body,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w400,
              color: AppColors.navyMuted,
            ),
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: AppSpacing.x2l),
            brandAction
                ? BrandButton(label: actionLabel!, onPressed: onAction)
                : AppButton(label: actionLabel!, onPressed: onAction),
          ],
          if (bottom != null) ...[
            const SizedBox(height: AppSpacing.x3l),
            bottom!,
          ],
        ],
      ),
    );
  }
}
