import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/checkout_estimate.dart';
import '../models/wallet.dart';
import '../providers/auth_provider.dart';
import '../services/wallet_api.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/checkout/order_payment_panel.dart' show UrlOpener;
import '../widgets/checkout/payment_method_option.dart';
import '../widgets/gift/gift_card_preview.dart';
import '../widgets/profile/profile_menu.dart';
import '../widgets/ui/brand_button.dart';
import '../widgets/ui/brand_chip.dart';
import '../widgets/ui/section_card.dart';
import '../widgets/ui/motion.dart';
import '../widgets/ui/pressable_scale.dart';
import '../widgets/ui/step_header.dart';
import '../widgets/ui/subpage_header.dart';

/// «Подарить сертификат» — a three-step wizard:
///
/// 1. **Дизайн и сумма** — occasion, background, nominal; the card preview
///    updates live.
/// 2. **Кому и когда** — a link the buyer sends, or a phone number the
///    server texts (now or at a chosen time); names and a greeting.
/// 3. **Проверка** — summary and the payment method (card or Kaspi, the
///    same list as checkout); the chosen page opens, then a shareable
///    link `app.yoko-sun.kz/gift/<code>`.
///
/// Contract: API_CONTRACT.md › GET /gift-cards/designs,
/// POST /gift-cards/purchase, GET /gift-cards/{id}.
class GiftPurchaseScreen extends StatefulWidget {
  const GiftPurchaseScreen({
    super.key,
    required this.api,
    this.now,
    this.openUrl,
    this.pollEvery = const Duration(seconds: 5),
  });

  final WalletApi api;

  /// Opens the bank / Kaspi page (tests).
  final UrlOpener? openUrl;

  /// How often an unpaid certificate is re-checked while waiting.
  final Duration pollEvery;

  /// Clock for the «send later» checks (tests).
  final DateTime Function()? now;

  @override
  State<GiftPurchaseScreen> createState() => _GiftPurchaseScreenState();
}

enum _To { phone, link }

