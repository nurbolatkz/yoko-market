import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// iOS-style search field (HIG › Search fields): 46 pt rounded field with a
/// magnifier, a clear button while there is text, and «Отмена» while it is
/// focused — Cancel clears the text and dismisses the keyboard.
///
/// The field grows with the text size; the Cancel button slides in over
/// 200 ms (instant with Reduce Motion).
class IosSearchField extends StatefulWidget {
  const IosSearchField({
    super.key,
    required this.controller,
    required this.onSubmitted,
    this.hint = 'Поиск',
    this.fieldKey,
  });

  final TextEditingController controller;
  final ValueChanged<String> onSubmitted;
  final String hint;

  /// Key of the inner [TextField] (tests).
  final Key? fieldKey;

  @override
  State<IosSearchField> createState() => _IosSearchFieldState();
}

class _IosSearchFieldState extends State<IosSearchField> {
  final _focus = FocusNode();

  @override
  void initState() {
    super.initState();
    _focus.addListener(_changed);
    widget.controller.addListener(_changed);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_changed);
    _focus.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _clear() {
    widget.controller.clear();
  }

  void _cancel() {
    widget.controller.clear();
    _focus.unfocus();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    final hasText = widget.controller.text.isNotEmpty;
    final focused = _focus.hasFocus;
    final duration = reduce ? Duration.zero : const Duration(milliseconds: 200);

    Widget field(String hint) => TextField(
      key: widget.fieldKey,
      controller: widget.controller,
      focusNode: _focus,
      textInputAction: TextInputAction.search,
      onSubmitted: widget.onSubmitted,
      style: AppType.body,
      cursorColor: AppColors.brandRed,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: AppType.body.copyWith(color: AppColors.navyMuted),
        prefixIcon: const Icon(
          Icons.search_rounded,
          color: AppColors.navyMuted,
          size: 20,
        ),
        prefixIconConstraints: const BoxConstraints(minWidth: 40),
        suffixIcon: hasText
            ? IconButton(
                key: const Key('search-clear'),
                tooltip: 'Очистить',
                onPressed: _clear,
                icon: const Icon(
                  Icons.cancel_rounded,
                  size: 18,
                  color: AppColors.navyMuted,
                ),
              )
            : null,
        isDense: true,
        constraints: const BoxConstraints(minHeight: 46),
        contentPadding: const EdgeInsets.symmetric(vertical: 12),
        filled: true,
        fillColor: AppColors.surface.withValues(alpha: 0.92),
        border: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.search)),
          borderSide: BorderSide.none,
        ),
        enabledBorder: const OutlineInputBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadii.search)),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: const BorderRadius.all(
            Radius.circular(AppRadii.search),
          ),
          borderSide: BorderSide(
            color: AppColors.brandOrange.withValues(alpha: 0.6),
          ),
        ),
      ),
    );

    // At large text on narrow phones the full hint («Поиск товаров») would
    // be cut to «Поиск товар…» — fall back to plain «Поиск» instead.
    final fieldWithHint = LayoutBuilder(
      builder: (context, c) {
        final tp = TextPainter(
          text: TextSpan(text: widget.hint, style: AppType.body),
          textScaler: MediaQuery.textScalerOf(context),
          textDirection: Directionality.of(context),
          maxLines: 1,
        )..layout();
        final fits = tp.width <= c.maxWidth - 40 - 16;
        tp.dispose();
        return field(fits ? widget.hint : 'Поиск');
      },
    );

    return Row(
      children: [
        Expanded(child: fieldWithHint),
        AnimatedSize(
          duration: duration,
          curve: Curves.easeOut,
          child: focused
              ? Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: TextButton(
                    key: const Key('search-cancel'),
                    onPressed: _cancel,
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.brandRed,
                      minimumSize: const Size(
                        AppSpacing.minTouch,
                        AppSpacing.minTouch,
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    child: Text(
                      'Отмена',
                      style: AppType.body.copyWith(color: AppColors.brandRed),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
  }
}
