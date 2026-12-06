import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/giveaway.dart';
import '../providers/auth_provider.dart';
import '../services/giveaway_api.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/motion.dart';
import '../widgets/ui/pressable_scale.dart';
import '../widgets/ui/skeleton.dart';
import '../widgets/ui/subpage_header.dart';
import 'giveaway_screen.dart';

/// Profile › «Розыгрыши»: current giveaways first, then finished ones with
/// the customer's tickets and wins.
class GiveawaysScreen extends StatefulWidget {
  const GiveawaysScreen({super.key, this.api});

  final GiveawayApi? api;

  @override
  State<GiveawaysScreen> createState() => _GiveawaysScreenState();
}

class _GiveawaysScreenState extends State<GiveawaysScreen> {
  late final GiveawayApi _api = widget.api ?? GiveawayApi();
  List<Giveaway>? _items;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() => _failed = false);
    final token = await context.read<AuthProvider>().getAccessToken();
    try {
      final items = await _api.list(token);
      if (mounted) setState(() => _items = items);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _open(Giveaway g) async {
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => GiveawayScreen(id: g.id, api: _api),
      ),
    );
    _load();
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
            const SubpageHeader(title: 'Розыгрыши'),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    final items = _items;
    if (_failed && items == null) {
      return SingleChildScrollView(
        child: EmptyState(
          key: const Key('giveaways-error'),
          illustration: Illustrations.stateOffline,
          icon: const Icon(
            Icons.cloud_off_rounded,
            size: 56,
            color: AppColors.brandOrange,
          ),
          headline: 'Не получилось загрузить',
          body: 'Проверьте интернет и попробуйте ещё раз.',
          actionLabel: 'Повторить',
          brandAction: true,
          onAction: _load,
        ),
      );
    }
    if (items == null) {
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        children: const [
          Skeleton(height: 96, radius: AppRadii.card),
          SizedBox(height: AppSpacing.md),
          Skeleton(height: 96, radius: AppRadii.card),
        ],
      );
    }
    if (items.isEmpty) {
      return const SingleChildScrollView(
        child: EmptyState(
          key: Key('giveaways-empty'),
          illustration: Illustrations.emptyGiveaways,
          icon: Icon(
            Icons.emoji_events_outlined,
            size: 56,
            color: AppColors.brandOrange,
          ),
          headline: 'Сейчас розыгрышей нет',
          body: 'Новые розыгрыши появятся здесь и на Главной.',
        ),
      );
    }
    final current = items.where((g) => !g.isFinished).toList();
    final past = items.where((g) => g.isFinished).toList();
    var i = 0;
    Widget row(Giveaway g) => Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: StaggeredEntrance(
        index: i++,
        child: _GiveawayRow(giveaway: g, onTap: () => _open(g)),
      ),
    );
    return RefreshIndicator(
      color: AppColors.brandRed,
      onRefresh: _load,
      child: StaggerScope(
        child: ListView(
          key: const Key('giveaways-list'),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
          children: [
            if (current.isNotEmpty) ...[
              const _Heading('Идут сейчас'),
              for (final g in current) row(g),
            ],
            if (past.isNotEmpty) ...[
              if (current.isNotEmpty) const SizedBox(height: AppSpacing.md),
              const _Heading('Завершённые'),
              for (final g in past) row(g),
            ],
          ],
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 0, 4, AppSpacing.sm),
    child: Semantics(
      header: true,
      child: Text(
        text,
        style: AppType.footnote.copyWith(color: AppColors.navyMuted),
      ),
    ),
  );
}

class _GiveawayRow extends StatelessWidget {
  const _GiveawayRow({required this.giveaway, required this.onTap});

  final Giveaway giveaway;
  final VoidCallback onTap;

  (String, Color, Color) get _badge {
    final g = giveaway;
    if (g.isWinner) {
      return ('Вы выиграли', AppColors.successSoft, AppColors.success);
    }
    if (g.isFinished) {
      return ('Завершён', AppColors.peachSoft, AppColors.navyMuted);
    }
    if (!g.isActive) {
      return ('Подводим итоги', AppColors.warnSoft, AppColors.warn);
    }
    final end = g.endsAt;
    return (
      end == null ? 'Идёт' : 'До ${formatDayMonth(end)}',
      AppColors.peachSoft,
      AppColors.brandRed,
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = giveaway;
    final (badge, bg, fg) = _badge;
    final n = g.tickets.length;
    final tickets = n == 0
        ? null
        : '$n ${pluralRu(n, 'билет', 'билета', 'билетов')}';
    return Semantics(
      button: true,
      label: [g.title, ?g.prize, badge, ?tickets].join('. '),
      excludeSemantics: true,
      child: PressableScale(
        onTap: onTap,
        child: Container(
          key: Key('giveaways-row-${g.id}'),
          padding: const EdgeInsets.all(AppSpacing.page),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppRadii.cardBorder,
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: g.isFinished ? null : AppGradients.loyalty,
                  color: g.isFinished ? AppColors.peachSoft : null,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.emoji_events_rounded,
                  color: g.isFinished
                      ? AppColors.navyMuted
                      : AppColors.brandAmber,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      g.title,
                      style: AppType.headline.copyWith(color: AppColors.ink),
                    ),
                    if (g.prize != null)
                      Text(
                        g.prize!,
                        style: AppType.footnote.copyWith(
                          color: AppColors.navyMuted,
                          fontWeight: FontWeight.w400,
                        ),
                      ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: AppSpacing.sm,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: bg,
                            borderRadius: AppRadii.chipBorder,
                          ),
                          child: Text(
                            badge,
                            style: AppType.footnote.copyWith(
                              color: fg,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (tickets != null)
                          Text(
                            tickets,
                            style: AppType.footnote.copyWith(
                              color: AppColors.ink,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.navyMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
