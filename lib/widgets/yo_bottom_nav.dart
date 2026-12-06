import 'dart:ui' show ImageFilter, SemanticsRole;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import 'ui/cart_flight.dart';

class YoNavItem {
  const YoNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    this.badgeCount = 0,
    this.anchorKey,
    this.bounceBadge = false,
  });

  /// Put on the icon (the cart-flight target).
  final GlobalKey? anchorKey;

  /// Badge bounces when the count grows or a cart flight lands.
  final bool bounceBadge;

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
/// Five equal-width destinations, every label always visible. Like the iOS
/// tab bar, labels grow with the user's text size only up to 1.3× (HIG: tab
/// bar labels don't need to scale with the content); a label that still
/// doesn't fit a narrow slot is scaled down to fit rather than hidden. Long
/// press shows the full name; VoiceOver reads each tab as «Каталог,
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

  /// Largest text scale the tab bar follows.
  static const maxLabelScale = 1.3;

  @override
  Widget build(BuildContext context) {
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: maxLabelScale,
      child: Builder(builder: _build),
    );
  }

  Widget _build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final labelHeight = scaler.scale(labelStyle.fontSize!) * labelStyle.height!;
    // icon 24 + gap 2 + label + slot padding 2 × 6 + bar padding + border.
    final barHeight = 24 + 2 + labelHeight + 12 + 2 * _barPadding + 2;
    final solid = MediaQuery.highContrastOf(context);

    final content = Builder(
      builder: (context) {
        return Semantics(
          role: SemanticsRole.tabBar,
          explicitChildNodes: true,
          child: Row(
            children: [
              for (var i = 0; i < items.length; i++)
                // Equal widths: the selected tab never takes more room.
                Expanded(
                  child: _NavButton(
                    key: Key('nav-${items[i].label}'),
                    item: items[i],
                    position: '${i + 1} из ${items.length}',
                    selected: i == currentIndex,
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
}

class _NavButton extends StatelessWidget {
  const _NavButton({
    super.key,
    required this.item,
    required this.position,
    required this.selected,
    required this.onTap,
  });

  final YoNavItem item;
  final String position;
  final bool selected;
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
    if (item.anchorKey != null) {
      icon = KeyedSubtree(key: item.anchorKey, child: icon);
    }
    if (item.badgeCount > 0) {
      icon = Badge(
        label: Text('${item.badgeCount}'),
        backgroundColor: AppColors.brandRed,
        textColor: AppColors.surface,
        child: icon,
      );
    }
    if (item.bounceBadge) {
      icon = CartBadgeBounce(count: item.badgeCount, child: icon);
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
          const SizedBox(height: 2),
          // Always visible; scaled down only if a narrow slot needs it.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              item.label,
              maxLines: 1,
              softWrap: false,
              style: YoBottomNav.labelStyle.copyWith(
                color: fg,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
    body = Tooltip(
      message: item.label,
      // Long press (Large Content Viewer-like); taps go to the tab.
      triggerMode: TooltipTriggerMode.longPress,
      excludeFromSemantics: true,
      child: body,
    );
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
