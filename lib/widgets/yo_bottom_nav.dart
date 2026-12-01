import 'dart:ui' show ImageFilter, SemanticsRole;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class YoNavItem {
  const YoNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.badgeCount = 0,
  });

  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final int badgeCount;
}

/// Floating translucent tab bar (HIG › Tab bars, Liquid Glass): a capsule of
/// frosted white over the page, the selected tab marked by a soft peach
/// background and the brand accent — no solid gradient block, no heavy
/// shadow.
///
/// Lives in `Scaffold.bottomNavigationBar` (not `extendBody`), so it never
/// covers page content: every tab's last card scrolls fully above it. With
/// Increase Contrast the capsule turns solid white (transparency fallback).
///
/// Labels are never shrunk below the user's text size. When they do not all
/// fit, the active tab keeps its label and the others show icons only (with
/// tooltips and full semantics). VoiceOver reads each tab as «Каталог,
/// вкладка 2 из 5» with its selected state.
class YoBottomNav extends StatelessWidget {
  const YoBottomNav({
    super.key,
    required this.items,
    required this.currentIndex,
    required this.onSelected,
  });

  final List<YoNavItem> items;
  final int currentIndex;
  final ValueChanged<int> onSelected;

  static const labelStyle = AppType.tabLabel;
  static const _barPadding = 6.0;
  static const _slotPadding = 4.0;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final labelHeight = scaler.scale(labelStyle.fontSize!) * labelStyle.height!;
    // icon 24 + gap 2 + label + slot padding 2 × 6 + bar padding + border.
    final barHeight = 24 + 2 + labelHeight + 12 + 2 * _barPadding + 2;
    final solid = MediaQuery.highContrastOf(context);

    final content = LayoutBuilder(
      builder: (context, c) {
        final allFit = _labelsFit(
          context,
          c.maxWidth / items.length - 2 * _slotPadding,
        );
        return Semantics(
          role: SemanticsRole.tabBar,
          explicitChildNodes: true,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                Expanded(
                  flex: !allFit && i == currentIndex ? 2 : 1,
                  child: _NavButton(
                    key: Key('nav-${items[i].label}'),
                    item: items[i],
                    position: '${i + 1} из ${items.length}',
                    selected: i == currentIndex,
                    showLabel: allFit || i == currentIndex,
                    onTap: () => onSelected(i),
                  ),
                ),
            ],
          ),
        );
      },
    );

    final capsule = Container(
      height: barHeight,
      padding: const EdgeInsets.all(_barPadding),
      decoration: BoxDecoration(
        color: solid
            ? AppColors.surface
            : AppColors.surface.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(AppRadii.capsule),
        border: Border.all(
          color: solid
              ? AppColors.border
              : AppColors.surface.withValues(alpha: 0.9),
          width: 0.8,
        ),
        boxShadow: [
          // A whisper of depth, not a heavy drop shadow.
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: content,
    );

    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.related,
          AppSpacing.xs,
          AppSpacing.related,
          AppSpacing.xs,
        ),
        child: solid
            ? capsule
            : ClipRRect(
                borderRadius: BorderRadius.circular(AppRadii.capsule),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: capsule,
                ),
              ),
      ),
    );
  }

  bool _labelsFit(BuildContext context, double slotWidth) {
    final scaler = MediaQuery.textScalerOf(context);
    // Measure with the exact style the label is painted with (theme font,
    // selected weight — the widest case).
    final style = DefaultTextStyle.of(context).style
        .merge(labelStyle)
        .copyWith(fontWeight: FontWeight.w600);
    for (final item in items) {
      final painter = TextPainter(
        text: TextSpan(text: item.label, style: style),
        textScaler: scaler,
        textDirection: Directionality.of(context),
        maxLines: 1,
      )..layout();
      final fits = painter.width <= slotWidth;
      painter.dispose();
      if (!fits) return false;
    }
    return true;
  }
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    super.key,
    required this.item,
    required this.position,
    required this.selected,
    required this.showLabel,
    required this.onTap,
  });

  final YoNavItem item;
  final String position;
  final bool selected;
  final bool showLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    // Brand accent for the selected tab; muted ink (≥ 4.5 : 1) otherwise.
    final fg = selected ? AppColors.brandRed : AppColors.navyMuted;
    Widget icon = Icon(
      selected ? item.selectedIcon : item.icon,
      color: fg,
      size: 24,
    );
    if (item.badgeCount > 0) {
      icon = Badge(
        label: Text('${item.badgeCount}'),
        backgroundColor: AppColors.brandRed,
        textColor: AppColors.surface,
        child: icon,
      );
    }
    final badge = item.badgeCount > 0 ? ', ${item.badgeCount}' : '';
    Widget body = AnimatedContainer(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 200),
      curve: Curves.easeOut,
      padding: const EdgeInsets.symmetric(
        horizontal: YoBottomNav._slotPadding,
        vertical: 6,
      ),
      decoration: BoxDecoration(
        // Subtle selected background — not a solid brand block.
        color: selected
            ? AppColors.peachSoft.withValues(alpha: 0.95)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadii.capsule - 6),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          icon,
          if (showLabel) ...[
            const SizedBox(height: 2),
            Text(
              item.label,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.visible,
              style: YoBottomNav.labelStyle.copyWith(
                color: fg,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ],
        ],
      ),
    );
    if (!showLabel) body = Tooltip(message: item.label, child: body);
    return Semantics(
      role: SemanticsRole.tab,
      button: true,
      selected: selected,
      label: '${item.label}$badge, вкладка $position',
      // The tab role needs the tap action on this node (VoiceOver double-tap).
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: body,
      ),
    );
  }
}
