import 'dart:math' show Random, max;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/checkout_estimate.dart';
import '../models/user_address.dart';
import '../providers/address_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/market_provider.dart';
import '../services/checkout_api.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/checkout/order_payment_panel.dart';
import '../widgets/checkout/promo_code_field.dart';
import '../widgets/ui/brand_button.dart';
import '../widgets/ui/brand_card.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/skeleton.dart';
import 'delivery_info_screen.dart';
import 'order_confirmation_screen.dart';
import 'orders_screen.dart';
import 'support_screen.dart';
import 'yocoin_screen.dart';

// Private sentinels used only for control-flow inside _onPlaceOrder.
class _SessionExpiredError {}

class _StockChangedError {
  const _StockChangedError(this.detail);
  final String detail;
}

// Result returned from the address bottom sheet.
class _AddrResult {
  const _AddrResult({
    required this.cityCode,
    required this.cityName,
    required this.street,
    required this.house,
    required this.aptOffice,
    required this.comment,
  });
  final String cityCode;
  final String cityName;
  final String street;
  final String house;
  final String aptOffice;
  final String comment;
}

/// «Оформление заказа» in the YO market style (client mockup 18.jpg,
/// «Оплата»): address, items, payment method, promo code, YoCoin, summary.
///
/// Every amount comes from `POST /checkout/estimate`; nothing is calculated
/// here. Payment itself happens outside the app (the manager sends a Kaspi
/// link), so payment methods are shown as information, not as a choice.
class CheckoutScreen extends StatefulWidget {
  const CheckoutScreen({super.key, this.api});

  /// Injected in tests; the real client otherwise.
  final CheckoutApi? api;

  @override
  State<CheckoutScreen> createState() => _CheckoutScreenState();
}

class _CheckoutScreenState extends State<CheckoutScreen> {
  late final CheckoutApi _api = widget.api ?? CheckoutApi();

  // ── Pre-launch gate / settings ───────────────────────────────────────────────

  bool _ordersBlocked = false;
  List<PaymentMethod> _paymentMethods = const [];

  /// Chosen payment method code; null when nothing can be chosen (no
  /// methods, or all switched off — the manager agrees payment then).
  String? _payCode;

  static const _payPref = 'checkout_payment_method';

  PaymentMethod? get _payMethod =>
      _paymentMethods.where((m) => m.code == _payCode).firstOrNull;

  /// Last used method if it is still on, else the first enabled one.
  static Future<String?> _defaultMethod(List<PaymentMethod> methods) async {
    final enabled = methods.where((m) => m.enabled).toList();
    if (enabled.isEmpty) return null;
    String? last;
    try {
      last = (await SharedPreferences.getInstance()).getString(_payPref);
    } catch (_) {}
    return enabled.where((m) => m.code == last).firstOrNull?.code ??
        enabled.first.code;
  }

  // ── Estimate state ───────────────────────────────────────────────────────────

  int _requestVersion = 0;

  /// Last estimate the server returned. Kept on screen while a new one is
  /// being calculated; ordering is allowed only when it is fresh.
  CheckoutEstimate? _estimate;
  bool _loading = true;
  bool _placing = false;
  String? _error;
  String? _stockError;

  // One UUID per checkout attempt. Kept across 401/timeout retries.
  String? _idempotencyKey;

  // ── Bonus state ──────────────────────────────────────────────────────────────

  bool _useBonus = false;

  int get _bonusBalance => context.read<AuthProvider>().user?.bonusBalance ?? 0;

  void _onToggleBonus(bool value) {
    setState(() {
      _useBonus = value;
      // Changing bonus_used alters the idempotency hash — reset so a new key
      // is generated if the user proceeds to place the order.
      _idempotencyKey = null;
    });
    _runEstimate();
  }

  // ── Promo code state ─────────────────────────────────────────────────────────

  /// Code sent with estimate/checkout. Cleared when the server rejects it.
  String? _promoCode;
  String? _promoError;

  void _onApplyPromo(String code) {
    setState(() {
      _promoCode = code;
      _promoError = null;
      _idempotencyKey = null;
    });
    _runEstimate();
  }

  void _onRemovePromo() {
    setState(() {
      _promoCode = null;
      _promoError = null;
      _idempotencyKey = null;
    });
    _runEstimate();
  }

  // ── Address state ────────────────────────────────────────────────────────────

  String _cityCode = '';
  String _cityName = '';
  String _street = '';
  String _house = '';
  String _aptOffice = '';
  String _comment = '';

  List<BranchCity> _cities = const [];
  bool _citiesLoading = false;
  String? _citiesError;

  // Assembled single-line address passed to API.
  String get _assembledAddress {
    final parts = <String>[];
    if (_cityName.isNotEmpty) parts.add('г. $_cityName');
    if (_street.isNotEmpty) parts.add(_street);
    if (_house.isNotEmpty) parts.add(_house);
    if (_aptOffice.isNotEmpty) parts.add(_aptOffice);
    if (_comment.isNotEmpty) parts.add(_comment);
    return parts.join(', ');
  }

  // ── Checkout gate ─────────────────────────────────────────────────────────────

  // Only allow checkout when:
  //   • A fresh estimate exists (none is being recalculated)
  //   • Delivery is confirmed free (explicit whitelist, server mirrors this guard)
  //   • An address has been provided
  bool get _canPlace {
    final est = _estimate;
    if (est == null || _loading) return false;
    if (_assembledAddress.isEmpty) return false;
    return est.delivery.isFree && est.orderTotal != null;
  }

