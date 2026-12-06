import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Header of a pushed YO market page: back chevron, title, optional
/// trailing action. 52 pt high, 44 pt targets; the title wraps at large
/// text sizes instead of being cut.
class SubpageHeader extends StatelessWidget {
  const SubpageHeader({
    super.key,
    required this.title,
    this.trailing,
    this.onBack,
  });

  final String title;
  final Widget? trailing;

  /// Overrides the back chevron (e.g. a wizard steps back first).
  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 8, 4),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Назад',
              icon: const Icon(Icons.arrow_back_ios_new_rounded),
              color: AppColors.ink,
              constraints: const BoxConstraints(
                minWidth: AppSpacing.minTouch,
                minHeight: AppSpacing.minTouch,
              ),
              onPressed: onBack ?? () => Navigator.of(context).maybePop(),
            ),
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.title2,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}
