import 'package:flutter/material.dart';

import '../../models/catalog_query.dart';
import '../../theme/app_theme.dart';

/// «⇅ Популярные» — a pull-down menu anchored to the button (Apple HIG:
/// "A Sort button could use a menu to let people select an attribute on
/// which to sort"). The menu opens from the button, not the screen centre.
class CatalogSortButton extends StatelessWidget {
  const CatalogSortButton({
    super.key,
    required this.value,
    required this.onChanged,
  });

  final CatalogSort value;
  final ValueChanged<CatalogSort> onChanged;

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        backgroundColor: const WidgetStatePropertyAll(AppColors.surface),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        side: const WidgetStatePropertyAll(BorderSide.none),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(vertical: 6),
        ),
        shape: const WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: AppRadii.cardBorder),
        ),
        elevation: const WidgetStatePropertyAll(3),
        shadowColor: WidgetStatePropertyAll(
          AppColors.ink.withValues(alpha: 0.18),
        ),
      ),
      menuChildren: [
        for (final s in CatalogSort.values)
          MenuItemButton(
            key: Key('sort-${s.name}'),
            onPressed: () => onChanged(s),
            style: const ButtonStyle(
              minimumSize: WidgetStatePropertyAll(Size(220, 48)),
            ),
            trailingIcon: s == value
                ? const Icon(Icons.check_rounded, color: AppColors.brandRed)
                : null,
            child: Text(
              s.label,
              style: TextStyle(
                color: AppColors.ink,
                fontSize: 15,
                fontWeight: s == value ? FontWeight.w800 : FontWeight.w400,
              ),
            ),
          ),
      ],
      builder: (context, controller, _) => _ToolButton(
        key: const Key('catalog-sort'),
        icon: Icons.swap_vert_rounded,
        label: value.shortLabel,
        semanticsLabel: 'Сортировка: ${value.label}',
        onTap: () => controller.isOpen ? controller.close() : controller.open(),
      ),
    );
  }
}

/// Outlined pill used for «Сортировка» and «Фильтр».
class CatalogToolButton extends StatelessWidget {
  const CatalogToolButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) => _ToolButton(
    icon: icon,
    label: label,
    badge: badge,
    onTap: onTap,
    semanticsLabel: badge > 0 ? '$label, выбрано $badge' : label,
  );
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    required this.semanticsLabel,
    this.badge = 0,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final String semanticsLabel;
  final int badge;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticsLabel,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: AppRadii.chipBorder,
              border: Border.all(color: AppColors.peachSoft),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: AppColors.ink),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.ink,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (badge > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    constraints: const BoxConstraints(
                      minWidth: 18,
                      minHeight: 18,
                    ),
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: const BoxDecoration(
                      color: AppColors.brandRed,
                      borderRadius: AppRadii.chipBorder,
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '$badge',
                      style: const TextStyle(
                        color: AppColors.surface,
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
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
