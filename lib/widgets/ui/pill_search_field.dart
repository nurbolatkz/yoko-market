import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// White pill search field of the YO market design (Home, Catalog).
class PillSearchField extends StatelessWidget {
  const PillSearchField({
    super.key,
    required this.controller,
    required this.hint,
    this.onSubmitted,
    this.onChanged,
    this.autofocus = false,
    this.onClear,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final bool autofocus;

  /// Shows a clear button while there is text.
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    OutlineInputBorder border(BorderSide side) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(999),
          borderSide: side,
        );
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) => TextField(
        controller: controller,
        autofocus: autofocus,
        textInputAction: TextInputAction.search,
        onSubmitted: onSubmitted,
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(color: AppColors.navyMuted, fontSize: 15),
          prefixIcon: const Icon(
            Icons.search_rounded,
            color: AppColors.navyMuted,
            size: 20,
          ),
          suffixIcon: onClear != null && value.text.isNotEmpty
              ? IconButton(
                  tooltip: 'Очистить поиск',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: onClear,
                )
              : null,
          isDense: true,
          constraints: const BoxConstraints(minHeight: 44),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          filled: true,
          fillColor: AppColors.surface,
          border: border(BorderSide.none),
          enabledBorder: border(BorderSide.none),
          focusedBorder: border(
            const BorderSide(color: AppColors.brandOrange, width: 1.5),
          ),
        ),
      ),
    );
  }
}
