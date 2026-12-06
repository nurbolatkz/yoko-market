import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/checkout_estimate.dart';
import '../models/user_address.dart';
import '../providers/address_provider.dart';
import '../providers/auth_provider.dart';
import '../services/checkout_api.dart';
import '../theme/app_theme.dart';
import '../widgets/address_form_sheet.dart';
import '../widgets/profile/profile_extras.dart' show ProfileIconTile;
import '../widgets/ui/brand_button.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/skeleton.dart';
import '../widgets/ui/subpage_header.dart';

class AddressesScreen extends StatefulWidget {
  const AddressesScreen({super.key, this.checkoutApi});

  /// Injected in tests (cities); defaults to [CheckoutApi()].
  final CheckoutApi? checkoutApi;

  @override
  State<AddressesScreen> createState() => _AddressesScreenState();
}

class _AddressesScreenState extends State<AddressesScreen> {
  late final _checkoutApi = widget.checkoutApi ?? CheckoutApi();
  List<BranchCity> _cities = const [];
  bool _citiesLoading = false;
  String? _citiesError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadCities();
      _ensureAddressesLoaded();
    });
  }

  Future<void> _loadCities() async {
    setState(() {
      _citiesLoading = true;
      _citiesError = null;
    });
    try {
      final cities = await _checkoutApi.getCities();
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

  Future<void> _ensureAddressesLoaded() async {
    final provider = context.read<AddressProvider>();
    if (provider.isLoaded) return;
    final token = await context.read<AuthProvider>().getAccessToken();
    if (!mounted || token == null) return;
    await provider.load(token);
  }

  Future<void> _reload() async {
    final token = await context.read<AuthProvider>().getAccessToken();
    if (!mounted || token == null) return;
    await context.read<AddressProvider>().load(token);
  }

  Future<void> _onAdd() async {
    final result = await showAddressFormSheet(
      context,
      cities: _cities,
      citiesLoading: _citiesLoading,
      citiesError: _citiesError,
      onRetryLoadCities: _loadCities,
    );
    if (!mounted || result == null) return;

    final token = await context.read<AuthProvider>().getAccessToken();
    if (!mounted || token == null) return;

    try {
      await context.read<AddressProvider>().add(
        token,
        result.toAddress(forceDefault: result.isDefault),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось сохранить адрес')),
      );
    }
  }

  Future<void> _onEdit(UserAddress addr) async {
    final result = await showAddressFormSheet(
      context,
      cities: _cities,
      citiesLoading: _citiesLoading,
      citiesError: _citiesError,
      onRetryLoadCities: _loadCities,
      initial: addr,
    );
    if (!mounted || result == null) return;

    final token = await context.read<AuthProvider>().getAccessToken();
    if (!mounted || token == null) return;

    try {
      await context.read<AddressProvider>().update(
        token,
        addr.id,
        result.toAddress(id: addr.id),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось обновить адрес')),
      );
    }
  }

  Future<void> _onSetDefault(UserAddress addr) async {
    final token = await context.read<AuthProvider>().getAccessToken();
    if (!mounted || token == null) return;
    try {
      await context.read<AddressProvider>().setDefault(token, addr.id);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось обновить адрес')),
      );
    }
  }

  Future<void> _onDelete(UserAddress addr) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Удалить адрес?'),
        content: Text(
          addr.assembledText.isEmpty
              ? 'Этот адрес будет удалён.'
              : addr.assembledText,
          style: const TextStyle(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            key: const Key('address-delete-confirm'),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final token = await context.read<AuthProvider>().getAccessToken();
    if (!mounted || token == null) return;

    try {
      await context.read<AddressProvider>().delete(token, addr.id);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Не удалось удалить адрес')));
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
            const SubpageHeader(title: 'Мои адреса'),
            Expanded(
              child: _Body(
                onEdit: _onEdit,
                onSetDefault: _onSetDefault,
                onDelete: _onDelete,
                onRetry: _reload,
                onAdd: _onAdd,
              ),
            ),
            // «Добавить адрес» pinned above the home indicator (was a FAB
            // that covered the last address).
            DecoratedBox(
              decoration: const BoxDecoration(
                color: AppColors.surface,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: SafeArea(
                top: false,
                minimum: const EdgeInsets.only(bottom: 8),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
                  child: BrandButton(
                    key: const Key('address-add'),
                    label: 'Добавить адрес',
                    onPressed: _onAdd,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.onEdit,
    required this.onSetDefault,
    required this.onDelete,
    required this.onRetry,
    required this.onAdd,
  });

  final ValueChanged<UserAddress> onEdit;
  final ValueChanged<UserAddress> onSetDefault;
  final ValueChanged<UserAddress> onDelete;
  final VoidCallback onRetry;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AddressProvider>();

    if (provider.loadState == AddressLoadState.loading) {
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        children: const [
          Skeleton(height: 112, radius: AppRadii.card),
          SizedBox(height: AppSpacing.md),
          Skeleton(height: 112, radius: AppRadii.card),
        ],
      );
    }

    if (provider.loadState == AddressLoadState.error) {
      return SingleChildScrollView(
        child: EmptyState(
          key: const Key('addresses-error'),
          illustration: Illustrations.stateOffline,
          icon: const Icon(
            Icons.cloud_off_rounded,
            size: 56,
            color: AppColors.brandOrange,
          ),
          headline: 'Не получилось загрузить',
          body: provider.error ?? 'Проверьте интернет и попробуйте ещё раз.',
          actionLabel: 'Повторить',
          brandAction: true,
          onAction: onRetry,
        ),
      );
    }

    final addresses = provider.addresses;

    if (addresses.isEmpty) {
      return const SingleChildScrollView(
        child: EmptyState(
          illustration: Illustrations.emptyAddresses,
          icon: Icon(
            Icons.location_on_outlined,
            size: 56,
            color: AppColors.brandOrange,
          ),
          headline: 'Нет сохранённых адресов',
          body: 'Добавьте адрес — он подставится при оформлении заказа.',
        ),
      );
    }

    return ListView.separated(
      key: const Key('addresses-list'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      itemCount: addresses.length,
      separatorBuilder: (_, _) => const SizedBox(height: AppSpacing.md),
      itemBuilder: (_, index) => _AddressTile(
        address: addresses[index],
        onEdit: onEdit,
        onSetDefault: onSetDefault,
        onDelete: onDelete,
      ),
    );
  }
}

/// One saved address: icon, «Основной» badge, full address (wraps), and
/// 44 pt actions — make default, edit, delete.
class _AddressTile extends StatelessWidget {
  const _AddressTile({
    required this.address,
    required this.onEdit,
    required this.onSetDefault,
    required this.onDelete,
  });

  final UserAddress address;
  final ValueChanged<UserAddress> onEdit;
  final ValueChanged<UserAddress> onSetDefault;
  final ValueChanged<UserAddress> onDelete;

  @override
  Widget build(BuildContext context) {
    final assembled = address.assembledText;
    return Container(
      key: Key('address-${address.id}'),
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.cardBorder,
        border: address.isDefault
            ? Border.all(color: AppColors.brandRed, width: 1.5)
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const ProfileIconTile(icon: Icons.location_on_rounded),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (address.isDefault)
                        Container(
                          margin: const EdgeInsets.only(bottom: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: const BoxDecoration(
                            color: AppColors.peachSoft,
                            borderRadius: AppRadii.chipBorder,
                          ),
                          child: Text(
                            'По умолчанию',
                            style: AppType.caption.copyWith(
                              color: AppColors.brandRed,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      Text(
                        assembled.isEmpty ? 'Адрес не заполнен' : assembled,
                        style: AppType.body.copyWith(
                          color: assembled.isEmpty
                              ? AppColors.navyMuted
                              : AppColors.ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!address.isDefault)
                TextButton(
                  key: Key('address-default-${address.id}'),
                  onPressed: () => onSetDefault(address),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.brandRed,
                    minimumSize: const Size(44, 44),
                  ),
                  child: Text(
                    'Сделать основным',
                    style: AppType.subhead.copyWith(
                      color: AppColors.brandRed,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              IconButton(
                key: Key('address-edit-${address.id}'),
                icon: const Icon(Icons.edit_outlined, size: 20),
                color: AppColors.navyMuted,
                onPressed: () => onEdit(address),
                tooltip: 'Редактировать',
              ),
              IconButton(
                key: Key('address-delete-${address.id}'),
                icon: const Icon(Icons.delete_outline_rounded, size: 20),
                color: AppColors.navyMuted,
                onPressed: () => onDelete(address),
                tooltip: 'Удалить',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
