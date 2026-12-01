import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import 'profile_extras.dart';

/// White rounded group of rows (Sandyq / client mockup Profile menu):
/// icon · title · optional value or badge · chevron, separated by inset
/// dividers. HIG › Lists and tables: grouped rows, chevron = navigation.
class ProfileMenuGroup extends StatelessWidget {
  const ProfileMenuGroup({super.key, required this.children, this.title});

  final List<ProfileMenuRow> children;

  /// Section header above the group (iOS grouped list), e.g. «Покупки».
  final String? title;

  @override
  Widget build(BuildContext context) {
    final group = Material(
      color: AppColors.surface,
      borderRadius: AppRadii.cardBorder,
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0)
              const Divider(height: 1, indent: 60, color: AppColors.border),
            children[i],
          ],
        ],
      ),
    );
    if (title == null) return group;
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
        group,
      ],
    );
  }
}

class ProfileMenuRow extends StatelessWidget {
  const ProfileMenuRow({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.value,
    this.badge = 0,
    this.destructive = false,
  });

  final IconData icon;
  final String title;

  /// Null for an information row (no chevron, not a button).
  final VoidCallback? onTap;

  /// Shown muted before the chevron (e.g. a balance).
  final String? value;

  /// Unread count in a red pill; 0 hides it.
  final int badge;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? AppColors.error : AppColors.ink;
    final large = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Semantics(
      button: onTap != null,
      label: [title, ?value, if (badge > 0) '$badge новых'].join(', '),
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
            child: Row(
              children: [
                ProfileIconTile(icon: icon, destructive: destructive),
                const SizedBox(width: 12),
                // 17 pt regular (iOS body); wraps at large text sizes. At
                // large text the value goes under the title instead of
                // squeezing it.
                Expanded(
                  child: large && value != null
                      ? Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title,
                              style: AppType.body.copyWith(color: color),
                            ),
                            Text(
                              value!,
                              style: AppType.subhead.copyWith(
                                color: AppColors.navyMuted,
                              ),
                            ),
                          ],
                        )
                      : Text(title, style: AppType.body.copyWith(color: color)),
                ),
                if (value != null && !large) ...[
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Text(
                      value!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.right,
                      style: AppType.subhead.copyWith(
                        color: AppColors.navyMuted,
                      ),
                    ),
                  ),
                ],
                if (badge > 0) ...[
                  const SizedBox(width: 8),
                  Container(
                    constraints: const BoxConstraints(minWidth: 22),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.brandRed,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Text(
                      badge > 99 ? '99+' : '$badge',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.surface,
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
                if (!destructive && onTap != null) ...[
                  const SizedBox(width: 4),
                  Icon(
                    Icons.chevron_right_rounded,
                    color: AppColors.navyMuted.withValues(alpha: 0.6),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