  static String _newUuid() {
    final rng = Random.secure();
    final b = List<int>.generate(16, (_) => rng.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-'
        '${h.substring(16, 20)}-${h.substring(20)}';
  }

  // ── Lifecycle ─────────────────────────────────────────────────────────────────

  @override
  void initState() {
    super.initState();
    // Pre-fill from saved default address if available; fall back to legacy profile field.
    final savedDefault = context.read<AddressProvider>().defaultAddress;
    if (savedDefault != null) {
      _cityCode = savedDefault.cityCode;
      _cityName = savedDefault.cityName;
      _street = savedDefault.street;
      _house = savedDefault.house;
      _aptOffice = savedDefault.aptOffice;
      _comment = savedDefault.comment;
    } else {
      _street = context.read<AuthProvider>().user?.address ?? '';
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final settings = await _api.getCheckoutSettings();
      if (!mounted) return;
      if (!settings.ordersEnabled) {
        setState(() {
          _ordersBlocked = true;
          _loading = false;
        });
        return;
      }
      _paymentMethods = settings.paymentMethods;
      _payCode = await _defaultMethod(settings.paymentMethods);
      if (!mounted) return;
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Не удалось загрузить настройки. Проверьте подключение.';
        _loading = false;
      });
      return;
    }
    _loadCities();
    _runEstimate();
  }

  // ── Data loading ──────────────────────────────────────────────────────────────

  Future<void> _loadCities() async {
    if (_citiesLoading) return;
    setState(() {
      _citiesLoading = true;
      _citiesError = null;
    });
    try {
      final cities = await _api.getCities();
      if (!mounted) return;
      setState(() {
        _cities = cities;
        _citiesLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _citiesLoading = false;
        _citiesError = 'Не удалось загрузить города';
      });
    }
  }

  Future<void> _runEstimate() async {
    final version = ++_requestVersion;
    setState(() {
      _loading = true;
      _error = null;
      _stockError = null;
    });

    try {
      final token = await context.read<AuthProvider>().getAccessToken();
      if (!mounted || version != _requestVersion) return;

      if (token == null) {
        setState(() {
          _loading = false;
          _error = 'Сессия истекла. Войдите снова.';
        });
        return;
      }

      final items = context.read<MarketProvider>().cartItems;
      final addr = _assembledAddress;
      final promo = _promoCode;
      final result = await _api.estimate(
        token: token,
        items: items,
        address: addr.isEmpty ? null : addr,
        bonusUsed: _useBonus ? _bonusBalance : 0,
        promoCode: promo,
      );

      if (!mounted || version != _requestVersion) return;
      setState(() {
        _loading = false;
        _estimate = result;
        // A rejected code changes nothing in the totals; drop it so the
        // order is not sent with it, and say why.
        if (promo != null && result.promoError != null) {
          _promoCode = null;
          _promoError = promoErrorMessage(result.promoError!);
        }
      });
    } on DioException catch (e) {
      if (!mounted || version != _requestVersion) return;
      final detail = _detail(e);
      setState(() {
        _loading = false;
        if (_isStockError(detail)) {
          _stockError = detail;
        } else {
          _error = (e.response?.statusCode ?? 0) == 401
              ? 'Сессия истекла. Войдите снова.'
              : 'Не удалось загрузить расчёт. Проверьте подключение.';
        }
      });
    } catch (_) {
      if (!mounted || version != _requestVersion) return;
      setState(() {
        _loading = false;
        _error = 'Не удалось загрузить расчёт. Проверьте подключение.';
      });
    }
  }

  static String? _detail(DioException e) {
    final data = e.response?.data;
    final detail = data is Map ? data['detail'] : null;
    return detail is String ? detail : null;
  }

  static bool _isStockError(String? d) => const {
    'product_not_found',
    'insufficient_stock',
    'product_inactive',
    'no_valid_products',
  }.contains(d);

  // ── Address sheet ─────────────────────────────────────────────────────────────

  Future<void> _onOpenAddressSheet() async {
    final result = await showModalBottomSheet<_AddrResult>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddressSheet(
        cities: _cities,
        citiesLoading: _citiesLoading,
        citiesError: _citiesError,
        onRetryLoadCities: _loadCities,
        cityCode: _cityCode,
        cityName: _cityName,
        street: _street,
        house: _house,
        aptOffice: _aptOffice,
        comment: _comment,
      ),
    );
    if (!mounted || result == null) return;

    setState(() {
      _cityCode = result.cityCode;
      _cityName = result.cityName;
      _street = result.street;
      _house = result.house;
      _aptOffice = result.aptOffice;
      _comment = result.comment;
    });
    _runEstimate();
  }

  Future<void> _onSelectSavedAddress() async {
    final addresses = context.read<AddressProvider>().addresses;
    if (addresses.isEmpty) return;
    final selected = await showModalBottomSheet<UserAddress>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _SavedAddressPicker(addresses: addresses),
    );
    if (!mounted || selected == null) return;
    setState(() {
      _cityCode = selected.cityCode;
      _cityName = selected.cityName;
      _street = selected.street;
      _house = selected.house;
      _aptOffice = selected.aptOffice;
      _comment = selected.comment;
    });
    _runEstimate();
  }

  // ── Place order ───────────────────────────────────────────────────────────────

  Future<void> _onPlaceOrder() async {
    if (_placing || !_canPlace) return;

    _idempotencyKey ??= _newUuid();
    final idemKey = _idempotencyKey!;

    setState(() => _placing = true);

    final authProvider = context.read<AuthProvider>();
    final marketProvider = context.read<MarketProvider>();
    final items = marketProvider.cartItems;
    final snapshot = items
        .map((ci) => MapEntry(ci.product.id, ci.quantity))
        .toList();
    // Snapshot address, bonus and promo at place-time so retries are
    // idempotent. Using bonusApplied (server-confirmed) rather than
    // _bonusBalance keeps the request hash stable even if the balance changed.
    final address = _assembledAddress;
    final confirmedTotal = _estimate!.orderTotal;
    final bonusToApply = _estimate!.bonusApplied;
    final promo = _promoCode;
    final payCode = _payCode;

    try {
      String? token = await authProvider.getAccessToken();
      if (!mounted) return;

      PlaceOrderResult result;
      try {
        if (token == null) {
          token = await authProvider.ensureFreshToken();
          if (!mounted) return;
          if (token == null) throw _SessionExpiredError();
        }
        result = await _api.placeOrder(
          token: token,
          items: items,
          address: address,
          idempotencyKey: idemKey,
          confirmedTotal: confirmedTotal,
          bonusUsed: bonusToApply,
          promoCode: promo,
          paymentMethod: payCode,
        );
      } on DioException catch (e) {
        if (!mounted) return;
        final status = e.response?.statusCode ?? 0;
        final detail = _detail(e);
        if (status == 401) {
          final fresh = await authProvider.ensureFreshToken();
          if (!mounted) return;
          if (fresh == null) throw _SessionExpiredError();
          result = await _api.placeOrder(
            token: fresh,
            items: items,
            address: address,
            idempotencyKey: idemKey,
            confirmedTotal: confirmedTotal,
            bonusUsed: bonusToApply,
            promoCode: promo,
            paymentMethod: payCode,
          );
        } else if (status == 503 &&
            (detail == 'b2c_orders_unavailable' ||
                detail == 'orders_disabled')) {
          if (mounted) setState(() => _ordersBlocked = true);
          return;
        } else if (_isStockError(detail)) {
          throw _StockChangedError(detail ?? '');
        } else {
          rethrow;
        }
      }

      if (!mounted) return;

      marketProvider.clearOrderedItems(snapshot);
      _idempotencyKey = null;
      if (payCode != null) {
        SharedPreferences.getInstance()
            .then((p) => p.setString(_payPref, payCode))
            .ignore();
      }

      // Auto-save the address if it isn't already in the saved address book.
      if (_cityCode.isNotEmpty || _street.isNotEmpty) {
        final addrProvider = context.read<AddressProvider>();
        if (addrProvider.isLoaded) {
          final alreadySaved = addrProvider.addresses.any(
            (a) =>
                a.cityCode == _cityCode &&
                a.street == _street &&
                a.house == _house,
          );
          if (!alreadySaved) {
            final freshToken = await authProvider.getAccessToken();
            if (!mounted) return;
            if (freshToken != null) {
              addrProvider
                  .add(
                    freshToken,
                    UserAddress(
                      id: '',
                      cityCode: _cityCode,
                      cityName: _cityName,
                      street: _street,
                      house: _house,
                      aptOffice: _aptOffice,
                      comment: _comment,
                      isDefault: addrProvider.addresses.isEmpty,
                    ),
                  )
                  .ignore();
            }
          }
        }
      }

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => OrderConfirmationScreen(
            result: result,
            expectedTotal: confirmedTotal,
            paymentMethods: _paymentMethods,
            paymentMethod: payCode,
          ),
        ),
      );
    } on PendingOrderException catch (p) {
      if (!mounted) return;
      _showPendingOrderDialog(p.orderNumber, p.total, p.order);
    } on PriceChangedException catch (p) {
      if (!mounted) return;
      _idempotencyKey = null;
      final fresh = p.newEstimate;
      if (fresh != null) {
        setState(() => _estimate = fresh);
      } else {
        await _runEstimate();
        if (!mounted) return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Цены изменились — проверьте новый расчёт и повторите.',
          ),
          duration: Duration(seconds: 4),
        ),
      );
    } on _StockChangedError catch (e) {
      if (!mounted) return;
      await _runEstimate();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_stockMessage(e.detail))));
    } on _SessionExpiredError {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Сессия истекла. Войдите снова.')),
      );
    } on DioException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_placeErrorMessage(e))));
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Не удалось оформить заказ. Попробуйте позже.'),
        ),
      );
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  /// What went wrong, in the shopper's words. The cart is never lost.
  static String _placeErrorMessage(DioException e) {
    if (e.response == null) {
      return 'Нет подключения. Корзина сохранена — повторите попытку.';
    }
    return switch (_detail(e)) {
      'address_required' => 'Укажите адрес доставки.',
      'request_in_progress' =>
        'Заказ уже оформляется — подождите несколько секунд.',
      'invalid_payment_method' || 'payment_method_disabled' =>
        'Этот способ оплаты сейчас недоступен — выберите другой.',
      'empty_cart' || 'items_required' => 'Корзина пуста.',
      _ =>
        (e.response?.statusCode ?? 0) >= 500
            ? 'Сервер временно недоступен. Корзина сохранена — '
                  'попробуйте через минуту.'
            : 'Не удалось оформить заказ. Проверьте корзину и попробуйте '
                  'ещё раз.',
    };
  }

  static String _stockMessage(String detail) => switch (detail) {
    'insufficient_stock' =>
      'Остатки изменились — уменьшите количество в корзине.',
    'product_inactive' => 'Один из товаров больше не продаётся.',
    'product_not_found' => 'Один из товаров был снят с продажи.',
    _ => 'Состав заказа изменился — проверьте корзину.',
  };

  Future<void> _cancelPendingAndRetry() async {
    final auth = context.read<AuthProvider>();
    setState(() => _placing = true);
    try {
      final token = await auth.getAccessToken();
      if (token == null) return;
      await _api.cancelPendingOrder(token: token);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Не удалось отменить заказ. Попробуйте ещё раз.'),
        ),
      );
      return;
    } finally {
      if (mounted) setState(() => _placing = false);
    }
    if (!mounted) return;
    _idempotencyKey = null;
    await _onPlaceOrder();
  }

  void _showPendingOrderDialog(
    String orderNumber,
    int total, [
    PlaceOrderResult? order,
  ]) {
    final which = orderNumber.isEmpty
        ? 'У вас уже есть заказ, который ожидает оплаты.'
        : 'Заказ № $orderNumber на сумму ${formatMoney(total)} ожидает оплаты.';
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Уже есть активный заказ'),
        content: Text(
          '$which\n\nОплатите его или отмените, чтобы оформить этот. '
          'Корзина сохранится.',
        ),
        actions: [
          TextButton(
            key: const Key('pending-cancel'),
            style: TextButton.styleFrom(foregroundColor: AppColors.navyMuted),
            onPressed: () {
              Navigator.pop(ctx);
              _cancelPendingAndRetry();
            },
            child: const Text('Отменить его'),
          ),
          TextButton(
            key: const Key('pending-open'),
            style: TextButton.styleFrom(foregroundColor: AppColors.brandRed),
            onPressed: () {
              Navigator.pop(ctx);
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => order != null && order.id.isNotEmpty
                      ? OrderConfirmationScreen(
                          result: order,
                          paymentMethods: _paymentMethods,
                          paymentMethod: _payCode,
                        )
                      : const OrdersScreen(),
                ),
              );
            },
            child: const Text('Оплатить его'),
          ),
        ],
      ),
    );
  }

  // ── Build ──────────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final est = _estimate;
    final showBar =
        !_ordersBlocked && _stockError == null && _error == null && est != null;
    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Header(),
            Expanded(child: _buildBody(context)),
          ],
        ),
      ),
      bottomNavigationBar: showBar
          ? _BottomBar(
              estimate: est,
              onPlaceOrder: _onPlaceOrder,
              placing: _placing,
              canPlace: _canPlace,
              recalculating: _loading,
              hasAddress: _assembledAddress.isNotEmpty,
              payByCard: _payMethod?.isCard ?? false,
            )
          : null,
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_ordersBlocked) return const _OrdersBlockedView();

    if (_stockError != null) {
      return _StockErrorView(
        errorCode: _stockError!,
        onBack: () => Navigator.pop(context),
      );
    }

    if (_error != null) {
      return _ErrorView(
        message: _error!,
        onRetry: _paymentMethods.isEmpty && _estimate == null
            ? _start
            : _runEstimate,
      );
    }

    final est = _estimate;
    if (est == null) return const _CheckoutSkeleton();

    final auth = context.watch<AuthProvider>();
    final phone = auth.user?.phone ?? '';
    final hasSaved = context.watch<AddressProvider>().addresses.isNotEmpty;

    return ListView(
      key: const Key('checkout-list'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _DeliveryCard(
          phone: phone,
          address: _assembledAddress,
          onEditAddress: _onOpenAddressSheet,
          citiesLoading: _citiesLoading,
          onSelectSaved: hasSaved ? _onSelectSavedAddress : null,
        ),
        const SizedBox(height: AppSpacing.md),
        _ItemsCard(items: est.items),
        const SizedBox(height: AppSpacing.md),
        _PaymentCard(
          methods: _paymentMethods,
          selected: _payCode,
          onSelect: _placing ? null : (code) => setState(() => _payCode = code),
        ),
        const SizedBox(height: AppSpacing.md),
        BrandCard(
          title: 'Промокод',
          child: PromoCodeField(
            key: const Key('checkout-promo'),
            appliedCode: _promoCode != null && est.promoError == null
                ? _promoCode
                : null,
            discount: est.promoDiscount,
            error: _promoError,
            busy: _loading,
            onApply: _onApplyPromo,
            onRemove: _onRemovePromo,
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        _YoCoinCard(
          bonusBalance: _bonusBalance,
          useBonus: _useBonus,
          onToggle: _loading ? null : _onToggleBonus,
          bonusApplied: est.bonusApplied,
        ),
        const SizedBox(height: AppSpacing.md),
        _SummaryCard(estimate: est),
      ],
    );
  }
}

