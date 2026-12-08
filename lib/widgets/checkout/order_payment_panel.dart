import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/checkout_estimate.dart';
import '../../providers/auth_provider.dart';
import '../../services/checkout_api.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../ui/brand_button.dart';

/// Opens [uri] outside the app (bank page, Kaspi). Injected in tests.
typedef UrlOpener = Future<bool> Function(Uri uri);

Future<bool> _openExternal(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

/// Where an unpaid order's payment stands, as the customer sees it.
enum OrderPayState {
  /// Nothing started yet.
  idle,

  /// The bank or Kaspi page was opened; waiting for the server to see money.
  waiting,

  /// `payment_received` or any later status.
  paid,

  /// The order was cancelled (e.g. not paid within 30 minutes).
  cancelled,
}

/// `pending_payment` → not paid; `cancelled` → gone; anything else → paid.
OrderPayState payStateOf(String status) => switch (status) {
  'pending_payment' || '' => OrderPayState.idle,
  'cancelled' => OrderPayState.cancelled,
  _ => OrderPayState.paid,
};

/// Pays an order that is waiting for payment.
///
/// The marketplace pattern: the method chosen at checkout is preselected,
/// the customer may switch to another enabled one; card opens the bank's
/// hosted page (FreedomPay) and the panel watches the order status until
/// the callback marks it paid; Kaspi opens the shop's Kaspi Pay link with
/// the amount to pay and the manager confirms the transfer.
class OrderPaymentPanel extends StatefulWidget {
  const OrderPaymentPanel({
    super.key,
    required this.orderId,
    required this.total,
    required this.methods,
    this.initialMethod,
    this.autoStart = false,
    this.api,
    this.openUrl,
    this.pollEvery = const Duration(seconds: 4),
    this.pollFor = const Duration(minutes: 15),
    this.onStateChanged,
  });

  final String orderId;
  final int total;

  /// From `/settings/delivery`; disabled ones are not offered.
  final List<PaymentMethod> methods;

  /// Code chosen at checkout.
  final String? initialMethod;

  /// Card: open the bank page right away (once), as after checkout.
  final bool autoStart;

  final CheckoutApi? api;
  final UrlOpener? openUrl;
  final Duration pollEvery;
  final Duration pollFor;
  final ValueChanged<OrderPayState>? onStateChanged;

  @override
  State<OrderPaymentPanel> createState() => _OrderPaymentPanelState();
}

class _OrderPaymentPanelState extends State<OrderPaymentPanel>
    with WidgetsBindingObserver {
  late final CheckoutApi _api = widget.api ?? CheckoutApi();
  late final List<PaymentMethod> _methods = [
    for (final m in widget.methods)
      if (m.enabled) m,
  ];
  PaymentMethod? _method;
  OrderPayState _state = OrderPayState.idle;
  bool _opening = false;
  String? _error;
  Timer? _poll;
  DateTime? _pollUntil;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _method =
        _methods.where((m) => m.code == widget.initialMethod).firstOrNull ??
        _methods.firstOrNull;
    if (widget.autoStart && (_method?.isCard ?? false)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _pay();
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poll?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Back from the bank or Kaspi: ask the server straight away.
    if (state == AppLifecycleState.resumed && _state == OrderPayState.waiting) {
      _checkStatus();
    }
  }

  void _setState(OrderPayState s) {
    if (_state == s) return;
    setState(() => _state = s);
    widget.onStateChanged?.call(s);
    if (s != OrderPayState.waiting) _poll?.cancel();
  }

  void _startPolling() {
    _pollUntil = DateTime.now().add(widget.pollFor);
    _poll?.cancel();
    _poll = Timer.periodic(widget.pollEvery, (_) {
      if (DateTime.now().isAfter(_pollUntil!)) {
        _poll?.cancel();
        return;
      }
      _checkStatus();
    });
  }

  Future<void> _checkStatus() async {
    final token = await context.read<AuthProvider>().getAccessToken();
    if (!mounted || token == null) return;
    try {
      final status = await _api.getOrderStatus(
        token: token,
        orderId: widget.orderId,
      );
      if (!mounted) return;
      final s = payStateOf(status);
      if (s != OrderPayState.idle) _setState(s);
    } catch (_) {
      // Offline for a moment — the next tick or resume asks again.
    }
  }

  Future<void> _pay() async {
    final m = _method;
    if (m == null || _opening) return;
    if (m.isCard) return _payByCard();
    return _payByLink(m);
  }

  Future<void> _payByCard() async {
    setState(() {
      _opening = true;
      _error = null;
    });
    try {
      final token = await context.read<AuthProvider>().getAccessToken();
      if (!mounted) return;
      if (token == null) {
        setState(() => _error = 'Сессия истекла. Войдите снова.');
        return;
      }
      final url = await _api.paymentInit(token: token, orderId: widget.orderId);
      if (!mounted) return;
      final opened = await (widget.openUrl ?? _openExternal)(Uri.parse(url));
      if (!mounted) return;
      if (!opened) {
        setState(() => _error = 'Не удалось открыть страницу оплаты.');
        return;
      }
      _setState(OrderPayState.waiting);
      _startPolling();
    } on DioException catch (e) {
      if (!mounted) return;
      final data = e.response?.data;
      final detail = data is Map ? data['detail'] : null;
      if (detail == 'order_not_pending') {
        // Paid already, or cancelled — the status says which.
        await _checkStatus();
        return;
      }
      setState(
        () => _error = e.response == null
            ? 'Нет подключения. Проверьте интернет и попробуйте ещё раз.'
            : 'Оплата картой сейчас недоступна. Попробуйте позже '
                  'или выберите другой способ.',
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Не удалось начать оплату. Попробуйте позже.');
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  Future<void> _payByLink(PaymentMethod m) async {
    final url = m.url;
    if (url == null) {
      // No link: the manager sends one — nothing to open.
      _setState(OrderPayState.waiting);
      _startPolling();
      return;
    }
    setState(() {
      _opening = true;
      _error = null;
    });
    final opened = await (widget.openUrl ?? _openExternal)(Uri.parse(url));
    if (!mounted) return;
    setState(() => _opening = false);
    if (!opened) {
      setState(() => _error = 'Не удалось открыть ${m.name}.');
      return;
    }
    _setState(OrderPayState.waiting);
    _startPolling();
  }

  void _copyAmount() {
    Clipboard.setData(ClipboardData(text: '${widget.total}'));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Сумма скопирована'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  String _buttonLabel(PaymentMethod m) {
    final sum = formatMoney(widget.total);
    if (_state == OrderPayState.waiting) {
      return m.isCard ? 'Оплатить снова' : 'Открыть ${m.name} ещё раз';
    }
    if (m.isCard) return 'Оплатить картой $sum';
    if (m.isKaspi) return 'Оплатить $sum в Kaspi';
    return m.url == null ? 'Понятно' : 'Оплатить $sum';
  }

  @override
  Widget build(BuildContext context) {
    switch (_state) {
      case OrderPayState.paid:
        return const _Banner(
          key: Key('pay-paid'),
          icon: Icons.check_circle_rounded,
          color: AppColors.success,
          soft: AppColors.successSoft,
          text: 'Оплата получена. Заказ передан в сборку.',
        );
      case OrderPayState.cancelled:
        return const _Banner(
          key: Key('pay-cancelled'),
          icon: Icons.cancel_rounded,
          color: AppColors.error,
          soft: AppColors.errorSoft,
          text:
              'Заказ отменён: оплата не поступила вовремя. '
              'Товары можно заказать снова.',
        );
      case OrderPayState.idle:
      case OrderPayState.waiting:
        break;
    }

    final m = _method;
    if (m == null) {
      return const _Banner(
        key: Key('pay-manager'),
        icon: Icons.support_agent_rounded,
        color: AppColors.navyMuted,
        soft: AppColors.surface,
        text: 'Менеджер свяжется с вами, подтвердит заказ и способ оплаты.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_methods.length > 1) ...[
          _MethodSwitch(
            methods: _methods,
            selected: m,
            onSelect: _opening
                ? null
                : (x) => setState(() {
                    _method = x;
                    _error = null;
                  }),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (_state == OrderPayState.waiting)
          _Banner(
            key: const Key('pay-waiting'),
            icon: Icons.hourglass_top_rounded,
            color: AppColors.warn,
            soft: AppColors.warnSoft,
            text: m.isCard
                ? 'Ждём подтверждение от банка. Если вы закрыли страницу '
                      'оплаты, нажмите «Оплатить снова».'
                : 'Ждём оплату. Менеджер проверит перевод и подтвердит '
                      'заказ — обычно до 30 минут.',
          )
        else
          Text(
            _hint(m),
            key: const Key('pay-hint'),
            style: AppType.footnote.copyWith(
              color: AppColors.navyMuted,
              fontWeight: FontWeight.w400,
              height: 1.35,
            ),
          ),
        if (!m.isCard && m.url != null) ...[
          const SizedBox(height: AppSpacing.sm),
          _AmountToPay(total: widget.total, onCopy: _copyAmount),
        ],
        const SizedBox(height: AppSpacing.md),
        BrandButton(
          key: Key('pay-${m.code}'),
          label: _buttonLabel(m),
          loading: _opening,
          onPressed: _pay,
        ),
        if (_state == OrderPayState.waiting) ...[
          const SizedBox(height: AppSpacing.xs),
          TextButton(
            key: const Key('pay-check'),
            onPressed: _checkStatus,
            child: const Text('Я оплатил — проверить'),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            _error!,
            key: const Key('pay-error'),
            textAlign: TextAlign.center,
            style: AppType.footnote.copyWith(color: AppColors.error),
          ),
        ],
        if (m.isCard && m.testCard != null) ...[
          const SizedBox(height: AppSpacing.md),
          TestCardHint(card: m.testCard!),
        ],
      ],
    );
  }

  String _hint(PaymentMethod m) {
    if (m.isCard) {
      return 'Откроем защищённую страницу банка. Visa, Mastercard. '
          'Заказ уйдёт в сборку сразу после оплаты.';
    }
    if (m.isKaspi) {
      return 'Откроем Kaspi Pay — введите сумму заказа и оплатите. '
          'Менеджер проверит перевод и подтвердит заказ.';
    }
    return 'Менеджер свяжется с вами и подтвердит оплату.';
  }
}

/// Short description under a method's name — shared with checkout.
String paymentMethodSubtitle(PaymentMethod m) {
  if (!m.enabled) return 'Временно недоступно';
  if (m.isCard) return 'Visa, Mastercard · сразу после оформления';
  if (m.isKaspi) return 'Перевод в приложении Kaspi.kz';
  return 'Подтвердит менеджер';
}

IconData paymentMethodIcon(PaymentMethod m) {
  if (m.isCard) return Icons.credit_card_rounded;
  if (m.isKaspi) return Icons.qr_code_2_rounded;
  return Icons.account_balance_wallet_rounded;
}

// ── Pieces ─────────────────────────────────────────────────────────────────────

class _MethodSwitch extends StatelessWidget {
  const _MethodSwitch({
    required this.methods,
    required this.selected,
    required this.onSelect,
  });

  final List<PaymentMethod> methods;
  final PaymentMethod selected;
  final ValueChanged<PaymentMethod>? onSelect;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.sm,
      children: [
        for (final m in methods)
          ChoiceChip(
            key: Key('pay-switch-${m.code}'),
            avatar: Icon(paymentMethodIcon(m), size: 18),
            label: Text(m.name),
            selected: m.code == selected.code,
            onSelected: onSelect == null ? null : (_) => onSelect!(m),
          ),
      ],
    );
  }
}

class _AmountToPay extends StatelessWidget {
  const _AmountToPay({required this.total, required this.onCopy});
  final int total;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(left: 14, right: 4),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadii.field),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Сумма к оплате: ${formatMoney(total)}',
              style: AppType.subhead.copyWith(color: AppColors.ink),
            ),
          ),
          IconButton(
            key: const Key('pay-copy-amount'),
            onPressed: onCopy,
            tooltip: 'Скопировать сумму',
            icon: const Icon(Icons.copy_rounded, size: 18),
            color: AppColors.navyMuted,
          ),
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    super.key,
    required this.icon,
    required this.color,
    required this.soft,
    required this.text,
  });

  final IconData icon;
  final Color color;
  final Color soft;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: soft,
        borderRadius: BorderRadius.circular(AppRadii.field),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: AppType.footnote.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Test card details while FreedomPay is in testing mode (the server sends
/// `test_card` only then). Collapsed by default.
class TestCardHint extends StatefulWidget {
  const TestCardHint({super.key, required this.card});
  final TestCard card;

  @override
  State<TestCardHint> createState() => _TestCardHintState();
}

class _TestCardHintState extends State<TestCardHint> {
  bool _expanded = false;

  void _copy(String value, String label) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label скопировано'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.card;
    return Container(
      key: const Key('pay-test-card'),
      decoration: BoxDecoration(
        color: AppColors.warnSoft,
        borderRadius: BorderRadius.circular(AppRadii.field),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(AppRadii.field),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.science_outlined,
                    size: 16,
                    color: AppColors.warn,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Тестовая карта (режим тестирования)',
                      style: AppType.footnote.copyWith(color: AppColors.warn),
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: AppColors.warn,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
              child: Column(
                children: [
                  _CardField(
                    label: 'Номер карты',
                    value: c.number,
                    onCopy: () =>
                        _copy(c.number.replaceAll(' ', ''), 'Номер карты'),
                  ),
                  _CardField(
                    label: 'Срок действия',
                    value: c.expiry,
                    onCopy: () => _copy(c.expiry, 'Срок действия'),
                  ),
                  _CardField(
                    label: 'CVV',
                    value: c.cvv,
                    onCopy: () => _copy(c.cvv, 'CVV'),
                  ),
                  _CardField(
                    label: 'Имя на карте',
                    value: c.name,
                    onCopy: () => _copy(c.name, 'Имя'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _CardField extends StatelessWidget {
  const _CardField({
    required this.label,
    required this.value,
    required this.onCopy,
  });
  final String label;
  final String value;
  final VoidCallback onCopy;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: AppType.caption.copyWith(color: AppColors.warn),
              ),
              Text(
                value,
                style: AppType.subhead.copyWith(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          onPressed: onCopy,
          icon: const Icon(Icons.copy_rounded, size: 16),
          color: AppColors.warn,
          tooltip: 'Копировать',
        ),
      ],
    );
  }
}
