import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// Segmented control in the YO market style — «Описание | Характеристики»
/// in the client mockup. HIG › Segmented controls: equal-width segments,
/// noun labels, no more than about five on iPhone.
///
/// The selected pill slides between segments (200 ms ease-out); with reduce
/// motion on it jumps.
class BrandSegmented extends StatelessWidget {
  const BrandSegmented({
    super.key,
    required this.segments,
    required this.selected,
    required this.onChanged,
  });

  final List<String> segments;
  final int selected;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final n = segments.length;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: const BoxDecoration(
        color: AppColors.peachSoft,
        borderRadius: AppRadii.buttonBorder,
      ),
      child: Stack(
        children: [
          Positioned.fill(
            child: AnimatedAlign(
              alignment: Alignment(n == 1 ? 0 : -1 + 2 * selected / (n - 1), 0),
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
              curve: Curves.easeOut,
              child: FractionallySizedBox(
                widthFactor: 1 / n,
                heightFactor: 1,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(AppRadii.button - 3),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.brandOrange.withValues(alpha: 0.12),
                        blurRadius: 8,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Row(
            children: [
              for (var i = 0; i < n; i++)
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: i == selected,
                    child: InkWell(
                      key: Key('segment-$i'),
                      borderRadius: BorderRadius.circular(AppRadii.button - 3),
                      onTap: i == selected ? null : () => onChanged(i),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 40),
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 8,
                            ),
                            // One line; a long label shrinks a little at
                            // large text sizes instead of breaking mid-word.
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                segments[i],
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                softWrap: false,
                                style: TextStyle(
                                  color: i == selected
                                      ? AppColors.brandRed
                                      : AppColors.navyMuted,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
