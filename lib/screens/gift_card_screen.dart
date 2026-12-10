import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/wallet.dart';
import '../providers/auth_provider.dart';
import '../services/wallet_api.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/gift_card_activation_sheet.dart';
import '../widgets/ui/brand_button.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/section_card.dart';
import '../widgets/ui/skeleton.dart';
import '../widgets/ui/subpage_header.dart';
import 'auth/phone_screen.dart';
import 'gift_purchase_screen.dart';
import 'received_gift_screen.dart';
import '../widgets/ui/motion.dart';

/// «Подарочный сертификат» — from the Home tile, the wallet and the
/// `/gift/<code>` link: gift balance, «Активировать код», «Подарить
/// сертификат» and the certificates this customer has sent.
///
/// [initialCode] (from the link) opens the activation sheet with the code
/// filled in; a guest signs in first and continues.
class GiftCardScreen extends StatefulWidget {
  const GiftCardScreen({super.key, this.api, this.initialCode});

  /// Injected in tests; defaults to [WalletApi()].
  final WalletApi? api;
  final String? initialCode;

  @override
  State<GiftCardScreen> createState() => _GiftCardScreenState();
}

class _GiftCardScreenState extends State<GiftCardScreen> {
  late final WalletApi _api = widget.api ?? WalletApi();
  Wallet? _wallet;
  List<SentGiftCard> _sent = const [];
  List<ReceivedGift> _received = const [];
  bool _loading = true;
  bool _failed = false;
  String? _pendingCode;

  @override
  void initState() {
    super.initState();
    _pendingCode = widget.initialCode;
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    await _load();
    final code = _pendingCode;
    if (code != null && mounted) {
      _pendingCode = null;
      await _activate(initialCode: code);
    }
  }

  Future<String?> _token() async {
    final auth = context.read<AuthProvider>();
    if (!auth.isAuthenticated) {
      await Navigator.of(context)
          .push<void>(MaterialPageRoute(builder: (_) => const PhoneScreen()));
      if (!mounted || !context.read<AuthProvider>().isAuthenticated) {
        return null;
      }
    }
    return context.read<AuthProvider>().getAccessToken();
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    // Waits for the session restore (cold start from a link).
    final token = await context.read<AuthProvider>().getAccessToken();
    if (!mounted) return;
    if (token == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final results = await Future.wait([
        _api.getWallet(token),
        _api.getSentGiftCards(token),
        _api.getReceivedGifts(token).catchError((_) => <ReceivedGift>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _wallet = results[0] as Wallet;
        _sent = results[1] as List<SentGiftCard>;
        _received = results[2] as List<ReceivedGift>;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _loading = false;
        });
      }
    }
  }

  Future<void> _activate({String? initialCode}) async {
    final token = await _token();
    if (token == null || !mounted) return;
    final result = await showGiftCardActivationSheet(
      context,
      api: _api,
      token: token,
      initialCode: initialCode,
    );
    if (result != null) _load();
  }

