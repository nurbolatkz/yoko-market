import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/wallet.dart';
import '../services/wallet_api.dart';
import '../theme/app_theme.dart';
import '../utils/codes.dart';
import '../utils/format.dart';
import 'gift/gift_card_flip.dart';
import 'ui/brand_button.dart';
import 'ui/motion.dart';
import 'ui/app_text_field.dart';

/// Opens the «Активировать подарочную карту» sheet. Resolves with the
/// activation result, or null if the user closed the sheet without one.
Future<GiftCardActivation?> showGiftCardActivationSheet(
  BuildContext context, {
  required WalletApi api,
  required String token,
  String? initialCode,
}) {
  return showModalBottomSheet<GiftCardActivation>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadii.card)),
    ),
    // YO market accents (cursor, focus border) instead of the old purple.
    builder: (ctx) => Theme(
      data: AppTheme.brandAccent(Theme.of(ctx)),
      child: _ActivationSheet(
        api: api,
        token: token,
        initialCode: initialCode,
      ),
    ),
  );
}

class _ActivationSheet extends StatefulWidget {
  const _ActivationSheet({
    required this.api,
    required this.token,
    this.initialCode,
  });

  final WalletApi api;
  final String token;

  /// From a `/gift/<code>` link — filled in, the customer confirms.
  final String? initialCode;

  @override
  State<_ActivationSheet> createState() => _ActivationSheetState();
}

class _ActivationSheetState extends State<_ActivationSheet> {
  late final _controller = TextEditingController(
    text: widget.initialCode == null
        ? ''
        : Codes.formatGiftCard(Codes.normalize(widget.initialCode!)),
  );
  bool _loading = false;
  String? _error;
  bool _locked = false;
  GiftCardActivation? _result;

  bool get _complete => Codes.isGiftCardCode(_controller.text);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _activate() async {
    if (!_complete || _loading || _locked) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.api.activateGiftCard(
        widget.token,
        _controller.text,
      );
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() => _result = result);
    } on GiftCardException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.error.message;
        _locked = e.error == GiftCardError.tooManyAttempts;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Ошибка соединения. Проверьте сеть.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screenH,
        AppSpacing.md,
        AppSpacing.screenH,
        AppSpacing.x2l + bottomInset,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: const BoxDecoration(
                  color: AppColors.border,
                  borderRadius: AppRadii.chipBorder,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            if (_result == null) ..._form() else ..._success(_result!),
          ],
        ),
      ),
    );
  }

  List<Widget> _form() => [
        const Text(
          'Активировать подарочную карту',
          style: AppType.title2,
        ),
        const SizedBox(height: AppSpacing.xs),
        const Text(
          'Введите 12 символов кода — он под защитным слоем на карте',
          style: TextStyle(fontSize: 13, color: AppColors.navyMuted, height: 1.3),
        ),
        const SizedBox(height: AppSpacing.lg),
        AppTextField(
          controller: _controller,
          hint: 'XXXX-XXXX-XXXX',
          autofocus: widget.initialCode == null,
          enabled: !_locked,
          errorText: _error,
          keyboardType: TextInputType.visiblePassword,
          textInputAction: TextInputAction.done,
          inputFormatters: [_GiftCodeFormatter()],
          onChanged: (_) => setState(() {
            if (!_locked) _error = null;
          }),
          onSubmitted: (_) => _activate(),
        ),
        const SizedBox(height: AppSpacing.lg),
        BrandButton(
          label: 'Активировать',
          loading: _loading,
          onPressed: _complete && !_locked ? _activate : null,
        ),
      ];

  List<Widget> _success(GiftCardActivation r) => [
        GiftCardFlip(activation: r, code: _controller.text),
        const SizedBox(height: AppSpacing.md),
        Text(
          'Карта на ${formatMoney(r.amount)} активирована',
          textAlign: TextAlign.center,
          style: AppType.title2,
        ),
        if (r.fromName != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(
            'Подарок от ${r.fromName}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, color: AppColors.ink),
          ),
        ],
        if (r.message != null && r.message!.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            '«${r.message}»',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 14,
              fontStyle: FontStyle.italic,
              color: AppColors.navyMuted,
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.lg),
        Text(
          'Подарочный баланс',
          textAlign: TextAlign.center,
          style: AppType.footnote.copyWith(color: AppColors.navyMuted),
        ),
        // Counts up from the balance before this card as the card lands.
        CountUpText(
          value: r.giftBalance,
          from: r.giftBalance - r.amount,
          format: formatMoney,
          duration: GiftCardFlip.duration,
          textKey: const Key('activation-balance'),
          textAlign: TextAlign.center,
          style: AppType.title2.copyWith(color: AppColors.brandRed),
        ),
        if (r.expiresAt != null)
          Text(
            'действует до ${formatDate(r.expiresAt!)}',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 13, color: AppColors.navyMuted),
          ),
        const SizedBox(height: AppSpacing.x2l),
        BrandButton(
          label: 'Готово',
          onPressed: () => Navigator.of(context).pop(r),
        ),
      ];
}

/// Upper-cases, maps Cyrillic look-alikes, keeps the safe alphabet and
/// inserts dashes: "k7qm29" → "K7QM-29".
class _GiftCodeFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final raw = Codes.normalize(newValue.text)
        .split('')
        .where(Codes.alphabet.contains)
        .take(Codes.giftCardLength)
        .join();
    final text = Codes.formatGiftCard(raw);
    return TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }
}
