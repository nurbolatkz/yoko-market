import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// White rounded card with an optional grouped-list header above it
/// (iOS «inset grouped» section). Used on Orders, Order detail, Wallet.
class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.children,
    this.title,
    this.padding = const EdgeInsets.all(AppSpacing.page),
  });

  final String? title;
  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    final card = Container(
      padding: padding,
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
    if (title == null) return card;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
          child: Semantics(
            header: true,
            child: Text(
              title!,
              style: AppType.footnote.copyWith(
                color: AppColors.navyMuted,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        ),
        card,
      ],
    );
  }
}
