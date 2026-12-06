import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/wallet.dart';
import '../providers/auth_provider.dart';
import '../services/wallet_api.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ui/brand_button.dart';
import '../widgets/ui/brand_chip.dart';
import '../widgets/ui/section_card.dart';
import '../widgets/ui/subpage_header.dart';

/// «Подарить сертификат»: nominal, recipient (by phone — the server texts
/// them — or a link the buyer sends), a wish, payment via Kaspi, then a
/// shareable link `app.yoko-sun.kz/gift/<code>`.
///
/// Contract: API_CONTRACT.md › POST /gift-cards/purchase, GET /gift-cards/{id}.
class GiftPurchaseScreen extends StatefulWidget {
  const GiftPurchaseScreen({super.key, required this.api});

  final WalletApi api;

  @override
  State<GiftPurchaseScreen> createState() => _GiftPurchaseScreenState();
}

enum _To { phone, link }

class _GiftPurchaseScreenState extends State<GiftPurchaseScreen> {
  int _amount = WalletApi.nominals[1];
  _To _to = _To.link;
  final _phone = TextEditingController();
  final _message = TextEditingController();
  bool _loading = false;
  String? _error;
  GiftCardPurchase? _purchase;

  @override
  void dispose() {
    _phone.dispose();
    _message.dispose();
    super.dispose();
  }

  String? get _recipientPhone {
    if (_to != _To.phone) return null;
    final d = _phone.text.replaceAll(RegExp(r'\D'), '');
    return d.length == 10 ? '+7$d' : null;
  }

  bool get _ready => _to == _To.link || _recipientPhone != null;

