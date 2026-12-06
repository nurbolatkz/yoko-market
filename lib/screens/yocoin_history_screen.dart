import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/auth_provider.dart';
import '../services/yocoin_legacy_api.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ui/brand_button.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/section_card.dart';
import '../widgets/ui/skeleton.dart';
import '../widgets/ui/subpage_header.dart';
import 'auth/phone_screen.dart';

class YoCoinHistoryScreen extends StatefulWidget {
  const YoCoinHistoryScreen({super.key, this.api});

  /// Injected in tests; defaults to [YoCoinLegacyApi()].
  final YoCoinLegacyApi? api;

  @override
  State<YoCoinHistoryScreen> createState() => _YoCoinHistoryScreenState();
}

class _YoCoinHistoryScreenState extends State<YoCoinHistoryScreen> {
  static const _pageSize = 20;

  late final _api = widget.api ?? YoCoinLegacyApi();

  final _scrollController = ScrollController();

  int _balance = 0;
  final List<_BonusTx> _items = [];
  int _total = 0;
  bool _loading = true;
  bool _loadingMore = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _load(reset: true);
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_loadingMore || _loading) return;
    if (_items.length >= _total) return;
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      _loadMore();
    }
  }

  Future<void> _load({required bool reset}) async {
    if (reset) {
      setState(() {
        _loading = true;
        _error = null;
        _items.clear();
        _total = 0;
      });
    }

    final token = await context.read<AuthProvider>().getAccessToken();
    if (!mounted) return;
    if (token == null) {
      setState(() => _loading = false);
      return;
    }

    try {
      final data = await _api.getBonusHistoryJson(
        token: token,
        offset: 0,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _balance = (data['balance'] as num).toInt();
        _total = (data['total'] as num).toInt();
        _items
          ..clear()
          ..addAll(_parseItems(data['items']));
        _loading = false;
        _error = null;
      });
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = (e.response?.statusCode ?? 0) == 401
            ? 'Сессия истекла. Войдите снова.'
            : 'Не удалось загрузить историю.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Не удалось загрузить историю.';
      });
    }
  }

  Future<void> _loadMore() async {
    if (_loadingMore || _items.length >= _total) return;
    setState(() => _loadingMore = true);

    final token = await context.read<AuthProvider>().getAccessToken();
    if (!mounted) return;
    if (token == null) {
      setState(() => _loadingMore = false);
      return;
    }

    try {
      final data = await _api.getBonusHistoryJson(
        token: token,
        offset: _items.length,
        limit: _pageSize,
      );
      if (!mounted) return;
      setState(() {
        _balance = (data['balance'] as num).toInt();
        _total = (data['total'] as num).toInt();
        _items.addAll(_parseItems(data['items']));
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadingMore = false);
    }
  }

  List<_BonusTx> _parseItems(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(_BonusTx.fromJson)
        .toList();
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
            const SubpageHeader(title: 'История YoCoin'),
            Expanded(
              child: auth.isAuthenticated
                  ? _buildBody()
                  : _GuestPrompt(
                      onLogin: () => Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => const PhoneScreen()),
                      ),
                    ),
            ),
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
          Skeleton(height: 104, radius: AppRadii.card),
          SizedBox(height: AppSpacing.section),
          Skeleton(height: 260, radius: AppRadii.card),
        ],
      );
    }

    if (_error != null) {
      return SingleChildScrollView(
        child: EmptyState(
          key: const Key('yocoin-error'),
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
          onAction: () => _load(reset: true),
        ),
      );
    }

    // Day groups in the order the server returned the operations.
    final groups = <List<_BonusTx>>[];
    for (final tx in _items) {
      if (groups.isEmpty ||
          !_sameDay(groups.last.first.createdAt, tx.createdAt)) {
        groups.add([tx]);
      } else {
        groups.last.add(tx);
      }
    }

    return RefreshIndicator(
      color: AppColors.brandOrange,
      onRefresh: () => _load(reset: true),
      child: ListView(
        key: const Key('yocoin-list'),
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          _BalanceHeader(balance: _balance),
          if (_items.isEmpty)
            const EmptyState(
              illustration: Illustrations.emptyCoins,
              icon: Icon(
                Icons.toll_rounded,
                size: 56,
                color: AppColors.brandOrange,
              ),
              headline: 'Операций пока нет',
              body: 'YoCoin начисляются после подтверждения заказа',
            ),
          for (final g in groups) ...[
            const SizedBox(height: AppSpacing.section),
            SectionCard(
              title: _fmtDate(g.first.createdAt),
              padding: EdgeInsets.zero,
              children: [
                for (var i = 0; i < g.length; i++) ...[
                  if (i > 0)
                    const Divider(
                      height: 1,
                      indent: 60,
                      color: AppColors.border,
                    ),
                  _TxRow(tx: g[i]),
                ],
              ],
            ),
          ],
          if (_loadingMore)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(
                child: SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.brandOrange,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ── Helpers ───────────────────────────────────────────────────────────────────

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

String _fmtDate(DateTime dt) {
  const months = [
    'января', 'февраля', 'марта', 'апреля', 'мая', 'июня', //
    'июля', 'августа', 'сентября', 'октября', 'ноября', 'декабря',
  ];
  return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
}

String _fmtTime(DateTime dt) =>
    '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

// ── Balance header ────────────────────────────────────────────────────────────

/// Current balance on the light loyalty surface (as on Profile).
class _BalanceHeader extends StatelessWidget {
  const _BalanceHeader({required this.balance});

  final int balance;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('yocoin-balance'),
      padding: const EdgeInsets.all(AppSpacing.page),
      decoration: const BoxDecoration(
        gradient: AppGradients.loyalty,
        borderRadius: AppRadii.cardBorder,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Текущий баланс',
            style: AppType.footnote.copyWith(color: AppColors.navyMuted),
          ),
          const SizedBox(height: 2),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              const Icon(
                Icons.toll_rounded,
                color: AppColors.brandOrange,
                size: 28,
              ),
              Text(
                formatNumber(balance),
                style: const TextStyle(
                  color: AppColors.ink,
                  fontSize: 34,
                  height: 1.15,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
              Text(
                'YoCoin',
                style: AppType.body.copyWith(color: AppColors.navyMuted),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '1 YoCoin = 1 ₸ при оплате заказа',
            style: AppType.footnote.copyWith(
              color: AppColors.navyMuted,
              fontWeight: FontWeight.w400,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Operation row ─────────────────────────────────────────────────────────────

class _TxRow extends StatelessWidget {
  const _TxRow({required this.tx});

  final _BonusTx tx;

  @override
  Widget build(BuildContext context) {
    final isAccrual = tx.type == 'accrual';
    final title = isAccrual ? 'Начисление' : 'Списание';
    final amount = '${isAccrual ? '+' : '−'}${formatNumber(tx.amount)}';
    final meta = [
      _fmtTime(tx.createdAt),
      if (tx.orderNumber != null) 'заказ № ${tx.orderNumber}',
    ].join(' · ');

    return Semantics(
      label:
          '$title $amount YoCoin, $meta, баланс ${formatNumber(tx.balanceAfter)}',
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: isAccrual ? AppColors.successSoft : AppColors.peachSoft,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(
                isAccrual ? Icons.add_rounded : Icons.remove_rounded,
                size: 19,
                color: isAccrual ? AppColors.success : AppColors.brandRed,
              ),
            ),
            const SizedBox(width: AppSpacing.md),
            // Amount on the right; under the title on narrow rows or at
            // large text, left-aligned.
            Expanded(
              child: LayoutBuilder(
                builder: (context, c) {
                  final scale = MediaQuery.textScalerOf(context).scale(10) / 10;
                  final stacked = scale > 1.3 || c.maxWidth < 230;
                  final left = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: AppType.subhead.copyWith(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        meta,
                        style: AppType.footnote.copyWith(
                          color: AppColors.navyMuted,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    ],
                  );
                  final amountText = Text(
                    amount,
                    style: AppType.body.copyWith(
                      fontWeight: FontWeight.w600,
                      color: isAccrual ? AppColors.success : AppColors.ink,
                    ),
                  );
                  final balanceText = Text(
                    'баланс ${formatNumber(tx.balanceAfter)}',
                    style: AppType.caption.copyWith(color: AppColors.navyMuted),
                  );
                  if (stacked) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        left,
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: AppSpacing.sm,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [amountText, balanceText],
                        ),
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: left),
                      const SizedBox(width: AppSpacing.sm),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [amountText, balanceText],
                      ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Guest prompt ──────────────────────────────────────────────────────────────

class _GuestPrompt extends StatelessWidget {
  const _GuestPrompt({required this.onLogin});

  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppSpacing.page),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const EmptyState(
            illustration: Illustrations.stateSignIn,
            icon: Icon(
              Icons.toll_rounded,
              size: 56,
              color: AppColors.brandOrange,
            ),
            headline: 'Войдите в аккаунт',
            body: 'Чтобы видеть начисления и списания YoCoin',
          ),
          BrandButton(
            key: const Key('yocoin-login'),
            label: 'Войти',
            onPressed: onLogin,
          ),
        ],
      ),
    );
  }
}

// ── Data model ────────────────────────────────────────────────────────────────

class _BonusTx {
  const _BonusTx({
    required this.id,
    required this.type,
    required this.amount,
    required this.balanceAfter,
    required this.createdAt,
    this.orderNumber,
  });

  final String id;
  final String type;
  final int amount;
  final int balanceAfter;
  final DateTime createdAt;
  final String? orderNumber;

  factory _BonusTx.fromJson(Map<String, dynamic> j) => _BonusTx(
    id: j['id'] as String,
    type: j['type'] as String,
    amount: (j['amount'] as num).toInt(),
    balanceAfter: (j['balance_after'] as num).toInt(),
    createdAt: DateTime.parse(j['created_at'] as String).toLocal(),
    orderNumber: j['order_number'] as String?,
  );
}