  Future<void> _openReceived(ReceivedGift g) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => ReceivedGiftScreen(gift: g, api: _api),
      ),
    );
    _load();
  }

  Future<void> _gift() async {
    final token = await _token();
    if (token == null || !mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => GiftPurchaseScreen(api: _api)),
    );
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SubpageHeader(title: 'Подарочный сертификат'),
            Expanded(child: _body(auth.isAuthenticated)),
          ],
        ),
      ),
    );
  }

  Widget _body(bool signedIn) {
    if (_loading) {
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        children: const [
          Skeleton(height: 190, radius: AppRadii.card),
          SizedBox(height: AppSpacing.md),
          Skeleton(height: 120, radius: AppRadii.card),
        ],
      );
    }
    if (_failed) {
      return SingleChildScrollView(
        child: EmptyState(
          key: const Key('gift-error'),
          illustration: Illustrations.stateOffline,
          icon: const Icon(
            Icons.cloud_off_rounded,
            size: 56,
            color: AppColors.brandOrange,
          ),
          headline: 'Не получилось загрузить',
          body: 'Проверьте интернет и попробуйте ещё раз.',
          actionLabel: 'Повторить',
          brandAction: true,
          onAction: _load,
        ),
      );
    }
    final wallet = _wallet;
    return ListView(
      key: const Key('gift-list'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        _Hero(
          balance: wallet?.giftBalance,
          expiresAt: wallet?.giftExpiresAt,
          onActivate: () => _activate(),
          onGift: _gift,
        ),
        if (signedIn && _received.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.section),
          SectionCard(
            key: const Key('gift-received'),
            title: 'Вам подарили',
            padding: EdgeInsets.zero,
            children: [
              for (var i = 0; i < _received.length; i++) ...[
                if (i > 0)
                  const Divider(height: 1, indent: 60, color: AppColors.border),
                _ReceivedRow(
                  gift: _received[i],
                  onClaim: () => _openReceived(_received[i]),
                ),
              ],
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.section),
        const SectionCard(
          title: 'Как это работает',
          children: [
            _Step(n: 1, text: 'Выберите сумму и кому подарить'),
            _Step(n: 2, text: 'Оплатите картой или через Kaspi'),
            _Step(
              n: 3,
              text:
                  'Получатель открывает ссылку или вводит код — сумма '
                  'появляется на его подарочном балансе',
            ),
            _Step(
              n: 4,
              text: 'Баланс тратится на любые товары при оформлении заказа',
              last: true,
            ),
          ],
        ),
        if (signedIn && _sent.isNotEmpty) ...[
          const SizedBox(height: AppSpacing.section),
          SectionCard(
            title: 'Вы подарили',
            padding: EdgeInsets.zero,
            children: [
              for (var i = 0; i < _sent.length; i++) ...[
                if (i > 0)
                  const Divider(height: 1, indent: 60, color: AppColors.border),
                _SentRow(card: _sent[i]),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _ReceivedRow extends StatelessWidget {
  const _ReceivedRow({required this.gift, required this.onClaim});
  final ReceivedGift gift;
  final VoidCallback onClaim;

  @override
  Widget build(BuildContext context) {
    // Own Material: the section card's background would hide the ripple.
    return Material(
      type: MaterialType.transparency,
      child: ListTile(
      key: Key('gift-received-${gift.id}'),
      onTap: onClaim,
      leading: const CircleAvatar(
        backgroundColor: AppColors.peachSoft,
        child: Icon(Icons.redeem_rounded, color: AppColors.brandRed),
      ),
      title: Text(formatMoney(gift.amount), style: AppType.headline),
      subtitle: Text(
        gift.fromName != null ? 'от ${gift.fromName}' : 'Подарочный сертификат',
        style: AppType.footnote.copyWith(color: AppColors.navyMuted),
      ),
      trailing: TextButton(onPressed: onClaim, child: const Text('Забрать')),
      ),
    );
  }
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.balance,
    required this.expiresAt,
    required this.onActivate,
    required this.onGift,
  });

  final int? balance;
  final DateTime? expiresAt;
  final VoidCallback onActivate;
  final VoidCallback onGift;

  @override
  Widget build(BuildContext context) {
    final b = balance;
    return Container(
      key: const Key('gift-hero'),
      padding: const EdgeInsets.all(AppSpacing.page),
      decoration: const BoxDecoration(
        gradient: AppGradients.loyalty,
        borderRadius: AppRadii.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  gradient: AppGradients.brand,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.card_giftcard_rounded,
                  color: AppColors.brandYellow,
                  size: 24,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Подарочный баланс',
                      style: AppType.footnote.copyWith(
                        color: AppColors.navyMuted,
                      ),
                    ),
                    CountUpText(
                      value: b ?? 0,
                      format: (v) => b == null ? '—' : formatMoney(v),
                      key: const Key('gift-balance'),
                      style: AppType.title2.copyWith(fontSize: 26),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (b != null && b > 0 && expiresAt != null) ...[
            const SizedBox(height: 4),
            Text(
              'Действует до ${formatDate(expiresAt!)}',
              style: AppType.footnote.copyWith(
                color: AppColors.navyMuted,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.md),
          BrandButton(
            key: const Key('gift-give'),
            label: 'Подарить сертификат',
            onPressed: onGift,
          ),
          const SizedBox(height: AppSpacing.sm),
          OutlinedButton.icon(
            key: const Key('gift-activate'),
            onPressed: onActivate,
            icon: const Icon(Icons.qr_code_rounded, size: 20),
            label: Text(
              'Активировать код',
              style: AppType.subhead.copyWith(
                color: AppColors.brandRed,
                fontWeight: FontWeight.w600,
              ),
            ),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.brandRed,
              backgroundColor: AppColors.surface,
              side: const BorderSide(color: AppColors.brandRed),
              minimumSize: const Size.fromHeight(48),
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadii.buttonBorder,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.n, required this.text, this.last = false});
  final int n;
  final String text;
  final bool last;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            // Grows with the text so the digit is never clipped.
            width: MediaQuery.textScalerOf(context).scale(24),
            height: MediaQuery.textScalerOf(context).scale(24),
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              color: AppColors.peachSoft,
              shape: BoxShape.circle,
            ),
            child: Text(
              '$n',
              style: AppType.footnote.copyWith(color: AppColors.brandRed),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(text, style: AppType.subhead)),
        ],
      ),
    );
  }
}

class _SentRow extends StatelessWidget {
  const _SentRow({required this.card});
  final SentGiftCard card;

  static (String, Color) _status(SentGiftCard c) => switch (c.status) {
    'scheduled' => (
      c.sendAt == null ? 'Запланирован' : 'Отправим ${formatSendAt(c.sendAt!)}',
      AppColors.warn,
    ),
    'activated' ||
    'active' ||
    'partially_used' ||
    'used' ||
    'depleted' => ('Получен', AppColors.success),
    'expired' => ('Истёк', AppColors.navyMuted),
    'pending_payment' => ('Ждёт оплаты', AppColors.warn),
    _ => ('Отправлен', AppColors.brandRed),
  };

  @override
  Widget build(BuildContext context) {
    final (label, color) = _status(card);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: AppColors.peachSoft,
              borderRadius: BorderRadius.circular(9),
            ),
            child: const Icon(
              Icons.card_giftcard_rounded,
              size: 19,
              color: AppColors.brandRed,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: AppSpacing.sm,
              runSpacing: 2,
              children: [
                Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatMoney(card.amount),
                      style: AppType.subhead.copyWith(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      '${card.recipientLabel} · ${formatDate(card.createdAt)}',
                      style: AppType.footnote.copyWith(
                        color: AppColors.navyMuted,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
                Text(label, style: AppType.footnote.copyWith(color: color)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