// ── Header ─────────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: ConstrainedBox(
        // Grows for a two-line title at large text sizes.
        constraints: const BoxConstraints(minHeight: 52),
        child: Row(
          children: [
            IconButton(
              tooltip: 'Назад',
              icon: const Icon(Icons.arrow_back_ios_new_rounded),
              color: AppColors.ink,
              onPressed: () => Navigator.of(context).maybePop(),
            ),
            const Expanded(
              child: Text(
                'Оформление заказа',
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: AppColors.ink,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  height: 1.15,
                ),
              ),
            ),
            // Balances the back button so the title stays centred.
            const SizedBox(width: 48),
          ],
        ),
      ),
    );
  }
}

// ── Skeleton ───────────────────────────────────────────────────────────────────

class _CheckoutSkeleton extends StatelessWidget {
  const _CheckoutSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      key: const Key('checkout-skeleton'),
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: const [
        Skeleton(height: 132, radius: AppRadii.card),
        SizedBox(height: AppSpacing.md),
        Skeleton(height: 168, radius: AppRadii.card),
        SizedBox(height: AppSpacing.md),
        Skeleton(height: 96, radius: AppRadii.card),
        SizedBox(height: AppSpacing.md),
        Skeleton(height: 140, radius: AppRadii.card),
      ],
    );
  }
}

