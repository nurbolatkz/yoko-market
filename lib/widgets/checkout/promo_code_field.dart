import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';
import '../../utils/format.dart';

/// Promo code input of the checkout (client mockup: field + «Применить»).
///
/// The screen owns the state: it sends the code to `/checkout/estimate` and
/// passes back what the server said — [appliedCode] when accepted (with its
/// [discount], which may be 0 for codes that give bonuses instead), or
/// [error] when rejected.
class PromoCodeField extends StatefulWidget {
  const PromoCodeField({
    super.key,
    required this.onApply,
    required this.onRemove,
    this.appliedCode,
    this.discount = 0,
    this.error,
    this.busy = false,
  });

  final ValueChanged<String> onApply;
  final VoidCallback onRemove;
  final String? appliedCode;
  final int discount;
  final String? error;

  /// An estimate is running — «Применить» shows nothing new until it ends.
  final bool busy;

  @override
  State<PromoCodeField> createState() => _PromoCodeFieldState();
}

class _PromoCodeFieldState extends State<PromoCodeField> {
  final _controller = TextEditingController();

  @override
  void initState() {
    super.initState();
    _controller.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _apply() {
    final code = _controller.text.trim().toUpperCase();
    if (code.isEmpty || widget.busy) return;
    FocusScope.of(context).unfocus();
    widget.onApply(code);
  }

  @override
  Widget build(BuildContext context) {
    final applied = widget.appliedCode;
    if (applied != null) {
      return Row(
        key: const Key('promo-applied'),
        children: [
          const Icon(
            Icons.check_circle_rounded,
            color: AppColors.success,
            size: 22,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  applied,
                  style: const TextStyle(
                    color: AppColors.ink,
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
                Text(
                  widget.discount > 0
                      ? 'Скидка ${formatMoney(widget.discount)}'
                      : 'Промокод применён',
                  style: const TextStyle(
                    color: AppColors.success,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
          TextButton(
            key: const Key('promo-remove'),
            onPressed: widget.busy
                ? null
                : () {
                    _controller.clear();
                    widget.onRemove();
                  },
            style: TextButton.styleFrom(
              foregroundColor: AppColors.brandRed,
              minimumSize: const Size(48, 48),
            ),
            child: const Text(
              'Убрать',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      );
    }

    final canApply = _controller.text.trim().isNotEmpty && !widget.busy;
    final border = OutlineInputBorder(
      borderRadius: AppRadii.inputBorder,
      borderSide: BorderSide(
        color: widget.error != null ? AppColors.error : AppColors.border,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                key: const Key('promo-field'),
                controller: _controller,
                textCapitalization: TextCapitalization.characters,
                textInputAction: TextInputAction.done,
                autocorrect: false,
                enableSuggestions: false,
                onSubmitted: (_) => _apply(),
                decoration: InputDecoration(
                  hintText: 'Промокод',
                  isDense: true,
                  filled: true,
                  fillColor: AppColors.peachBottom,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  border: border,
                  enabledBorder: border,
                  focusedBorder: border.copyWith(
                    borderSide: const BorderSide(
                      color: AppColors.brandOrange,
                      width: 1.5,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            TextButton(
              key: const Key('promo-apply'),
              onPressed: canApply ? _apply : null,
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 16),
                foregroundColor: AppColors.surface,
                backgroundColor: AppColors.brandOrange,
                disabledForegroundColor: AppColors.navyMuted,
                disabledBackgroundColor: AppColors.border,
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadii.buttonBorder,
                ),
              ),
              child: const Text(
                'Применить',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        if (widget.error != null) ...[
          const SizedBox(height: 6),
          Text(
            widget.error!,
            key: const Key('promo-error'),
            style: const TextStyle(color: AppColors.error, fontSize: 13),
          ),
        ],
      ],
    );
  }
}

/// Russian text for the `promo_error` codes of `/checkout/estimate`.
String promoErrorMessage(String code) => switch (code) {
  'promo_not_found' => 'Такого промокода нет — проверьте написание',
  'promo_expired' => 'Срок действия промокода истёк',
  'promo_not_started' => 'Промокод ещё не действует',
  'promo_usage_limit_reached' => 'Промокод больше недоступен',
  'promo_min_amount_not_met' =>
    'Сумма заказа меньше минимальной для этого промокода',
  _ => 'Промокод не применён',
};
