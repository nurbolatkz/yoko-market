import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/wallet.dart';
import '../providers/auth_provider.dart';
import '../services/wallet_api.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/gift/gift_card_preview.dart';
import '../widgets/ui/brand_button.dart';
import '../widgets/ui/celebration.dart';
import '../widgets/ui/motion.dart';

/// «Вам подарок»: a certificate someone bought for this customer's phone
/// number. Opened from the `gift_received` push, on launch for a gift not
/// seen yet, and from «Вам подарили» on the certificate screen. Nothing is
/// credited until the customer taps «Забрать» — then the gift balance
/// counts up.
///
/// Keys: `received-gift`, `received-claim`, `received-later`,
/// `received-done`, `received-balance`, `received-error`.
class ReceivedGiftScreen extends StatefulWidget {
  const ReceivedGiftScreen({super.key, required this.gift, this.api});

  final ReceivedGift gift;
  final WalletApi? api;

  @override
  State<ReceivedGiftScreen> createState() => _ReceivedGiftScreenState();
}

class _ReceivedGiftScreenState extends State<ReceivedGiftScreen>
    with SingleTickerProviderStateMixin {
  late final WalletApi _api = widget.api ?? WalletApi();
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  bool _loading = false;
  String? _error;
  GiftCardActivation? _claimed;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pop.status != AnimationStatus.dismissed) return;
    if (Motion.reduced(context)) {
      _pop.value = 1;
    } else {
      _pop.forward();
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  Future<void> _claim() async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final token = await context.read<AuthProvider>().getAccessToken() ?? '';
      final r = await _api.claimGift(token, widget.gift.id);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() => _claimed = r);
    } on GiftCardException catch (e) {
      if (mounted) setState(() => _error = e.error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Ошибка соединения. Попробуйте ещё раз.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.gift;
    final claimed = _claimed;
    return Scaffold(
      key: const Key('received-gift'),
      backgroundColor: AppColors.peachBottom,
      body: ConfettiBurst(
        key: ValueKey(claimed == null),
        delay: const Duration(milliseconds: 450),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight - 24),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: claimed == null
                            ? TextButton(
                                key: const Key('received-later'),
                                onPressed: _loading
                                    ? null
                                    : () => Navigator.of(context).pop(false),
                                child: const Text(
                                  'Позже',
                                  style: TextStyle(color: AppColors.navyMuted),
                                ),
                              )
                            : const SizedBox(height: 48),
                      ),
                      const Spacer(),
                      Text(
                        claimed == null
                            ? 'Вам подарок!'
                            : 'Сертификат на ${formatMoney(g.amount)} ваш',
                        textAlign: TextAlign.center,
                        style: AppType.largeTitle.copyWith(fontSize: 28),
                      ),
                      if (g.fromName != null) ...[
                        const SizedBox(height: AppSpacing.xs),
                        Text(
                          'от ${g.fromName}',
                          textAlign: TextAlign.center,
                          style: AppType.body.copyWith(
                            color: AppColors.navyMuted,
                          ),
                        ),
                      ],
                      const SizedBox(height: AppSpacing.section),
                      ScaleTransition(
                        scale: CurvedAnimation(
                          parent: _pop,
                          curve: Curves.elasticOut,
                        ),
                        child: GiftCardPreview(
                          amount: g.amount,
                          background: g.background,
                          occasion: g.occasion,
                          recipientName: g.recipientName,
                        ),
                      ),
                      if (g.message != null && g.message!.trim().isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.md),
                          child: Text(
                            '«${g.message!.trim()}»',
                            textAlign: TextAlign.center,
                            style: AppType.body.copyWith(
                              fontStyle: FontStyle.italic,
                              color: AppColors.ink,
                            ),
                          ),
                        ),
                      const SizedBox(height: AppSpacing.section),
                      if (claimed != null) ...[
                        Text(
                          'Подарочный баланс',
                          textAlign: TextAlign.center,
                          style: AppType.footnote.copyWith(
                            color: AppColors.navyMuted,
                          ),
                        ),
                        CountUpText(
                          value: claimed.giftBalance,
                          from: claimed.giftBalance - claimed.amount,
                          format: formatMoney,
                          duration: const Duration(milliseconds: 900),
                          textKey: const Key('received-balance'),
                          textAlign: TextAlign.center,
                          style: AppType.title2.copyWith(
                            color: AppColors.brandRed,
                            fontSize: 28,
                          ),
                        ),
                        Text(
                          'Тратится на любые товары при оформлении заказа',
                          textAlign: TextAlign.center,
                          style: AppType.footnote.copyWith(
                            color: AppColors.navyMuted,
                          ),
                        ),
                      ],
                      if (_error != null)
                        Text(
                          _error!,
                          key: const Key('received-error'),
                          textAlign: TextAlign.center,
                          style: AppType.subhead.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                      const Spacer(),
                      const SizedBox(height: AppSpacing.section),
                      if (claimed == null)
                        BrandButton(
                          key: const Key('received-claim'),
                          label: 'Забрать ${formatMoney(g.amount)} на баланс',
                          loading: _loading,
                          onPressed: _claim,
                        )
                      else
                        BrandButton(
                          key: const Key('received-done'),
                          label: 'Готово',
                          onPressed: () => Navigator.of(context).pop(true),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
