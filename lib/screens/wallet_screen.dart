import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../config/app_config.dart';
import '../models/wallet.dart';
import '../providers/auth_provider.dart';
import '../services/wallet_api.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/cashback_progress_card.dart';
import '../widgets/gift_card_activation_sheet.dart';
import '../widgets/ui/section_card.dart';
import '../widgets/ui/brand_button.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/skeleton.dart';
import '../widgets/ui/subpage_header.dart';
import 'gift_card_screen.dart';
import '../widgets/ui/motion.dart';

/// «Мой кошелёк»: gift balance, YoCoin with this month's cashback progress,
/// gift-card activation and the combined history.
///
/// Data from [WalletApi] — mock by default (`MOCK_WALLET=true`) until the
/// backend ships `/wallet` and `/gift-cards/*`.
class WalletScreen extends StatefulWidget {
  const WalletScreen({super.key, this.api});

  /// Injected in tests; defaults to [WalletApi()].
  final WalletApi? api;

  @override
  State<WalletScreen> createState() => _WalletScreenState();
}

class _WalletScreenState extends State<WalletScreen> {
  late final WalletApi _api = widget.api ?? WalletApi();

  Wallet? _wallet;
  final List<WalletTx> _history = [];
  int? _nextCursor;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<String?> _token() => context.read<AuthProvider>().getAccessToken();

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final token = await _token();
    if (!mounted) return;
    if (token == null) {
      setState(() => _loading = false);
      return;
    }
    try {
      final results = await Future.wait([
        _api.getWallet(token),
        _api.getHistory(token),
      ]);
      if (!mounted) return;
      final page = results[1] as WalletHistoryPage;
      setState(() {
        _wallet = results[0] as Wallet;
        _history
          ..clear()
          ..addAll(page.items);
        _nextCursor = page.nextCursor;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Не удалось загрузить кошелёк. Проверьте подключение.';
        _loading = false;
      });
    }
  }

  Future<void> _loadMore() async {
    final cursor = _nextCursor;
    if (cursor == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    final token = await _token();
    if (!mounted || token == null) return;
    try {
      final page = await _api.getHistory(token, cursor: cursor);
      if (!mounted) return;
      setState(() {
        _history.addAll(page.items);
        _nextCursor = page.nextCursor;
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Не удалось загрузить историю')),
      );
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  Future<void> _activate() async {
    final token = await _token();
    if (!mounted || token == null) return;
    final result = await showGiftCardActivationSheet(
      context,
      api: _api,
      token: token,
    );
    if (result != null) _load();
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
            const SubpageHeader(title: 'Мой кошелёк'),
            Expanded(child: _body(auth)),
          ],
        ),
      ),
    );
  }

  Widget _body(AuthProvider auth) {
    if (!auth.isAuthenticated) {
      return const SingleChildScrollView(
        child: EmptyState(
          illustration: Illustrations.stateSignIn,
          icon: Icon(
            Icons.lock_outline_rounded,
            size: 56,
            color: AppColors.brandOrange,
          ),
          headline: 'Войдите в аккаунт',
          body: 'Войдите в аккаунт, чтобы видеть кошелёк',
        ),
      );
    }
    if (_loading) return const _WalletSkeleton();
    if (_error != null) {
      return SingleChildScrollView(
        child: EmptyState(
          key: const Key('wallet-error'),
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
    final wallet = _wallet!;
    final cashback = wallet.cashback;

    return RefreshIndicator(
      color: AppColors.brandOrange,
      onRefresh: _load,
      child: StaggerScope(
        child: ListView(
          key: const Key('wallet-list'),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            if (AppConfig.mockWallet) ...[
              const _DemoNotice(),
              const SizedBox(height: AppSpacing.md),
            ],
            StaggeredEntrance(
              index: 0,
              child: _GiftBalanceCard(
                balance: wallet.giftBalance,
                expiresAt: wallet.giftExpiresAt,
                onActivate: _activate,
                onGift: () async {
                  await Navigator.of(context).push<void>(
                    MaterialPageRoute(
                      builder: (_) => GiftCardScreen(api: _api),
                    ),
                  );
                  _load();
                },
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            StaggeredEntrance(
              index: 1,
              child: _YoCoinBalance(balance: wallet.yocoinBalance),
            ),
            if (cashback != null) ...[
              const SizedBox(height: AppSpacing.md),
              StaggeredEntrance(
                index: 2,
                child: CashbackProgressCard(cashback: cashback),
              ),
            ],
            const SizedBox(height: AppSpacing.section),
            if (_history.isEmpty)
              const EmptyState(
                illustration: Illustrations.emptyOrders,
                icon: Icon(
                  Icons.receipt_long_outlined,
                  size: 48,
                  color: AppColors.brandOrange,
                ),
                headline: 'Пока пусто',
                body: 'Здесь появятся начисления YoCoin, подарки и оплаты.',
              )
            else
              SectionCard(
                title: 'История',
                padding: EdgeInsets.zero,
                children: [
                  for (var i = 0; i < _history.length; i++) ...[
                    if (i > 0)
                      const Divider(
                        height: 1,
                        indent: 60,
                        color: AppColors.border,
                      ),
                    _TxRow(tx: _history[i]),
                  ],
                ],
              ),
            if (_nextCursor != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Center(
                child: _loadingMore
                    ? const Padding(
                        padding: EdgeInsets.all(AppSpacing.md),
                        child: SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: AppColors.brandOrange,
                          ),
                        ),
                      )
                    : TextButton(
                        onPressed: _loadMore,
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.brandRed,
                          minimumSize: const Size(44, 44),
                        ),
                        child: Text(
                          'Показать ещё',
                          style: AppType.subhead.copyWith(
                            color: AppColors.brandRed,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DemoNotice extends StatelessWidget {
  const _DemoNotice();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: const BoxDecoration(
        color: AppColors.warnSoft,
        borderRadius: AppRadii.cardBorder,
      ),
      child: Row(
        children: [
          const Icon(Icons.science_outlined, size: 18, color: AppColors.warn),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              'Демо-данные: кошелёк ещё не подключён к серверу',
              style: AppType.footnote.copyWith(
                color: AppColors.warn,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Gift balance on the light loyalty surface with the activation action.
class _GiftBalanceCard extends StatelessWidget {
  const _GiftBalanceCard({
    required this.balance,
    required this.expiresAt,
    required this.onActivate,
    required this.onGift,
  });

  final int balance;
  final DateTime? expiresAt;
  final VoidCallback onActivate;
  final VoidCallback onGift;

  @override
  Widget build(BuildContext context) {
    final subtitle = balance > 0 && expiresAt != null
        ? 'Действует до ${formatDate(expiresAt!)}'
        : 'Активируйте подарочную карту — баланс можно потратить на любые '
              'товары';
    return Container(
      key: const Key('wallet-gift'),
      padding: const EdgeInsets.all(AppSpacing.page),
      decoration: const BoxDecoration(
        gradient: AppGradients.loyalty,
        borderRadius: AppRadii.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Подарочный баланс',
            style: AppType.footnote.copyWith(color: AppColors.navyMuted),
          ),
          const SizedBox(height: 2),
          CountUpText(
            value: balance,
            format: formatMoney,
            style: const TextStyle(
              color: AppColors.ink,
              fontSize: 34,
              height: 1.15,
              fontWeight: FontWeight.w700,
              letterSpacing: -0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: AppType.subhead.copyWith(color: AppColors.navyMuted),
          ),
          const SizedBox(height: AppSpacing.md),
          BrandButton(label: 'Активировать карту', onPressed: onActivate),
          const SizedBox(height: AppSpacing.sm),
          TextButton.icon(
            key: const Key('wallet-gift-give'),
            onPressed: onGift,
            icon: const Icon(Icons.card_giftcard_rounded, size: 20),
            label: const Text('Подарить сертификат'),
            style: TextButton.styleFrom(
              foregroundColor: AppColors.brandRed,
              minimumSize: const Size.fromHeight(AppSpacing.minTouch),
            ),
          ),
        ],
      ),
    );
  }
}

class _YoCoinBalance extends StatelessWidget {
  const _YoCoinBalance({required this.balance});

  final int balance;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(10) / 10 > 1.3;
    final value = CountUpText(
      value: balance,
      format: formatNumber,
      key: const Key('wallet-yocoin'),
      style: AppType.title2.copyWith(fontSize: 22),
    );
    final label = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'YoCoin',
          style: AppType.body.copyWith(fontWeight: FontWeight.w600),
        ),
        Text(
          '1 YoCoin = 1 ₸ при оплате заказа',
          style: AppType.footnote.copyWith(
            color: AppColors.navyMuted,
            fontWeight: FontWeight.w400,
          ),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(AppSpacing.page),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.cardBorder,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: const BoxDecoration(
              color: AppColors.peachSoft,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.toll_rounded,
              color: AppColors.brandOrange,
              size: 26,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          // At large text the balance goes under the label.
          Expanded(
            child: large
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [label, const SizedBox(height: 4), value],
                  )
                : Row(
                    children: [
                      Expanded(child: label),
                      const SizedBox(width: AppSpacing.sm),
                      value,
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _TxRow extends StatelessWidget {
  const _TxRow({required this.tx});

  final WalletTx tx;

  @override
  Widget build(BuildContext context) {
    final isGift = tx.kind == WalletTxKind.gift;
    final sign = tx.isCredit ? '+' : '−';
    final amount = isGift
        ? '$sign${formatMoney(tx.amount.abs())}'
        : '$sign${formatNumber(tx.amount.abs())} YoCoin';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: isGift ? AppColors.peachSoft : AppColors.peachSoft,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              isGift ? Icons.card_giftcard_rounded : Icons.toll_rounded,
              size: 19,
              color: isGift ? AppColors.brandRed : AppColors.brandOrange,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          // Title and date on the left, amount under them when it does not
          // fit on the same line (large text).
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
                      tx.title,
                      style: AppType.subhead.copyWith(
                        color: AppColors.ink,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      formatDate(tx.createdAt),
                      style: AppType.footnote.copyWith(
                        color: AppColors.navyMuted,
                        fontWeight: FontWeight.w400,
                      ),
                    ),
                  ],
                ),
                Text(
                  amount,
                  style: AppType.subhead.copyWith(
                    fontWeight: FontWeight.w600,
                    color: tx.isCredit ? AppColors.success : AppColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WalletSkeleton extends StatelessWidget {
  const _WalletSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
      children: const [
        Skeleton(height: 176, radius: AppRadii.card),
        SizedBox(height: AppSpacing.md),
        Skeleton(height: 76, radius: AppRadii.card),
        SizedBox(height: AppSpacing.md),
        Skeleton(height: 150, radius: AppRadii.card),
        SizedBox(height: AppSpacing.section),
        Skeleton(height: 220, radius: AppRadii.card),
      ],
    );
  }
}