  Future<void> _pay() async {
    if (!_ready || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final token = await context.read<AuthProvider>().getAccessToken() ?? '';
      final p = await widget.api.purchaseGiftCard(
        token,
        amount: _amount,
        recipientPhone: _recipientPhone,
        message: _message.text.trim().isEmpty ? null : _message.text.trim(),
      );
      if (!mounted) return;
      setState(() => _purchase = p);
      final url = p.paymentUrl;
      if (!p.paid && url != null) {
        await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
      }
    } on DioException catch (_) {
      if (mounted) {
        setState(() => _error = 'Не удалось оформить. Попробуйте ещё раз.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _check() async {
    final p = _purchase;
    if (p == null || _loading) return;
    setState(() => _loading = true);
    try {
      final token = await context.read<AuthProvider>().getAccessToken() ?? '';
      final next = await widget.api.getGiftCard(token, p.id);
      if (mounted) setState(() => _purchase = next);
    } catch (_) {
      if (mounted) setState(() => _error = 'Не удалось проверить оплату.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _purchase;
    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SubpageHeader(
              title: p != null && p.paid
                  ? 'Сертификат готов'
                  : 'Подарить сертификат',
            ),
            Expanded(
              child: p == null
                  ? _form()
                  : p.paid
                  ? _Done(purchase: p, message: _message.text.trim())
                  : _waiting(p),
            ),
          ],
        ),
      ),
    );
  }

  Widget get _payButton => BrandButton(
    key: const Key('gift-pay'),
    label: 'Оплатить ${formatMoney(_amount)} через Kaspi',
    loading: _loading,
    onPressed: _ready ? _pay : null,
  );

  /// The form scrolls; the pay button stays pinned above the home indicator
  /// (and the keyboard). With large text a pinned bar would eat the screen,
  /// so the button ends the list instead.
  Widget _form() {
    final pinned = MediaQuery.textScalerOf(context).scale(10) / 10 <= 1.3;
    if (!pinned) return _fields(withButton: true);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _fields()),
        DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: _payButton,
            ),
          ),
        ),
      ],
    );
  }

  Widget _fields({bool withButton = false}) {
    return ListView(
      key: const Key('gift-form'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _CardPreview(amount: _amount),
        const SizedBox(height: AppSpacing.section),
        SectionCard(
          title: 'Сумма',
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final n in WalletApi.nominals)
                  BrandChip(
                    key: Key('gift-amount-$n'),
                    label: formatMoney(n),
                    selected: n == _amount,
                    onTap: () => setState(() => _amount = n),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.section),
        SectionCard(
          title: 'Кому',
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                BrandChip(
                  key: const Key('gift-to-link'),
                  label: 'Отправлю ссылку сам',
                  selected: _to == _To.link,
                  onTap: () => setState(() => _to = _To.link),
                ),
                BrandChip(
                  key: const Key('gift-to-phone'),
                  label: 'По номеру телефона',
                  selected: _to == _To.phone,
                  onTap: () => setState(() => _to = _To.phone),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (_to == _To.phone)
              TextField(
                key: const Key('gift-phone'),
                controller: _phone,
                keyboardType: TextInputType.phone,
                inputFormatters: [
                  FilteringTextInputFormatter.digitsOnly,
                  LengthLimitingTextInputFormatter(10),
                ],
                onChanged: (_) => setState(() {}),
                style: AppType.body,
                decoration: InputDecoration(
                  prefixText: '+7 ',
                  hintText: '701 234 56 78',
                  labelText: 'Номер получателя',
                  helperText: 'Пришлём получателю сообщение с подарком',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              )
            else
              Text(
                'После оплаты получите ссылку и код — отправьте их в '
                'WhatsApp, Telegram или как удобно.',
                style: AppType.subhead.copyWith(color: AppColors.navyMuted),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.section),
        SectionCard(
          title: 'Пожелание',
          children: [
            TextField(
              key: const Key('gift-message'),
              controller: _message,
              maxLength: 120,
              maxLines: 3,
              minLines: 2,
              style: AppType.body,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'С днём рождения малыша!',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            _error!,
            style: AppType.subhead.copyWith(color: AppColors.error),
          ),
        ],
        if (withButton) ...[
          const SizedBox(height: AppSpacing.section),
          _payButton,
        ],
        const SizedBox(height: AppSpacing.md),
        Text(
          'Сертификат действует 12 месяцев. Его можно потратить на любые '
          'товары YO market.',
          textAlign: TextAlign.center,
          style: AppType.footnote.copyWith(
            color: AppColors.navyMuted,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
  }

  Widget _waiting(GiftCardPurchase p) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _CardPreview(amount: p.amount),
        const SizedBox(height: AppSpacing.section),
        Text(
          'Ждём оплату в Kaspi',
          textAlign: TextAlign.center,
          style: AppType.title2,
        ),
        const SizedBox(height: 4),
        Text(
          'Оплатите в открывшемся Kaspi и вернитесь сюда.',
          textAlign: TextAlign.center,
          style: AppType.subhead.copyWith(color: AppColors.navyMuted),
        ),
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            _error!,
            textAlign: TextAlign.center,
            style: AppType.subhead.copyWith(color: AppColors.error),
          ),
        ],
        const SizedBox(height: AppSpacing.section),
        BrandButton(
          key: const Key('gift-check'),
          label: 'Я оплатил — проверить',
          loading: _loading,
          onPressed: _check,
        ),
        if (p.paymentUrl != null)
          TextButton(
            onPressed: () => launchUrl(
              Uri.parse(p.paymentUrl!),
              mode: LaunchMode.externalApplication,
            ),
            child: const Text('Открыть Kaspi ещё раз'),
          ),
      ],
    );
  }
}

/// The certificate as the recipient will see it.
class _CardPreview extends StatelessWidget {
  const _CardPreview({required this.amount});
  final int amount;

  @override
  Widget build(BuildContext context) {
    // Card proportions at normal text; with large text the card grows to
    // fit instead of clipping.
    final large = MediaQuery.textScalerOf(context).scale(10) / 10 > 1.3;
    final card = Container(
      padding: const EdgeInsets.all(20),
      decoration: const BoxDecoration(
        gradient: AppGradients.brand,
        borderRadius: AppRadii.cardBorder,
      ),
      child: Stack(
        children: [
          Positioned(
            right: -8,
            bottom: -12,
            child: Icon(
              Icons.card_giftcard_rounded,
              size: 110,
              color: AppColors.surface.withValues(alpha: 0.2),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'YO market',
                style: AppType.headline.copyWith(color: AppColors.surface),
              ),
              Text(
                'Подарочный сертификат',
                style: AppType.footnote.copyWith(
                  color: AppColors.surface.withValues(alpha: 0.85),
                ),
              ),
              if (large)
                const SizedBox(height: AppSpacing.section)
              else
                const Spacer(),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formatMoney(amount),
                  key: const Key('gift-preview-amount'),
                  style: const TextStyle(
                    color: AppColors.surface,
                    fontSize: 36,
                    fontWeight: FontWeight.w700,
                    height: 1.1,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    return Semantics(
      label: 'Подарочный сертификат YO market на ${formatMoney(amount)}',
      excludeSemantics: true,
      child: large ? card : AspectRatio(aspectRatio: 1.75, child: card),
    );
  }
}

/// Paid: share the link / code, or «sent to +7 …».
class _Done extends StatelessWidget {
  const _Done({required this.purchase, required this.message});

  final GiftCardPurchase purchase;
  final String message;

  String get _shareText {
    final p = purchase;
    return [
      'Дарю тебе сертификат YO market на ${formatMoney(p.amount)} 🎁',
      if (message.isNotEmpty) '«$message»',
      ?p.shareUrl,
      if (p.code != null) 'Код: ${p.code}',
    ].join('\n');
  }

  @override
  Widget build(BuildContext context) {
    final p = purchase;
    final byLink = p.code != null;
    return ListView(
      key: const Key('gift-done'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _CardPreview(amount: p.amount),
        const SizedBox(height: AppSpacing.section),
        Text(
          byLink ? 'Отправьте подарок' : 'Подарок отправлен',
          textAlign: TextAlign.center,
          style: AppType.title2,
        ),
        const SizedBox(height: 4),
        Text(
          byLink
              ? 'По ссылке получатель откроет приложение с уже введённым '
                    'кодом.'
              : 'Отправили сообщение на ${p.recipientLabel ?? 'номер'}. '
                    'Сумма появится на подарочном балансе после активации.',
          textAlign: TextAlign.center,
          style: AppType.subhead.copyWith(color: AppColors.navyMuted),
        ),
        if (byLink) ...[
          const SizedBox(height: AppSpacing.section),
          SectionCard(
            children: [
              Text(
                'Код сертификата',
                style: AppType.footnote.copyWith(color: AppColors.navyMuted),
              ),
              const SizedBox(height: 2),
              SelectableText(
                p.code!,
                key: const Key('gift-code'),
                style: AppType.title2.copyWith(letterSpacing: 2),
              ),
              if (p.shareUrl != null) ...[
                const SizedBox(height: 6),
                Text(
                  p.shareUrl!,
                  style: AppType.footnote.copyWith(
                    color: AppColors.navyMuted,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.section),
          BrandButton(
            key: const Key('gift-share'),
            label: 'Поделиться',
            onPressed: () =>
                SharePlus.instance.share(ShareParams(text: _shareText)),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextButton.icon(
            key: const Key('gift-copy'),
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: _shareText));
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('Скопировано')));
              }
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Скопировать ссылку и код'),
          ),
        ] else ...[
          const SizedBox(height: AppSpacing.section),
          BrandButton(
            label: 'Готово',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ],
    );
  }
}