// ── Delivery card ──────────────────────────────────────────────────────────────

class _DeliveryCard extends StatelessWidget {
  const _DeliveryCard({
    required this.phone,
    required this.address,
    required this.onEditAddress,
    required this.citiesLoading,
    this.onSelectSaved,
  });

  final String phone;
  final String address;
  final VoidCallback onEditAddress;
  final bool citiesLoading;
  final VoidCallback? onSelectSaved;

  @override
  Widget build(BuildContext context) {
    final empty = address.isEmpty;
    return BrandCard(
      title: 'Доставка',
      trailing: TextButton(
        key: const Key('checkout-delivery-terms'),
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const DeliveryInfoScreen()),
        ),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.navyMuted,
          minimumSize: const Size(48, 40),
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
        child: const Text(
          'Условия',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Address — the mockup's rounded «Адрес» field; opens the form.
          Material(
            color: empty ? AppColors.peachSoft : AppColors.peachBottom,
            borderRadius: AppRadii.inputBorder,
            child: InkWell(
              key: const Key('checkout-address'),
              borderRadius: AppRadii.inputBorder,
              onTap: onEditAddress,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
                child: Row(
                  children: [
                    const Icon(
                      Icons.location_on_rounded,
                      size: 22,
                      color: AppColors.brandOrange,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Адрес доставки',
                            style: TextStyle(
                              color: AppColors.navyMuted,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            empty ? 'Укажите адрес' : address,
                            style: TextStyle(
                              color: empty ? AppColors.brandRed : AppColors.ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    if (citiesLoading)
                      const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.brandOrange,
                        ),
                      )
                    else
                      Text(
                        empty ? 'Добавить' : 'Изменить',
                        style: const TextStyle(
                          color: AppColors.brandRed,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          if (onSelectSaved != null)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('checkout-saved-addresses'),
                onPressed: onSelectSaved,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.brandRed,
                  minimumSize: const Size(48, 44),
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                ),
                icon: const Icon(Icons.bookmarks_outlined, size: 18),
                label: const Text(
                  'Выбрать из сохранённых',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ),
          if (phone.isNotEmpty) ...[
            SizedBox(height: onSelectSaved != null ? 0 : AppSpacing.md),
            Semantics(
              label: 'Телефон получателя $phone',
              excludeSemantics: true,
              child: Row(
                children: [
                  const Icon(
                    Icons.phone_rounded,
                    size: 18,
                    color: AppColors.navyMuted,
                  ),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      phone,
                      key: const Key('checkout-phone'),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.fade,
                      style: const TextStyle(
                        color: AppColors.ink,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Items card ─────────────────────────────────────────────────────────────────

class _ItemsCard extends StatelessWidget {
  const _ItemsCard({required this.items});
  final List<EstimateItem> items;

  @override
  Widget build(BuildContext context) {
    return BrandCard(
      title: 'Товары · ${items.length}',
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
      child: Column(
        children: [
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.border),
            _ItemRow(item: items[i]),
          ],
        ],
      ),
    );
  }
}

class _ItemRow extends StatelessWidget {
  const _ItemRow({required this.item});
  final EstimateItem item;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              item.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.ink,
                fontSize: 14,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatMoney(item.lineTotal),
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (item.qty > 1)
                Text(
                  '${item.qty} × ${formatMoney(item.serverPrice)}',
                  style: const TextStyle(
                    color: AppColors.navyMuted,
                    fontSize: 12.5,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Payment card ───────────────────────────────────────────────────────────────

/// Methods from `/settings/delivery`. One is preselected (last used, else
/// the first enabled); switched-off ones are hidden. The choice
/// goes to `POST /checkout` as `payment_method` and decides what happens
/// after the order: card opens the bank page, Kaspi opens Kaspi Pay.
class _PaymentCard extends StatelessWidget {
  const _PaymentCard({
    required this.methods,
    required this.selected,
    required this.onSelect,
  });
  final List<PaymentMethod> methods;
  final String? selected;
  final ValueChanged<String>? onSelect;

  @override
  Widget build(BuildContext context) {
    final current = methods.where((m) => m.code == selected).firstOrNull;
    final String hint;
    if (current == null) {
      hint =
          'Онлайн-оплата сейчас недоступна. Менеджер свяжется с вами и '
          'подтвердит заказ и способ оплаты.';
    } else if (current.isCard) {
      hint =
          'После оформления откроется защищённая страница банка. '
          'Заказ уйдёт в сборку сразу после оплаты.';
    } else if (current.isKaspi) {
      hint =
          'После оформления откроем Kaspi Pay — оплатите сумму заказа. '
          'Менеджер проверит перевод и подтвердит заказ.';
    } else {
      hint = 'Менеджер свяжется с вами и подтвердит оплату.';
    }

    return BrandCard(
      title: 'Оплата',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Switched off on the server → not offered at all.
          for (final m in methods.where((m) => m.enabled))
            _PaymentOption(
              method: m,
              selected: m.code == selected,
              onTap: m.enabled && onSelect != null
                  ? () => onSelect!(m.code)
                  : null,
            ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            hint,
            key: const Key('payment-hint'),
            style: const TextStyle(
              color: AppColors.navyMuted,
              fontSize: 13,
              height: 1.3,
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentOption extends StatelessWidget {
  const _PaymentOption({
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

// ── YoCoin card ───────────────────────────────────────────────────────────────

class _YoCoinCard extends StatelessWidget {
  const _YoCoinCard({
    required this.bonusBalance,
    required this.useBonus,
    required this.onToggle,
    required this.bonusApplied,
  });

  final int bonusBalance;
  final bool useBonus;

  /// Null while an estimate is running.
  final ValueChanged<bool>? onToggle;
  final int bonusApplied;

  @override
  Widget build(BuildContext context) {
    final hasBalance = bonusBalance > 0;
    return BrandCard(
      title: 'Бонусы YoCoin',
      trailing: TextButton(
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const YoCoinScreen()),
        ),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.navyMuted,
          minimumSize: const Size(48, 40),
          padding: const EdgeInsets.symmetric(horizontal: 8),
        ),
        child: const Text(
          'Как это работает',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      child: !hasBalance
          ? const Text(
              'Бонусов пока нет — они начисляются за покупки.',
              style: TextStyle(color: AppColors.navyMuted, fontSize: 14),
            )
          : Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'На счёте ${formatMoney(bonusBalance)}',
                        style: const TextStyle(
                          color: AppColors.ink,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (useBonus && bonusApplied > 0)
                        Text(
                          'Спишется ${formatMoney(bonusApplied)}',
                          key: const Key('checkout-bonus-applied'),
                          style: const TextStyle(
                            color: AppColors.success,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        )
                      else
                        const Text(
                          'Списать бонусами часть заказа',
                          style: TextStyle(
                            color: AppColors.navyMuted,
                            fontSize: 13,
                          ),
                        ),
                    ],
                  ),
                ),
                Switch(
                  key: const Key('checkout-bonus-switch'),
                  value: useBonus,
                  onChanged: onToggle,
                  activeThumbColor: AppColors.surface,
                  activeTrackColor: AppColors.brandOrange,
                ),
              ],
            ),
    );
  }
}

// ── Summary card ──────────────────────────────────────────────────────────────

class _SummaryCard extends StatelessWidget {
  const _SummaryCard({required this.estimate});
  final CheckoutEstimate estimate;

  @override
  Widget build(BuildContext context) {
    final d = estimate.delivery;
    return BrandCard(
      child: Column(
        children: [
          _SummaryRow(label: 'Товары', value: formatMoney(estimate.subtotal)),
          if (estimate.promoDiscount > 0) ...[
            const SizedBox(height: AppSpacing.sm),
            _SummaryRow(
              key: const Key('summary-promo'),
              label: 'Скидка по промокоду',
              value: '−${formatMoney(estimate.promoDiscount)}',
              valueColor: AppColors.success,
            ),
          ],
          if (estimate.bonusApplied > 0) ...[
            const SizedBox(height: AppSpacing.sm),
            _SummaryRow(
              key: const Key('summary-bonus'),
              label: 'Бонусы YoCoin',
              value: '−${formatMoney(estimate.bonusApplied)}',
              valueColor: AppColors.success,
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          _SummaryRow(
            label: 'Доставка',
            value: d.isFree
                ? 'Бесплатно'
                : d.fee != null
                ? formatMoney(d.fee!)
                : 'Не рассчитана',
            valueColor: d.isFree ? AppColors.success : AppColors.ink,
          ),
          if (!d.isFree && d.shortfall > 0) ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Ещё ${formatMoney(d.shortfall)} до бесплатной доставки',
                key: const Key('summary-shortfall'),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: AppColors.brandRed,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: AppSpacing.md),
            child: Divider(height: 1, color: AppColors.border),
          ),
          _SummaryRow(
            label: estimate.orderTotal != null
                ? 'Итого к оплате'
                : 'Итого без доставки',
            value: formatMoney(estimate.orderTotal ?? estimate.itemsTotal),
            strong: true,
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    super.key,
    required this.label,
    required this.value,
    this.valueColor = AppColors.ink,
    this.strong = false,
  });

  final String label;
  final String value;
  final Color valueColor;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: strong ? AppColors.ink : AppColors.navyMuted,
              fontSize: strong ? 16 : 14.5,
              fontWeight: strong ? FontWeight.w800 : FontWeight.w500,
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          value,
          style: TextStyle(
            color: valueColor,
            fontSize: strong ? 18 : 14.5,
            fontWeight: strong ? FontWeight.w800 : FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

// ── Bottom action bar ──────────────────────────────────────────────────────────

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.estimate,
    required this.onPlaceOrder,
    required this.placing,
    required this.canPlace,
    required this.recalculating,
    required this.hasAddress,
    this.payByCard = false,
  });

  final CheckoutEstimate estimate;
  final bool payByCard;
  final VoidCallback onPlaceOrder;
  final bool placing;
  final bool canPlace;
  final bool recalculating;
  final bool hasAddress;

  /// Why «Оформить заказ» is disabled, in the shopper's words.
  String? get _blocker {
    if (recalculating) return null;
    if (!hasAddress) return 'Укажите адрес доставки';
    final d = estimate.delivery;
    if (!d.isFree && d.shortfall > 0) {
      return 'Добавьте товаров ещё на ${formatMoney(d.shortfall)} — '
          'доставка станет бесплатной';
    }
    if (!d.isFree || estimate.orderTotal == null) {
      return 'Стоимость доставки пока не рассчитана';
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final totalKnown = estimate.orderTotal != null;
    final blocker = canPlace ? null : _blocker;
    final reduce = MediaQuery.disableAnimationsOf(context);

    final total = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          totalKnown ? 'Итого' : 'Без доставки',
          style: const TextStyle(color: AppColors.navyMuted, fontSize: 13),
        ),
        AnimatedOpacity(
          // Dimmed while the server recalculates — the number may change.
          opacity: recalculating ? 0.4 : 1,
          duration: reduce ? Duration.zero : const Duration(milliseconds: 150),
          child: Text(
            formatMoney(
              totalKnown ? estimate.orderTotal! : estimate.itemsTotal,
            ),
            key: const Key('checkout-total'),
            maxLines: 1,
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 20,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ],
    );
    final button = BrandButton(
      key: const Key('checkout-place-order'),
      label: payByCard ? 'Перейти к оплате' : 'Оформить заказ',
      loading: placing,
      onPressed: canPlace ? onPlaceOrder : null,
    );
    final large = MediaQuery.textScalerOf(context).scale(16) / 16 > 1.3;

    return Container(
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        16,
        12 + MediaQuery.paddingOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        boxShadow: [
          BoxShadow(
            color: AppColors.ink.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (blocker != null) ...[
            Text(
              blocker,
              key: const Key('checkout-blocker'),
              style: const TextStyle(
                color: AppColors.brandRed,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          if (large) ...[
            total,
            const SizedBox(height: AppSpacing.sm),
            button,
          ] else
            Row(
              children: [
                total,
                const SizedBox(width: AppSpacing.lg),
                Expanded(child: button),
              ],
            ),
        ],
      ),
    );
  }
}

// ── Orders blocked / error views ────────────────────────────────────────────────

class _OrdersBlockedView extends StatelessWidget {
  const _OrdersBlockedView();

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: EmptyState(
        icon: const Icon(
          Icons.schedule_rounded,
          size: 56,
          color: AppColors.brandOrange,
        ),
        headline: 'Приём заказов скоро откроется',
        body:
            'Мы готовим сервис к запуску. Корзина сохранится — '
            'оформить заказ можно будет сразу после открытия.',
        actionLabel: 'Написать в поддержку',
        brandAction: true,
        onAction: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const SupportScreen()),
        ),
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: EmptyState(
        illustration: Illustrations.stateOffline,
        icon: const Icon(
          Icons.cloud_off_rounded,
          size: 56,
          color: AppColors.brandOrange,
        ),
        headline: 'Не получилось',
        body: message,
        actionLabel: 'Повторить',
        brandAction: true,
        onAction: onRetry,
      ),
    );
  }
}

class _StockErrorView extends StatelessWidget {
  const _StockErrorView({required this.errorCode, required this.onBack});
  final String errorCode;
  final VoidCallback onBack;

  String get _message => switch (errorCode) {
    'insufficient_stock' =>
      'Недостаточно товара на складе. Уменьшите количество в корзине.',
    'product_inactive' =>
      'Один из товаров больше не продаётся. Удалите его из корзины.',
    'product_not_found' =>
      'Один из товаров не найден — возможно, он снят с продажи.',
    _ => 'В корзине нет действующих товаров.',
  };

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      child: EmptyState(
        illustration: Illustrations.emptyCart,
        icon: const Icon(
          Icons.remove_shopping_cart_outlined,
          size: 56,
          color: AppColors.brandRed,
        ),
        headline: 'Состав заказа изменился',
        body: _message,
        actionLabel: 'Вернуться в корзину',
        brandAction: true,
        onAction: onBack,
      ),
    );
  }
}

// ── Address bottom sheet ───────────────────────────────────────────────────────

class _AddressSheet extends StatefulWidget {
  const _AddressSheet({
    required this.cities,
    required this.citiesLoading,
    required this.citiesError,
    required this.onRetryLoadCities,
    required this.cityCode,
    required this.cityName,
    required this.street,
    required this.house,
    required this.aptOffice,
    required this.comment,
  });

  final List<BranchCity> cities;
  final bool citiesLoading;
  final String? citiesError;
  final VoidCallback onRetryLoadCities;
  final String cityCode;
  final String cityName;
  final String street;
  final String house;
  final String aptOffice;
  final String comment;

  @override
  State<_AddressSheet> createState() => _AddressSheetState();
}

class _AddressSheetState extends State<_AddressSheet> {
  late String _cityCode;
  late String _cityName;
  late final TextEditingController _streetCtrl;
  late final TextEditingController _houseCtrl;
  late final TextEditingController _aptCtrl;
  late final TextEditingController _commentCtrl;
  String? _cityError;

  @override
  void initState() {
    super.initState();
    _cityCode = widget.cityCode;
    _cityName = widget.cityName;
    _streetCtrl = TextEditingController(text: widget.street);
    _houseCtrl = TextEditingController(text: widget.house);
    _aptCtrl = TextEditingController(text: widget.aptOffice);
    _commentCtrl = TextEditingController(text: widget.comment);
  }

  @override
  void dispose() {
    _streetCtrl.dispose();
    _houseCtrl.dispose();
    _aptCtrl.dispose();
    _commentCtrl.dispose();
    super.dispose();
  }

  void _save() {
    // City is required when the list loaded successfully and has entries.
    if (_cityCode.isEmpty && widget.cities.isNotEmpty) {
      setState(() => _cityError = 'Выберите город');
      return;
    }
    Navigator.pop(
      context,
      _AddrResult(
        cityCode: _cityCode,
        cityName: _cityName,
        street: _streetCtrl.text.trim(),
        house: _houseCtrl.text.trim(),
        aptOffice: _aptCtrl.text.trim(),
        comment: _commentCtrl.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, max(20.0, bottomInset + 20.0)),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.symmetric(vertical: 12),
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                'Адрес доставки',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 16),

              // ── City picker ───────────────────────────────────────────────
              if (widget.citiesLoading) ...[
                const Center(
                  child: Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: CircularProgressIndicator(
                      color: AppColors.brandOrange,
                    ),
                  ),
                ),
              ] else if (widget.citiesError != null) ...[
                _InfoBanner(
                  icon: Icons.wifi_off_rounded,
                  text: widget.citiesError!,
                  action: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.brandRed,
                    ),
                    onPressed: widget.onRetryLoadCities,
                    child: const Text('Повторить'),
                  ),
                ),
              ] else if (widget.cities.isEmpty) ...[
                _InfoBanner(
                  icon: Icons.location_off_outlined,
                  text: 'Доставка временно недоступна в вашем регионе',
                ),
              ] else ...[
                DropdownButtonFormField<String>(
                  initialValue: _cityCode.isEmpty ? null : _cityCode,
                  hint: const Text('Выберите город'),
                  decoration: InputDecoration(
                    labelText: 'Город',
                    errorText: _cityError,
                    border: const OutlineInputBorder(
                      borderRadius: AppRadii.inputBorder,
                    ),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 14,
                    ),
                  ),
                  items: widget.cities
                      .map(
                        (c) => DropdownMenuItem(
                          value: c.code,
                          child: Text(c.name),
                        ),
                      )
                      .toList(),
                  onChanged: (code) {
                    if (code == null) return;
                    final city = widget.cities.firstWhere(
                      (c) => c.code == code,
                    );
                    setState(() {
                      _cityCode = code;
                      _cityName = city.name;
                      _cityError = null;
                    });
                  },
                ),
              ],

              const SizedBox(height: 12),

              // ── Street ────────────────────────────────────────────────────
              _AddressField(
                controller: _streetCtrl,
                label: 'Улица',
                hint: 'пр. Абая',
              ),
              const SizedBox(height: 12),

              // ── House + Apt ───────────────────────────────────────────────
              Row(
                children: [
                  Expanded(
                    child: _AddressField(
                      controller: _houseCtrl,
                      label: 'Дом',
                      hint: '10',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _AddressField(
                      controller: _aptCtrl,
                      label: 'Квартира / офис',
                      hint: '5',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // ── Comment ───────────────────────────────────────────────────
              _AddressField(
                controller: _commentCtrl,
                label: 'Комментарий',
                hint: 'Код домофона, этаж, ориентир',
              ),
              const SizedBox(height: 20),

              BrandButton(
                key: const Key('address-save'),
                label: 'Сохранить адрес',
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AddressField extends StatelessWidget {
  const _AddressField({
    required this.controller,
    required this.label,
    required this.hint,
  });
  final TextEditingController controller;
  final String label;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        border: const OutlineInputBorder(borderRadius: AppRadii.inputBorder),
        focusedBorder: const OutlineInputBorder(
          borderRadius: AppRadii.inputBorder,
          borderSide: BorderSide(color: AppColors.brandOrange, width: 1.5),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 14,
        ),
      ),
      textInputAction: TextInputAction.next,
    );
  }
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.icon, required this.text, this.action});
  final IconData icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: AppColors.navyMuted),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(color: AppColors.navyMuted, fontSize: 13),
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

// ── Saved address picker ───────────────────────────────────────────────────────

class _SavedAddressPicker extends StatelessWidget {
  const _SavedAddressPicker({required this.addresses});
  final List<UserAddress> addresses;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.6,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              'Сохранённые адреса',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
          const Divider(height: 1, color: AppColors.border),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              padding: const EdgeInsets.symmetric(vertical: 8),
              itemCount: addresses.length,
              separatorBuilder: (_, _) => const Divider(
                height: 1,
                indent: 16,
                endIndent: 16,
                color: AppColors.border,
              ),
              itemBuilder: (_, i) {
                final addr = addresses[i];
                final text = addr.assembledText;
                return ListTile(
                  leading: Icon(
                    addr.isDefault
                        ? Icons.location_on_rounded
                        : Icons.location_on_outlined,
                    color: addr.isDefault
                        ? AppColors.brandRed
                        : AppColors.navyMuted,
                    size: 20,
                  ),
                  title: Text(
                    text.isEmpty ? 'Адрес не заполнен' : text,
                    style: TextStyle(
                      fontSize: 14,
                      color: text.isEmpty ? AppColors.navyMuted : AppColors.ink,
                    ),
                  ),
                  trailing: addr.isDefault
                      ? Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.peachSoft,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Text(
                            'Основной',
                            style: TextStyle(
                              color: AppColors.brandRed,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        )
                      : null,
                  onTap: () => Navigator.pop(context, addr),
                );
              },
            ),
          ),
          const SizedBox(height: 8),
        ],
      ),
    );
  }
}
