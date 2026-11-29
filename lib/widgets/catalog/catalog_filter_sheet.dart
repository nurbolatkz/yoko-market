import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/catalog_query.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../ui/brand_button.dart';
import '../ui/brand_chip.dart';

/// iOS-like drawer curve for the sheet (Emil Kowalski: cubic(0.32,0.72,0,1)).
const _drawerCurve = Cubic(0.32, 0.72, 0, 1);

/// Filter sheet of the category screen. One sheet, drag handle, swipe down
/// to dismiss; «Сбросить» clears, the button states the result count.
/// Resolves with the new query, or null when dismissed without applying.
Future<CatalogQuery?> showCatalogFilterSheet(
  BuildContext context, {
  required CatalogQuery query,
  required CatalogFacets facets,
  required int Function(CatalogQuery) countFor,
}) {
  final reduce = MediaQuery.disableAnimationsOf(context);
  return showModalBottomSheet<CatalogQuery>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    sheetAnimationStyle: reduce
        ? const AnimationStyle(
            duration: Duration(milliseconds: 200),
            reverseDuration: Duration(milliseconds: 150),
          )
        : const AnimationStyle(
            duration: Duration(milliseconds: 400),
            reverseDuration: Duration(milliseconds: 300),
            curve: _drawerCurve,
            reverseCurve: _drawerCurve,
          ),
    builder: (_) =>
        _FilterSheet(initial: query, facets: facets, countFor: countFor),
  );
}

class _FilterSheet extends StatefulWidget {
  const _FilterSheet({
    required this.initial,
    required this.facets,
    required this.countFor,
  });

  final CatalogQuery initial;
  final CatalogFacets facets;
  final int Function(CatalogQuery) countFor;

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late CatalogQuery _q = widget.initial;
  late final _min = TextEditingController(text: _q.priceMin?.toString() ?? '');
  late final _max = TextEditingController(text: _q.priceMax?.toString() ?? '');

  @override
  void dispose() {
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  void _reset() {
    setState(
      () => _q = _q.copyWith(
        sizes: const {},
        inStockOnly: false,
        priceMin: () => null,
        priceMax: () => null,
      ),
    );
    _min.clear();
    _max.clear();
  }

  @override
  Widget build(BuildContext context) {
    final f = widget.facets;
    final count = widget.countFor(_q);
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.x2l,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                TextButton(
                  key: const Key('filter-reset'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.brandRed,
                    minimumSize: const Size(88, 44),
                  ),
                  onPressed: _q.activeFilterCount > 0 ? _reset : null,
                  child: const Text(
                    'Сбросить',
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                const Expanded(
                  child: Text(
                    'Фильтр',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.ink,
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                // Balances «Сбросить» so the title stays centred.
                const SizedBox(width: 88),
              ],
            ),
            if (f.sizes.isNotEmpty) ...[
              const _Section('Размер'),
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  for (final s in f.sizes)
                    BrandChip(
                      key: Key('filter-size-$s'),
                      label: s,
                      selected: _q.sizes.contains(s),
                      onTap: () => setState(() {
                        final next = {..._q.sizes};
                        next.contains(s) ? next.remove(s) : next.add(s);
                        _q = _q.copyWith(sizes: next);
                      }),
                    ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.sm),
            SwitchListTile.adaptive(
              key: const Key('filter-in-stock'),
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Только в наличии',
                style: TextStyle(
                  color: AppColors.ink,
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
              activeTrackColor: AppColors.brandRed,
              value: _q.inStockOnly,
              onChanged: (v) =>
                  setState(() => _q = _q.copyWith(inStockOnly: v)),
            ),
            if (f.priceMin != null &&
                f.priceMax != null &&
                f.priceMin! < f.priceMax!) ...[
              const _Section('Цена, ₸'),
              Row(
                children: [
                  Expanded(
                    child: _PriceField(
                      key: const Key('filter-price-min'),
                      controller: _min,
                      hint: 'от ${formatNumber(f.priceMin!)}',
                      onChanged: (v) => setState(
                        () => _q = _q.copyWith(priceMin: () => int.tryParse(v)),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: _PriceField(
                      key: const Key('filter-price-max'),
                      controller: _max,
                      hint: 'до ${formatNumber(f.priceMax!)}',
                      onChanged: (v) => setState(
                        () => _q = _q.copyWith(priceMax: () => int.tryParse(v)),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: AppSpacing.x2l),
            BrandButton(
              key: const Key('filter-apply'),
              label: count == 0
                  ? 'Ничего не найдено'
                  : 'Показать $count ${pluralRu(count, 'товар', 'товара', 'товаров')}',
              onPressed: count == 0
                  ? null
                  : () => Navigator.of(context).pop(_q),
            ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section(this.title);

  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: AppSpacing.lg, bottom: AppSpacing.xs),
    child: Text(
      title.toUpperCase(),
      style: const TextStyle(
        color: AppColors.navyMuted,
        fontSize: 12.5,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.4,
      ),
    ),
  );
}

class _PriceField extends StatelessWidget {
  const _PriceField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: TextInputType.number,
      textInputAction: TextInputAction.done,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: onChanged,
      decoration: InputDecoration(
        hintText: hint,
        isDense: true,
        constraints: const BoxConstraints(minHeight: 44),
        filled: true,
        fillColor: AppColors.peachBottom,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        enabledBorder: const OutlineInputBorder(
          borderRadius: AppRadii.inputBorder,
          borderSide: BorderSide(color: AppColors.peachSoft),
        ),
        focusedBorder: const OutlineInputBorder(
          borderRadius: AppRadii.inputBorder,
          borderSide: BorderSide(color: AppColors.brandOrange, width: 1.5),
        ),
      ),
    );
  }
}
