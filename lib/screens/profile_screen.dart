import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../models/loyalty.dart';
import '../models/wallet.dart';
import '../providers/address_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/notifications_provider.dart';
import '../providers/orders_provider.dart';
import '../services/loyalty_api.dart';
import '../services/wallet_api.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/profile/profile_extras.dart';
import '../widgets/profile/profile_level_card.dart';
import '../widgets/profile/profile_menu.dart';
import '../widgets/ui/brand_button.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import 'addresses_screen.dart';
import 'auth/account_recovery_screen.dart';
import 'auth/phone_screen.dart';
import 'delivery_info_screen.dart';
import 'giveaways_screen.dart';
import 'invite_screen.dart';
import 'notifications_screen.dart';
import 'orders_screen.dart';
import 'personal_data_screen.dart';
import 'reorder_screen.dart';
import 'settings_screen.dart';
import 'support_screen.dart';
import 'wallet_screen.dart';
import 'yocoin_history_screen.dart';

/// «Профиль» in the YO market style (client mockup 18.jpg, last screen;
/// grouping after the Sandyq profile the client liked): header card, level
/// card (monthly cashback), «Пригласите друга», quick tiles, grouped menu.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, this.walletApi, this.loyaltyApi});

  /// Injected in tests.
  final WalletApi? walletApi;
  final LoyaltyApi? loyaltyApi;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();

    if (auth.state == AuthState.unknown) {
      return const Scaffold(backgroundColor: AppColors.peachBottom);
    }
    if (auth.state == AuthState.sessionExpired) {
      return _Frame(
        child: EmptyState(
          illustration: Illustrations.stateSignIn,
          icon: const Icon(
            Icons.lock_outline_rounded,
            size: 56,
            color: AppColors.brandOrange,
          ),
          headline: 'Сессия истекла',
          body: 'Войдите снова, чтобы увидеть заказы и бонусы.',
          actionLabel: 'Войти',
          brandAction: true,
          onAction: () => _openLogin(context),
        ),
      );
    }
    if (auth.state == AuthState.sessionError) {
      return _Frame(
        child: EmptyState(
          illustration: Illustrations.stateOffline,
          icon: const Icon(
            Icons.cloud_off_rounded,
            size: 56,
            color: AppColors.brandOrange,
          ),
          headline: 'Не получилось',
          body: 'Проверьте интернет и попробуйте ещё раз.',
          actionLabel: 'Повторить',
          brandAction: true,
          onAction: () => context.read<AuthProvider>().retryInit(),
        ),
      );
    }
    if (!auth.isAuthenticated) {
      return _GuestView(
        loyaltyApi: loyaltyApi,
        onLogin: () => _openLogin(context),
      );
    }
    return _AuthenticatedView(
      auth: auth,
      walletApi: walletApi,
      loyaltyApi: loyaltyApi,
    );
  }

  static void _openLogin(BuildContext context) =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const PhoneScreen()));
}

/// Peach page with the centred «Профиль» title.
class _Frame extends StatelessWidget {
  const _Frame({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Title(),
            Expanded(child: SingleChildScrollView(child: child)),
          ],
        ),
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 4, 12),
      child: Semantics(
        header: true,
        child: Text(
          'Профиль',
          key: const Key('profile-title'),
          style: AppType.largeTitle,
        ),
      ),
    );
  }
}

// ── Guest view ────────────────────────────────────────────────────────────────

class _GuestView extends StatefulWidget {
  const _GuestView({required this.onLogin, this.loyaltyApi});

  final VoidCallback onLogin;
  final LoyaltyApi? loyaltyApi;

  @override
  State<_GuestView> createState() => _GuestViewState();
}

class _GuestViewState extends State<_GuestView> {
  LoyaltyRules? _rules;

