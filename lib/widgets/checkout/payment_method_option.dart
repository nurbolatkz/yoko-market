import 'package:flutter/material.dart';

import '../../models/checkout_estimate.dart';
import '../../theme/app_theme.dart';
import 'order_payment_panel.dart';

/// One radio row of a payment-method choice (checkout, gift certificate).
/// Key `payment-<code>`.
class PaymentMethodOption extends StatelessWidget {
  const PaymentMethodOption({
    super.key,
    required this.method,
    required this.selected,
    required this.onTap,
  });
  final PaymentMethod method;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final m = method;
    final on = m.enabled;
    return Semantics(
      inMutuallyExclusiveGroup: true,
      checked: selected,
      enabled: on,
      button: true,
      child: InkWell(
        key: Key('payment-${m.code}'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.field),
        child: AnimatedContainer(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 150),
          margin: const EdgeInsets.symmetric(vertical: 4),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          constraints: const BoxConstraints(minHeight: AppSpacing.minTouch),
          decoration: BoxDecoration(
            color: selected ? AppColors.peachSoft : AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadii.field),
            border: Border.all(
              color: selected ? AppColors.brandOrange : AppColors.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Opacity(
            opacity: on ? 1 : 0.45,
            child: Row(
              children: [
                Icon(
                  paymentMethodIcon(m),
                  size: 22,
                  color: on ? AppColors.brandRed : AppColors.navyMuted,
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        m.name,
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        paymentMethodSubtitle(m),
                        style: const TextStyle(
                          color: AppColors.navyMuted,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Icon(
                  selected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  color: selected ? AppColors.brandOrange : AppColors.border,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
