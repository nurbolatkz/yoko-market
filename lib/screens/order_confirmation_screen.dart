import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/checkout_estimate.dart';
import '../providers/auth_provider.dart';
import '../services/checkout_api.dart';
import '../theme/app_theme.dart';
import '../widgets/push/push_prompt.dart';
import '../widgets/ui/celebration.dart';
import 'orders_screen.dart';

class OrderConfirmationScreen extends StatefulWidget {
  const OrderConfirmationScreen({
    super.key,
    required this.result,
    this.expectedTotal,
    this.paymentMethods = const [],
    this.api,
  });

  final PlaceOrderResult result;
  final int? expectedTotal;
  final List<PaymentMethod> paymentMethods;
  final CheckoutApi? api;

  @override
  State<OrderConfirmationScreen> createState() =>
      _OrderConfirmationScreenState();
}

class _OrderConfirmationScreenState extends State<OrderConfirmationScreen>
    with WidgetsBindingObserver {
  late final CheckoutApi _api = widget.api ?? CheckoutApi();
  bool _paying = false;
  String? _payError;
  String? _paymentStatus;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _cardMethods.isNotEmpty) {
      _checkPaymentStatus();
    }
  }

  Future<void> _checkPaymentStatus() async {
    if (widget.result.id.isEmpty) return;
    final token = await context.read<AuthProvider>().getAccessToken();
    if (!mounted || token == null) return;
    try {
      final status = await _api.getOrderStatus(
        token: token,
        orderId: widget.result.id,
      );
      if (!mounted) return;
      if (status == 'payment_received' || status == 'confirmed') {
        setState(() => _paymentStatus = status);
      }
    } catch (_) {
      // ignore — user can check orders screen manually
    }
  }

  List<PaymentMethod> get _cardMethods => widget.paymentMethods
      .where((m) => m.code == 'freedompay')
      .toList();

  Future<void> _onPayWithCard(PaymentMethod method) async {
    if (_paying) return;
    setState(() {
      _paying = true;
      _payError = null;
    });
    try {
      final token = await context.read<AuthProvider>().getAccessToken();
      if (!mounted) return;
      if (token == null) {
        setState(() {
          _paying = false;
          _payError = 'Сессия истекла. Войдите снова.';
        });
        return;
      }
      final url = await _api.paymentInit(
        token: token,
        orderId: widget.result.id,
      );
      if (!mounted) return;
      final uri = Uri.parse(url);
      if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
        setState(() => _payError = 'Не удалось открыть страницу оплаты.');
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _payError = 'Не удалось инициировать оплату. Попробуйте позже.');
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final priceAdjusted = widget.expectedTotal != null &&
        widget.expectedTotal != widget.result.total;

    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: ConfettiBurst(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Spacer(),
                const Center(
                  child: SuccessCheck(key: Key('confirm-check')),
                ),
                const PushAskOnce(),
                const SizedBox(height: 24),
                Text(
                  'Заказ оформлен',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '№ ${widget.result.orderNumber}',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleMedium?.copyWith(
                    color: AppColors.navyMuted,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 20),
                _AmountCard(
                  total: widget.result.total,
                  priceAdjusted: priceAdjusted,
                ),
                if (_paymentStatus != null) ...[
                  const SizedBox(height: 12),
                  _PaymentSuccessBanner(status: _paymentStatus!),
                ],
                if (_cardMethods.isNotEmpty && _paymentStatus == null) ...[
                  const SizedBox(height: 16),
                  for (final m in _cardMethods) ...[
                    _FreedomPayButton(
                      method: m,
                      paying: _paying,
                      onPay: () => _onPayWithCard(m),
                    ),
                    if (m.testCard != null) ...[
                      const SizedBox(height: 8),
                      _TestCardHint(card: m.testCard!),
                    ],
                  ],
                  if (_payError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      _payError!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.brandRed,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
                const Spacer(),
                OutlinedButton(
                  key: const Key('confirm-view-orders'),
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const OrdersScreen()),
                  ),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Посмотреть заказ',
                    style: TextStyle(fontSize: 16),
                  ),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  key: const Key('confirm-done'),
                  onPressed: () =>
                      Navigator.of(context).popUntil((r) => r.isFirst),
                  style: FilledButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Готово', style: TextStyle(fontSize: 16)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Payment success banner ─────────────────────────────────────────────────────

class _PaymentSuccessBanner extends StatelessWidget {
  const _PaymentSuccessBanner({required this.status});
  final String status;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.success.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.success.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.check_circle_rounded,
              color: AppColors.success, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              status == 'confirmed'
                  ? 'Оплата принята, заказ подтверждён'
                  : 'Оплата получена — менеджер подтвердит заказ',
              style: const TextStyle(
                color: AppColors.success,
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Amount card ────────────────────────────────────────────────────────────────

class _AmountCard extends StatelessWidget {
  const _AmountCard({required this.total, required this.priceAdjusted});
  final int total;
  final bool priceAdjusted;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.cardBorder,
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (priceAdjusted) ...[
            Row(
              children: [
                const Icon(Icons.info_outline,
                    size: 14, color: AppColors.navyMuted),
                const SizedBox(width: 6),
                Text(
                  'Сумма уточнена сервером',
                  style: theme.textTheme.bodySmall
                      ?.copyWith(color: AppColors.navyMuted),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'К оплате',
                style: theme.textTheme.bodyMedium
                    ?.copyWith(color: AppColors.navyMuted),
              ),
              Text(
                '${_fmt(total)} ₸',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── FreedomPay payment button ──────────────────────────────────────────────────

class _FreedomPayButton extends StatelessWidget {
  const _FreedomPayButton({
    required this.method,
    required this.paying,
    required this.onPay,
  });
  final PaymentMethod method;
  final bool paying;
  final VoidCallback onPay;

  @override
  Widget build(BuildContext context) {
    return FilledButton.icon(
      key: Key('pay-${method.code}'),
      onPressed: paying ? null : onPay,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.brandRed,
        padding: const EdgeInsets.symmetric(vertical: 15),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      icon: paying
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: AppColors.surface,
              ),
            )
          : const Icon(Icons.credit_card_rounded, size: 20),
      label: Text(
        paying ? 'Открываем страницу…' : 'Оплатить картой',
        style: const TextStyle(fontSize: 16),
      ),
    );
  }
}

// ── Test card hint banner ──────────────────────────────────────────────────────

class _TestCardHint extends StatefulWidget {
  const _TestCardHint({required this.card});
  final TestCard card;

  @override
  State<_TestCardHint> createState() => _TestCardHintState();
}

class _TestCardHintState extends State<_TestCardHint> {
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
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3CD),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFFE08A)),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.science_outlined,
                    size: 16,
                    color: Color(0xFF856404),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Тестовая карта (режим тестирования)',
                      style: TextStyle(
                        color: Color(0xFF856404),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: const Color(0xFF856404),
                  ),
                ],
              ),
            ),
          ),
          if (_expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Column(
                children: [
                  const Divider(height: 1, color: Color(0xFFFFE08A)),
                  const SizedBox(height: 10),
                  _CardField(
                    label: 'Номер карты',
                    value: widget.card.number,
                    onCopy: () => _copy(
                      widget.card.number.replaceAll(' ', ''),
                      'Номер карты',
                    ),
                  ),
                  _CardField(
                    label: 'Срок действия',
                    value: widget.card.expiry,
                    onCopy: () => _copy(widget.card.expiry, 'Срок действия'),
                  ),
                  _CardField(
                    label: 'CVV',
                    value: widget.card.cvv,
                    onCopy: () => _copy(widget.card.cvv, 'CVV'),
                  ),
                  _CardField(
                    label: 'Имя на карте',
                    value: widget.card.name,
                    onCopy: () => _copy(widget.card.name, 'Имя'),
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
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    color: Color(0xFF856404),
                    fontSize: 11,
                  ),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    color: Color(0xFF533F03),
                    fontSize: 14,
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
            color: const Color(0xFF856404),
            visualDensity: VisualDensity.compact,
            tooltip: 'Копировать',
          ),
        ],
      ),
    );
  }
}

// ── formatter ──────────────────────────────────────────────────────────────────

String _fmt(int amount) => amount.toString().replaceAllMapped(
      RegExp(r'(\d)(?=(\d{3})+(?!\d))'),
      (m) => '${m[1]} ',
    );