class _GiftPurchaseScreenState extends State<GiftPurchaseScreen>
    with WidgetsBindingObserver {
  static const _steps = ['Дизайн и сумма', 'Кому и когда', 'Проверка'];

  int _step = 0;
  GiftDesigns? _designs;
  bool _designsFailed = false;
  GiftBackground? _background;
  GiftOccasion? _occasion;
  int _amount = WalletApi.nominals[1];

  _To _to = _To.link;
  final _phone = TextEditingController();
  final _recipientName = TextEditingController();
  final _senderName = TextEditingController();
  final _message = TextEditingController();
  bool _withMessage = false;
  DateTime? _sendAt;

  bool _loading = false;
  String? _error;
  GiftCardPurchase? _purchase;

  /// Enabled methods (switched-off ones never arrive); null while loading.
  List<PaymentMethod>? _methods;
  String? _payCode;
  Timer? _poll;

  /// Shared with checkout: the last method used anywhere is preselected.
  static const _payPref = 'checkout_payment_method';

  PaymentMethod? get _payMethod =>
      _methods?.where((m) => m.code == _payCode).firstOrNull;

  DateTime get _now => (widget.now ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadDesigns();
    _loadMethods();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final user = context.read<AuthProvider>().user;
      final name = user?.fullName?.trim() ?? '';
      if (name.isNotEmpty && _senderName.text.isEmpty) {
        _senderName.text = name.split(' ').first;
      }
    });
  }

  Future<void> _loadDesigns() async {
    setState(() => _designsFailed = false);
    try {
      final d = await widget.api.getGiftDesigns();
      if (!mounted) return;
      setState(() {
        _designs = d;
        _background ??= d.backgrounds.firstOrNull;
        _occasion ??= d.occasions.firstOrNull;
      });
    } catch (_) {
      // The wizard still works with the brand card and no greeting.
      if (mounted) setState(() => _designsFailed = true);
    }
  }

  Future<void> _loadMethods() async {
    setState(() => _methods = null);
    List<PaymentMethod> list;
    try {
      list = await widget.api.getPaymentMethods();
    } catch (_) {
      list = const [];
    }
    String? last;
    try {
      last = (await SharedPreferences.getInstance()).getString(_payPref);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _methods = list;
      _payCode = list.any((m) => m.code == last)
          ? last
          : list.firstOrNull?.code;
    });
  }

  /// Back from the bank / Kaspi app → ask the server straight away.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _awaitingPayment) _check();
  }

  bool get _awaitingPayment => _purchase != null && !_purchase!.paid;

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(widget.pollEvery, (_) {
      if (!_awaitingPayment) {
        _poll?.cancel();
        return;
      }
      _check(quiet: true);
    });
  }

  Future<void> _open(String url) async {
    final opener = widget.openUrl ??
        (Uri u) => launchUrl(u, mode: LaunchMode.externalApplication);
    var ok = false;
    try {
      ok = await opener(Uri.parse(url));
    } catch (_) {}
    if (!ok && mounted) {
      setState(() => _error = 'Не удалось открыть страницу оплаты.');
    }
  }

  /// The page to pay on: the server's link for the chosen method; for Kaspi
  /// also the older `kaspi_payment_url` or the shop's link from settings.
  /// A card payment never falls back to Kaspi.
  String? _payUrl(GiftCardPurchase p) {
    final m = _payMethod;
    if (m == null || !m.isKaspi) return p.paymentUrl;
    return p.paymentUrl ?? p.kaspiPaymentUrl ?? m.url;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    _phone.dispose();
    _recipientName.dispose();
    _senderName.dispose();
    _message.dispose();
    super.dispose();
  }

  String? get _recipientPhone {
    if (_to != _To.phone) return null;
    final d = _phone.text.replaceAll(RegExp(r'\D'), '');
    return d.length == 10 ? '+7$d' : null;
  }

  String? _trimmed(TextEditingController c) {
    final t = c.text.trim();
    return t.isEmpty ? null : t;
  }

  /// A scheduled time must still be ahead (at least 5 minutes).
  bool get _sendAtValid =>
      _sendAt == null || _sendAt!.isAfter(_now.add(const Duration(minutes: 5)));

  /// The buyer's own number: a certificate for yourself is just a top-up,
  /// so the server refuses it (`self_gift`) — said here before paying.
  bool get _toSelf {
    final p = _recipientPhone;
    if (p == null) return false;
    final mine = (context.read<AuthProvider>().user?.phone ?? '')
        .replaceAll(RegExp(r'\D'), '');
    return mine.length >= 10 &&
        p.replaceAll(RegExp(r'\D'), '').endsWith(mine.substring(mine.length - 10));
  }

  bool get _stepReady => switch (_step) {
    1 =>
      (_to == _To.link || (_recipientPhone != null && !_toSelf)) &&
          _sendAtValid,
    2 => _payMethod != null,
    _ => true,
  };

  void _next() {
    if (!_stepReady) return;
    FocusScope.of(context).unfocus();
    if (_step < _steps.length - 1) {
      setState(() {
        _step++;
        _error = null;
      });
    } else {
      _pay();
    }
  }

  void _back() {
    if (_step == 0) {
      Navigator.of(context).maybePop();
    } else {
      setState(() => _step--);
    }
  }

  Future<void> _pay() async {
    if (_loading) return;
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
        message: _withMessage ? _trimmed(_message) : null,
        backgroundId: _background?.id,
        occasionId: _occasion?.id,
        recipientName: _trimmed(_recipientName),
        senderName: _trimmed(_senderName),
        sendAt: _to == _To.phone ? _sendAt : null,
        paymentMethod: _payCode!,
      );
      try {
        (await SharedPreferences.getInstance()).setString(_payPref, _payCode!);
      } catch (_) {}
      if (!mounted) return;
      setState(() => _purchase = p);
      if (!p.paid) {
        final url = _payUrl(p);
        if (url != null) {
          await _open(url);
        } else if (mounted) {
          setState(
            () => _error = 'Страница оплаты не открылась. Попробуйте ещё раз '
                'или выберите другой способ.',
          );
        }
        _startPolling();
      }
    } on DioException catch (e) {
      if (mounted) {
        final d = e.response?.data;
        final detail = d is Map ? d['detail'] : null;
        setState(
          () => _error = detail == 'self_gift'
              ? 'Это ваш номер — подарить себе нельзя.'
              : 'Не удалось оформить. Попробуйте ещё раз.',
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _check({bool quiet = false}) async {
    final p = _purchase;
    if (p == null || _loading) return;
    if (!quiet) setState(() => _loading = true);
    try {
      final token = await context.read<AuthProvider>().getAccessToken() ?? '';
      final next = await widget.api.getGiftCard(token, p.id);
      if (!mounted || _purchase?.id != p.id) return;
      setState(() {
        // Polling only flips to «paid»; a 0-amount stub must not wipe data.
        if (next.paid) {
          _purchase = next;
          _error = null;
        } else if (!quiet) {
          _error = 'Оплата ещё не пришла. Если вы оплатили, подождите минуту.';
        }
      });
      if (next.paid) _poll?.cancel();
    } catch (_) {
      if (mounted && !quiet) {
        setState(() => _error = 'Не удалось проверить оплату.');
      }
    } finally {
      if (mounted && !quiet) setState(() => _loading = false);
    }
  }

  /// Waiting on one method → back to the review step to pick another.
  void _changeMethod() {
    _poll?.cancel();
    setState(() {
      _purchase = null;
      _error = null;
      _step = _steps.length - 1;
    });
  }

  Future<void> _pickTime() async {
    final now = _now;
    final initial = _sendAt ?? now.add(const Duration(days: 1));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
      helpText: 'Когда отправить',
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        _sendAt ?? DateTime(now.year, now.month, now.day, 9),
      ),
      helpText: 'Время отправки',
    );
    if (time == null || !mounted) return;
    setState(
      () => _sendAt = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      ),
    );
  }

  GiftCardPreview get _preview => GiftCardPreview(
    amount: _amount,
    background: _background,
    occasion: _occasion,
    recipientName: _recipientName.text,
  );

  @override
  Widget build(BuildContext context) {
    final p = _purchase;
    return PopScope(
      // System back walks back through the steps.
      canPop: p != null || _step == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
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
                onBack: p == null ? _back : null,
              ),
              if (p == null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: StepHeader(
                    key: const Key('gift-steps'),
                    current: _step + 1,
                    total: _steps.length,
                    label:
                        '${_step + 1} из ${_steps.length} · '
                        '${_steps[_step]}',
                  ),
                ),
              Expanded(
                child: p == null
                    ? KeyedSubtree(
                        key: const ValueKey('gift-wizard'),
                        child: _wizard(),
                      )
                    : p.paid
                    ? _Done(
                        purchase: p,
                        message: _withMessage ? _message.text.trim() : '',
                        preview: GiftCardPreview(
                          amount: p.amount,
                          background: _background,
                          occasion: _occasion,
                          recipientName: _recipientName.text,
                        ),
                      )
                    : _waiting(p),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget get _nextButton => BrandButton(
    key: Key(_step == _steps.length - 1 ? 'gift-pay' : 'gift-next'),
    label: _step == _steps.length - 1 ? _payLabel : 'Далее',
    loading: _loading,
    onPressed: _stepReady ? _next : null,
  );

  String get _payLabel {
    final m = _payMethod;
    final sum = formatMoney(_amount);
    if (m == null) return 'Оплатить $sum';
    if (m.isCard) return 'Оплатить $sum картой';
    if (m.isKaspi) return 'Оплатить $sum через Kaspi';
    return 'Оплатить $sum · ${m.name}';
  }

  /// The step scrolls; the button stays pinned above the home indicator
  /// (and the keyboard). With large text a pinned bar would eat the screen,
  /// so the button ends the list instead.
  Widget _wizard() {
    final pinned = MediaQuery.textScalerOf(context).scale(10) / 10 <= 1.3;
    final reduce = Motion.reduced(context);
    final body = AnimatedSwitcher(
      duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
      transitionBuilder: (child, a) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(
            begin: const Offset(0.04, 0),
            end: Offset.zero,
          ).animate(a),
          child: child,
        ),
      ),
      child: KeyedSubtree(
        key: ValueKey(_step),
        child: _stepList(withButton: !pinned),
      ),
    );
    if (!pinned) return body;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: body),
        DecoratedBox(
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: _nextButton,
            ),
          ),
        ),
      ],
    );
  }

  Widget _stepList({required bool withButton}) {
    final children = switch (_step) {
      0 => _designStep(),
      1 => _recipientStep(),
      _ => _reviewStep(),
    };
    return ListView(
      key: Key('gift-step-$_step'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _preview,
        const SizedBox(height: AppSpacing.section),
        ...children,
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            _error!,
            style: AppType.subhead.copyWith(color: AppColors.error),
          ),
        ],
        if (withButton) ...[
          const SizedBox(height: AppSpacing.section),
          _nextButton,
        ],
      ],
    );
  }

  // ── Step 1 ────────────────────────────────────────────────────────────

  List<Widget> _designStep() {
    final d = _designs;
    return [
      if (d != null && d.occasions.isNotEmpty) ...[
        SectionCard(
          title: 'Повод',
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final o in d.occasions)
                  BrandChip(
                    key: Key('gift-occasion-${o.id}'),
                    label: o.title,
                    selected: o.id == _occasion?.id,
                    onTap: () => setState(() => _occasion = o),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.section),
      ],
      if (d != null && d.backgrounds.isNotEmpty) ...[
        SectionCard(
          title: 'Фон',
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final b in d.backgrounds)
                  _Swatch(
                    key: Key('gift-bg-${b.id}'),
                    background: b,
                    selected: b.id == _background?.id,
                    onTap: () => setState(() => _background = b),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.section),
      ],
      if (_designsFailed) ...[
        TextButton.icon(
          onPressed: _loadDesigns,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Не загрузились дизайны — повторить'),
        ),
        const SizedBox(height: AppSpacing.md),
      ],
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
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Действует 12 месяцев, тратится на любые товары YO market.',
            style: AppType.footnote.copyWith(
              color: AppColors.navyMuted,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    ];
  }

  // ── Step 2 ────────────────────────────────────────────────────────────

  InputDecoration _field(String label, {String? hint, String? helper}) =>
      InputDecoration(
        labelText: label,
        hintText: hint,
        helperText: helper,
        helperMaxLines: 4,
        counterText: '',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      );

  List<Widget> _recipientStep() {
    final byPhone = _to == _To.phone;
    return [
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
                selected: !byPhone,
                onTap: () => setState(() => _to = _To.link),
              ),
              BrandChip(
                key: const Key('gift-to-phone'),
                label: 'По номеру телефона',
                selected: byPhone,
                onTap: () => setState(() => _to = _To.phone),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          if (byPhone)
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
              decoration: _field(
                'Номер получателя',
                hint: '701 234 56 78',
                helper:
                    'Есть приложение — подарок придёт в него, нет — '
                    'ссылка в WhatsApp или по SMS',
              ).copyWith(
                prefixText: '+7 ',
                errorText: _toSelf
                    ? 'Это ваш номер — подарить себе нельзя'
                    : null,
              ),
            )
          else
            Text(
              'После оплаты получите ссылку и код — отправьте их в '
              'WhatsApp, Telegram или как удобно.',
              style: AppType.subhead.copyWith(color: AppColors.navyMuted),
            ),
          const SizedBox(height: AppSpacing.section),
          TextField(
            key: const Key('gift-recipient-name'),
            controller: _recipientName,
            textCapitalization: TextCapitalization.words,
            maxLength: 30,
            onChanged: (_) => setState(() {}),
            style: AppType.body,
            decoration: _field('Имя получателя', hint: 'Асель'),
          ),
          const SizedBox(height: AppSpacing.sm),
          TextField(
            key: const Key('gift-sender-name'),
            controller: _senderName,
            textCapitalization: TextCapitalization.words,
            maxLength: 30,
            style: AppType.body,
            decoration: _field('От кого', hint: 'Ваше имя'),
          ),
        ],
      ),
      const SizedBox(height: AppSpacing.section),
      if (_withMessage)
        SectionCard(
          title: 'Поздравление',
          children: [
            TextField(
              key: const Key('gift-message'),
              controller: _message,
              maxLength: 120,
              maxLines: 3,
              minLines: 2,
              autofocus: true,
              style: AppType.body,
              textCapitalization: TextCapitalization.sentences,
              decoration: _field('Текст', hint: 'Пусть малыш растёт здоровым!'),
            ),
          ],
        )
      else
        ProfileMenuGroup(
          children: [
            ProfileMenuRow(
              key: const Key('gift-add-message'),
              icon: Icons.edit_note_rounded,
              title: 'Добавить поздравление',
              onTap: () => setState(() => _withMessage = true),
            ),
          ],
        ),
      if (byPhone) ...[
        const SizedBox(height: AppSpacing.section),
        SectionCard(
          title: 'Когда отправить',
          children: [
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                BrandChip(
                  key: const Key('gift-when-now'),
                  label: 'Сразу после оплаты',
                  selected: _sendAt == null,
                  onTap: () => setState(() => _sendAt = null),
                ),
                BrandChip(
                  key: const Key('gift-when-later'),
                  label: _sendAt == null
                      ? 'Выбрать время'
                      : formatSendAt(_sendAt!),
                  selected: _sendAt != null,
                  onTap: _pickTime,
                ),
              ],
            ),
            if (!_sendAtValid) ...[
              const SizedBox(height: AppSpacing.sm),
              Text(
                'Это время уже прошло — выберите другое.',
                style: AppType.footnote.copyWith(color: AppColors.error),
              ),
            ],
          ],
        ),
      ],
    ];
  }

  // ── Step 3 ────────────────────────────────────────────────────────────

  List<Widget> _reviewStep() {
    final phone = _recipientPhone;
    final name = _trimmed(_recipientName);
    final from = _trimmed(_senderName);
    final message = _withMessage ? _trimmed(_message) : null;
    return [
      SectionCard(
        key: const Key('gift-review'),
        title: 'Проверьте подарок',
        children: [
          _ReviewRow(label: 'Сумма', value: formatMoney(_amount)),
          if (_occasion != null)
            _ReviewRow(label: 'Повод', value: _occasion!.title),
          _ReviewRow(
            label: 'Кому',
            value: [
              ?name,
              phone == null ? 'ссылкой, отправите сами' : _phoneLabel(phone),
            ].join(', '),
          ),
          if (phone != null)
            _ReviewRow(
              label: 'Когда',
              value: _sendAt == null
                  ? 'Сразу после оплаты'
                  : formatSendAt(_sendAt!),
            ),
          if (from != null) _ReviewRow(label: 'От кого', value: from),
          if (message != null)
            _ReviewRow(label: 'Поздравление', value: '«$message»'),
        ],
      ),
      const SizedBox(height: AppSpacing.md),
      Text(
        phone == null
            ? 'После оплаты появятся ссылка и код для отправки.'
            : 'Получатель получит ссылку в WhatsApp или по SMS. Код вам не '
                  'покажем — подарок увидит только он.',
        style: AppType.footnote.copyWith(
          color: AppColors.navyMuted,
          fontWeight: FontWeight.w400,
        ),
      ),
      const SizedBox(height: AppSpacing.section),
      _paymentCard(),
    ];
  }

  Widget _paymentCard() {
    final methods = _methods;
    final current = _payMethod;
    return SectionCard(
      key: const Key('gift-payment'),
      title: 'Оплата',
      children: [
        if (methods == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (methods.isEmpty) ...[
          Text(
            'Онлайн-оплата сейчас недоступна.',
            style: AppType.subhead.copyWith(color: AppColors.navyMuted),
          ),
          TextButton(
            key: const Key('gift-payment-retry'),
            onPressed: _loadMethods,
            child: const Text('Повторить'),
          ),
        ] else ...[
          for (final m in methods)
            PaymentMethodOption(
              method: m,
              selected: m.code == _payCode,
              onTap: _loading ? null : () => setState(() => _payCode = m.code),
            ),
          if (current != null) ...[
            const SizedBox(height: AppSpacing.sm),
            Text(
              current.isCard
                  ? 'Откроется защищённая страница банка. Сертификат будет '
                        'готов сразу после оплаты.'
                  : current.isKaspi
                  ? 'Откроется Kaspi — оплатите сумму сертификата и '
                        'вернитесь в приложение.'
                  : 'Менеджер подтвердит оплату.',
              key: const Key('gift-payment-hint'),
              style: AppType.footnote.copyWith(
                color: AppColors.navyMuted,
                fontWeight: FontWeight.w400,
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _waiting(GiftCardPurchase p) {
    final m = _payMethod;
    final card = m?.isCard ?? false;
    final where = card ? 'банка' : (m?.name ?? 'Kaspi');
    final url = _payUrl(p);
    return ListView(
      key: const Key('gift-waiting'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _preview,
        const SizedBox(height: AppSpacing.section),
        Text(
          card ? 'Ждём оплату картой' : 'Ждём оплату в ${m?.name ?? 'Kaspi'}',
          textAlign: TextAlign.center,
          style: AppType.title2,
        ),
        const SizedBox(height: 4),
        Text(
          'Оплатите ${formatMoney(p.amount > 0 ? p.amount : _amount)} на '
          'открывшейся странице $where и вернитесь сюда — проверим сами.',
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
        if (url != null)
          TextButton(
            key: const Key('gift-reopen'),
            onPressed: () => _open(url),
            child: Text(
              card ? 'Открыть страницу банка ещё раз' : 'Открыть $where ещё раз',
            ),
          ),
        if ((_methods?.length ?? 0) > 1)
          TextButton(
            key: const Key('gift-change-method'),
            onPressed: _loading ? null : _changeMethod,
            child: const Text('Выбрать другой способ оплаты'),
          ),
      ],
    );
  }
}

/// Paid: share the link / code, or «sent to +7 …».
class _Done extends StatelessWidget {
  const _Done({
    required this.purchase,
    required this.message,
    required this.preview,
  });

  final GiftCardPurchase purchase;
  final String message;
  final Widget preview;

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
        preview,
        const SizedBox(height: AppSpacing.section),
        Text(
          byLink
              ? 'Отправьте подарок'
              : p.status == 'scheduled'
              ? 'Подарок запланирован'
              : 'Подарок отправлен',
          textAlign: TextAlign.center,
          style: AppType.title2,
        ),
        const SizedBox(height: 4),
        Text(
          byLink
              ? 'По ссылке получатель откроет приложение с уже введённым '
                    'кодом.'
              : p.status == 'scheduled'
              ? 'Отправим на ${p.recipientLabel ?? 'номер'} в выбранное '
                    'время. Сумма появится у получателя после активации.'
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

class _ReviewRow extends StatelessWidget {
  const _ReviewRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppType.footnote.copyWith(
              color: AppColors.navyMuted,
              fontWeight: FontWeight.w400,
            ),
          ),
          Text(value, style: AppType.body),
        ],
      ),
    );
  }
}

/// Background choice: a 44 pt gradient circle, ringed when selected.
class _Swatch extends StatelessWidget {
  const _Swatch({
    super.key,
    required this.background,
    required this.selected,
    required this.onTap,
  });

  final GiftBackground background;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Фон ${background.label}',
      excludeSemantics: true,
      child: PressableScale(
        onTap: onTap,
        scale: 0.9,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: AppSpacing.minTouch + 4,
          height: AppSpacing.minTouch + 4,
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? AppColors.brandRed : Colors.transparent,
              width: 2,
            ),
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [background.start, background.end],
              ),
            ),
            child: selected
                ? Icon(
                    Icons.check_rounded,
                    size: 20,
                    color: background.lightText
                        ? AppColors.surface
                        : AppColors.ink,
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

/// «+7 701 234 56 78».
String _phoneLabel(String p) {
  final d = p.replaceAll(RegExp(r'\D'), '');
  if (d.length != 11) return p;
  return '+7 ${d.substring(1, 4)} ${d.substring(4, 7)} '
      '${d.substring(7, 9)} ${d.substring(9)}';
}