  @override
  void initState() {
    super.initState();
    (widget.loyaltyApi ?? LoyaltyApi())
        .getRules()
        .then((r) {
          if (mounted) setState(() => _rules = r);
        })
        .catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final r = _rules;
    final perks = <(IconData, String)>[
      if (r != null && r.registrationBonus > 0)
        (
          Icons.redeem_rounded,
          '${formatNumber(r.registrationBonus)} YoCoin за регистрацию',
        ),
      if (r != null && r.maxPercent > 0)
        (Icons.toll_rounded, 'Кэшбэк до ${r.maxPercent} % каждый месяц'),
      (Icons.local_shipping_rounded, 'Статусы заказов и уведомления'),
    ];
    return _Frame(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              decoration: const BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadii.cardBorder,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 72,
                      height: 72,
                      decoration: const BoxDecoration(
                        color: AppColors.peachSoft,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.person_rounded,
                        size: 40,
                        color: AppColors.brandRed,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  const Text(
                    'Войдите в аккаунт',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: AppColors.ink,
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 16),
                  for (final (icon, text) in perks)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Row(
                        children: [
                          Icon(icon, color: AppColors.brandOrange, size: 22),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              text,
                              style: const TextStyle(
                                color: AppColors.ink,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                  BrandButton(
                    key: const Key('profile-login'),
                    label: 'Войти по номеру телефона',
                    onPressed: widget.onLogin,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            ProfileMenuGroup(
              children: [
                ProfileMenuRow(
                  icon: Icons.local_shipping_outlined,
                  title: 'Доставка и оплата',
                  onTap: () => _push(context, const DeliveryInfoScreen()),
                ),
                ProfileMenuRow(
                  icon: Icons.support_agent_rounded,
                  title: 'Поддержка и вопросы',
                  onTap: () => _push(context, const SupportScreen()),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Authenticated view ────────────────────────────────────────────────────────

class _AuthenticatedView extends StatefulWidget {
  const _AuthenticatedView({
    required this.auth,
    this.walletApi,
    this.loyaltyApi,
  });

  final AuthProvider auth;
  final WalletApi? walletApi;
  final LoyaltyApi? loyaltyApi;

  @override
  State<_AuthenticatedView> createState() => _AuthenticatedViewState();
}

class _AuthenticatedViewState extends State<_AuthenticatedView> {
  Wallet? _wallet;
  LoyaltyRules? _rules;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    context.read<OrdersProvider>().fetchOrders(auth);
    final token = await auth.getAccessToken();
    if (!mounted || token == null) return;
    context.read<NotificationsProvider>().load(token);

    (widget.loyaltyApi ?? LoyaltyApi())
        .getRules()
        .then((r) {
          if (mounted) setState(() => _rules = r);
        })
        .catchError((_) {});

    // Wallet is a mock until the backend serves it — only where the
    // wallet itself is visible (debug / preview), never as real numbers in
    // a release build.
    if (AppConfig.walletVisible || widget.walletApi != null) {
      (widget.walletApi ?? WalletApi())
          .getWallet(token)
          .then((w) {
            if (mounted) setState(() => _wallet = w);
          })
          .catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.auth.user!;
    final op = context.watch<OrdersProvider>();
    final unread = context.watch<NotificationsProvider>().unreadCount;
    final lastDelivered = (!op.loading && op.error == null)
        ? op.orders.where((o) => o.status == 'delivered').firstOrNull
        : null;
    final rules = _rules;
    final wallet = _wallet;
    final walletAvailable = AppConfig.walletVisible || widget.walletApi != null;

    final inviteText = rules != null && rules.referralBonus > 0
        ? 'Поделитесь кодом — ${formatNumber(rules.referralBonus)} YoCoin '
              'за каждого друга'
        : 'Поделитесь своим кодом с друзьями';

    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          color: AppColors.brandOrange,
          onRefresh: _load,
          child: ListView(
            key: const Key('profile-list'),
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
            children: [
              const _Title(),
              _HeaderCard(
                name: user.fullName,
                phone: user.phone,
                onEdit: () => _push(context, const PersonalDataScreen()),
              ),
              const SizedBox(height: AppSpacing.md),
              ProfileLevelCard(
                yocoin: user.bonusBalance,
                giftBalance: wallet?.giftBalance ?? 0,
                cashback: wallet?.cashback,
                rules: rules,
                onTap: () => _push(
                  context,
                  walletAvailable
                      ? const WalletScreen()
                      : const YoCoinHistoryScreen(),
                ),
              ),
              const SizedBox(height: AppSpacing.md),
              ProfileQuickTiles(
                tiles: [
                  ProfileQuickTile(
                    key: const Key('profile-orders'),
                    icon: Icons.receipt_long_rounded,
                    label: 'Мои заказы',
                    onTap: () => _push(context, const OrdersScreen()),
                  ),
                  ProfileQuickTile(
                    key: const Key('profile-notifications'),
                    icon: Icons.notifications_rounded,
                    label: 'Уведомления',
                    badge: unread,
                    onTap: () => _push(context, const NotificationsScreen()),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              InviteBanner(
                subtitle: inviteText,
                onTap: () => _push(context, const InviteScreen()),
              ),
              const SizedBox(height: AppSpacing.section),
              ProfileMenuGroup(
                title: 'Покупки',
                children: [
                  if (lastDelivered != null)
                    ProfileMenuRow(
                      icon: Icons.replay_rounded,
                      title: 'Повторить последний заказ',
                      onTap: () =>
                          _push(context, ReorderScreen(order: lastDelivered)),
                    ),
                  if (walletAvailable)
                    ProfileMenuRow(
                      key: const Key('profile-wallet'),
                      icon: Icons.account_balance_wallet_rounded,
                      title: 'Мой кошелёк',
                      value: (wallet?.giftBalance ?? 0) > 0
                          ? formatMoney(wallet!.giftBalance)
                          : null,
                      onTap: () => _push(context, const WalletScreen()),
                    ),
                  if (AppConfig.giveawaysVisible)
                    ProfileMenuRow(
                      key: const Key('profile-giveaways'),
                      icon: Icons.emoji_events_rounded,
                      title: 'Розыгрыши',
                      onTap: () => _push(context, const GiveawaysScreen()),
                    ),
                  ProfileMenuRow(
                    icon: Icons.toll_rounded,
                    title: 'История YoCoin',
                    onTap: () => _push(context, const YoCoinHistoryScreen()),
                  ),
                  ProfileMenuRow(
                    icon: Icons.location_on_rounded,
                    title: 'Мои адреса',
                    onTap: () => _push(context, const AddressesScreen()),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.section),
              ProfileMenuGroup(
                title: 'Помощь',
                children: [
                  ProfileMenuRow(
                    icon: Icons.local_shipping_rounded,
                    title: 'Доставка и оплата',
                    onTap: () => _push(context, const DeliveryInfoScreen()),
                  ),
                  ProfileMenuRow(
                    icon: Icons.support_agent_rounded,
                    title: 'Поддержка и вопросы',
                    onTap: () => _push(context, const SupportScreen()),
                  ),
                  ProfileMenuRow(
                    icon: Icons.manage_search_rounded,
                    title: 'Найти старые заказы',
                    onTap: () => _push(context, const AccountRecoveryScreen()),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.section),
              ProfileMenuGroup(
                title: 'Аккаунт',
                children: [
                  ProfileMenuRow(
                    key: const Key('profile-personal-data'),
                    icon: Icons.person_rounded,
                    title: 'Личные данные',
                    onTap: () => _push(context, const PersonalDataScreen()),
                  ),
                  ProfileMenuRow(
                    icon: Icons.settings_rounded,
                    title: 'Настройки',
                    onTap: () => _push(context, const SettingsScreen()),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              ProfileMenuGroup(
                children: [
                  ProfileMenuRow(
                    key: const Key('profile-logout'),
                    icon: Icons.logout_rounded,
                    title: 'Выйти',
                    destructive: true,
                    onTap: () => _confirmLogout(context, widget.auth),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _confirmLogout(BuildContext context, AuthProvider auth) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Выйти из аккаунта?'),
        content: const Text('Корзина и избранное останутся на телефоне.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          TextButton(
            key: const Key('profile-logout-confirm'),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () {
              ctx.read<OrdersProvider>().clearOrders();
              ctx.read<AddressProvider>().clear();
              ctx.read<NotificationsProvider>().clear();
              auth.logout();
              Navigator.pop(ctx);
            },
            child: const Text('Выйти'),
          ),
        ],
      ),
    );
  }
}

/// Avatar with the initial · name · phone · edit (mockup header card).
class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.name,
    required this.phone,
    required this.onEdit,
  });

  final String? name;
  final String phone;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final n = name?.trim() ?? '';
    final initial = n.isEmpty ? null : n.characters.first.toUpperCase();
    return Semantics(
      container: true,
      child: Container(
        key: const Key('profile-header'),
        padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadii.cardBorder,
        ),
        child: Row(
          children: [
            ExcludeSemantics(
              child: Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  color: AppColors.peachSoft,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: initial != null
                    ? Text(
                        initial,
                        style: AppType.title2.copyWith(
                          color: AppColors.brandRed,
                        ),
                      )
                    : const Icon(
                        Icons.person_rounded,
                        color: AppColors.brandRed,
                        size: 28,
                      ),
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            // Name and phone wrap at large text — never cut.
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n.isEmpty ? 'Сәлем!' : n,
                    style: AppType.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _phoneForWrap(formatPhone(phone)),
                    semanticsLabel: formatPhone(phone),
                    style: AppType.subhead.copyWith(color: AppColors.navyMuted),
                  ),
                ],
              ),
            ),
            IconButton(
              key: const Key('profile-edit'),
              tooltip: 'Изменить личные данные',
              onPressed: onEdit,
              constraints: const BoxConstraints(
                minWidth: AppSpacing.minTouch,
                minHeight: AppSpacing.minTouch,
              ),
              color: AppColors.navyMuted,
              icon: const Icon(Icons.edit_outlined, size: 22),
            ),
          ],
        ),
      ),
    );
  }
}

void _push(BuildContext context, Widget screen) =>
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));

/// «+7 701 234 56 78» → may break only after the operator code
/// («+7 701 / 234 56 78»), never as «… 56 / 78», at large text sizes.
String _phoneForWrap(String formatted) {
  final parts = formatted.split(' ');
  if (parts.length != 5) return formatted;
  const nb = '\u00A0';
  return '${parts[0]}$nb${parts[1]} ${parts.sublist(2).join(nb)}';
}

/// +77012345678 → «+7 701 234 56 78».
String formatPhone(String phone) {
  final digits = phone.replaceAll(RegExp(r'\D'), '');
  if (digits.length == 11 && digits.startsWith('7')) {
    final n = digits.substring(1);
    return '+7 ${n.substring(0, 3)} ${n.substring(3, 6)} '
        '${n.substring(6, 8)} ${n.substring(8, 10)}';
  }
  return phone;
}
