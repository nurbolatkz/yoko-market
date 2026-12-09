import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../services/checkout_api.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/profile/profile_extras.dart' show ProfileIconTile;
import '../widgets/profile/profile_menu.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/section_card.dart';
import '../widgets/ui/skeleton.dart';
import '../widgets/ui/subpage_header.dart';
import 'support_screen.dart';

class DeliveryInfoScreen extends StatefulWidget {
  const DeliveryInfoScreen({super.key, this.api});

  /// Injected in tests; defaults to [CheckoutApi()].
  final CheckoutApi? api;

  @override
  State<DeliveryInfoScreen> createState() => _DeliveryInfoScreenState();
}

class _DeliveryInfoScreenState extends State<DeliveryInfoScreen> {
  late final _api = widget.api ?? CheckoutApi();

  _DeliveryInfo? _info;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _api.getDeliverySettings();
      if (!mounted) return;
      setState(() {
        _info = _DeliveryInfo.fromJson(data);
        _loading = false;
      });
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message ?? 'Ошибка сети';
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Не удалось загрузить данные';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SubpageHeader(title: 'Доставка и оплата'),
            Expanded(child: _buildBody()),
          ],
        ),
      ),
    );
  }

  Widget _buildBody() {
    if (_loading) {
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        children: const [
          Skeleton(height: 160, radius: AppRadii.card),
          SizedBox(height: AppSpacing.md),
          Skeleton(height: 110, radius: AppRadii.card),
          SizedBox(height: AppSpacing.section),
          Skeleton(height: 140, radius: AppRadii.card),
        ],
      );
    }
    if (_error != null) {
      return SingleChildScrollView(
        child: EmptyState(
          key: const Key('delivery-error'),
          illustration: Illustrations.stateOffline,
          icon: const Icon(
            Icons.cloud_off_rounded,
            size: 56,
            color: AppColors.brandOrange,
          ),
          headline: 'Не получилось загрузить',
          body: _error!,
          actionLabel: 'Повторить',
          brandAction: true,
          onAction: _load,
        ),
      );
    }
    final info = _info!;
    return ListView(
      key: const Key('delivery-list'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        // ── Доставка ──────────────────────────────────────────────────────
        if (!info.ordersEnabled)
          const SectionCard(
            title: 'Доставка',
            children: [
              _InfoHeader(
                icon: Icons.schedule_outlined,
                title: 'Города и условия доставки будут доступны к запуску',
              ),
            ],
          )
        else ...[
          SectionCard(
            title: 'Доставка',
            children: [
              const _InfoHeader(
                icon: Icons.location_city_outlined,
                title: 'Города, доступные для заказа',
              ),
              const SizedBox(height: AppSpacing.sm),
              if (info.cities.isEmpty)
                const _InfoRow(
                  text: 'Список доступных городов временно недоступен.',
                )
              else ...[
                Wrap(
                  spacing: AppSpacing.sm,
                  runSpacing: AppSpacing.sm,
                  children: [
                    for (final c in info.cities)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: const BoxDecoration(
                          color: AppColors.peachSoft,
                          borderRadius: AppRadii.chipBorder,
                        ),
                        child: Text(
                          c.name,
                          style: AppType.subhead.copyWith(
                            color: AppColors.ink,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.sm),
                const _InfoRow(
                  text:
                      'Точная зона доставки подтверждается при выборе адреса '
                      'в оформлении заказа.',
                ),
              ],
            ],
          ),
          const SizedBox(height: AppSpacing.md),
          SectionCard(
            children: [
              const _InfoHeader(
                icon: Icons.local_shipping_outlined,
                title: 'Условия доставки',
              ),
              const SizedBox(height: AppSpacing.sm),
              if (info.freeDeliveryThreshold == 0)
                const _InfoRow(text: 'Доставка бесплатна для всех заказов.')
              else ...[
                _InfoRow(
                  key: const Key('delivery-free-threshold'),
                  text:
                      'Бесплатная доставка при заказе от '
                      // No-break spaces: never «от 10 / 000 ₸».
                      '${formatMoney(info.freeDeliveryThreshold).replaceAll(' ', '\u00A0')}.',
                ),
                const _InfoRow(
                  text:
                      'Итоговая стоимость рассчитывается при оформлении '
                      'заказа.',
                ),
              ],
            ],
          ),
        ],
        const SizedBox(height: AppSpacing.section),

        // ── Оплата ────────────────────────────────────────────────────────
        if (!info.ordersEnabled)
          const SectionCard(
            title: 'Оплата',
            children: [
              _InfoHeader(
                icon: Icons.schedule_outlined,
                title: 'Способы оплаты будут доступны к запуску',
              ),
            ],
          )
        else if (info.paymentMethods.isNotEmpty)
          SectionCard(
            title: 'Оплата',
            padding: EdgeInsets.zero,
            children: [
              for (var i = 0; i < info.paymentMethods.length; i++) ...[
                if (i > 0)
                  const Divider(height: 1, indent: 60, color: AppColors.border),
                _PaymentRow(method: info.paymentMethods[i]),
              ],
            ],
          ),
        const SizedBox(height: AppSpacing.section),

        // ── Вопросы ───────────────────────────────────────────────────────
        ProfileMenuGroup(
          title: 'Вопросы',
          children: [
            ProfileMenuRow(
              key: const Key('delivery-support'),
              icon: Icons.headset_mic_outlined,
              title: 'Поддержка / FAQ',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const SupportScreen()),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Icon tile + title of an info card.
class _InfoHeader extends StatelessWidget {
  const _InfoHeader({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ProfileIconTile(icon: icon),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              title,
              style: AppType.body.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ),
      ],
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({super.key, required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    // Aligned with the card title; full width at large text sizes.
    final large = MediaQuery.textScalerOf(context).scale(10) > 13;
    return Padding(
      padding: EdgeInsets.only(left: large ? 0 : 44, bottom: 4),
      child: Text(
        text,
        style: AppType.subhead.copyWith(color: AppColors.navyMuted),
      ),
    );
  }
}

/// A payment method from `/settings/delivery`; Kaspi Pay explains how the
/// payment link arrives (as before).
class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.method});

  final _PaymentMethod method;

  @override
  Widget build(BuildContext context) {
    final kaspi = method.code == 'kaspi';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ProfileIconTile(
            icon: kaspi ? Icons.credit_card_rounded : Icons.payments_outlined,
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    kaspi ? 'Kaspi Pay' : method.name,
                    style: AppType.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  if (kaspi)
                    Text(
                      'После оформления откроется Kaspi Pay — оплатите сумму '
                      'заказа, менеджер подтвердит',
                      style: AppType.subhead.copyWith(
                        color: AppColors.navyMuted,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Data models ────────────────────────────────────────────────────────────────

class _DeliveryInfo {
  const _DeliveryInfo({
    required this.ordersEnabled,
    required this.freeDeliveryThreshold,
    required this.cities,
    required this.paymentMethods,
  });

  final bool ordersEnabled;
  final int freeDeliveryThreshold;
  final List<_City> cities;
  final List<_PaymentMethod> paymentMethods;

  factory _DeliveryInfo.fromJson(Map<String, dynamic> j) => _DeliveryInfo(
    ordersEnabled: j['orders_enabled'] as bool? ?? true,
    freeDeliveryThreshold: (j['free_delivery_threshold'] as num?)?.toInt() ?? 0,
    cities: (j['cities'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(_City.fromJson)
        .toList(),
    paymentMethods: (j['payment_methods'] as List<dynamic>? ?? [])
        .whereType<Map<String, dynamic>>()
        .map(_PaymentMethod.fromJson)
        .toList(),
  );
}

class _City {
  const _City({required this.code, required this.name});
  final String code;
  final String name;
  factory _City.fromJson(Map<String, dynamic> j) =>
      _City(code: j['code'] as String, name: j['name'] as String);
}

class _PaymentMethod {
  const _PaymentMethod({
    required this.code,
    required this.name,
    required this.url,
  });
  final String code;
  final String name;
  final String url;
  factory _PaymentMethod.fromJson(Map<String, dynamic> j) => _PaymentMethod(
    code: j['code'] as String,
    name: j['name'] as String,
    url: j['url'] as String? ?? '',
  );
}
