import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/giveaway.dart';
import '../providers/auth_provider.dart';
import '../services/giveaway_api.dart';
import '../services/tab_requests.dart';
import '../theme/app_theme.dart';
import '../utils/format.dart';
import '../widgets/ui/app_button.dart';
import '../widgets/ui/brand_button.dart';
import '../widgets/ui/celebration.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/flip_countdown.dart';
import '../widgets/ui/motion.dart';
import '../widgets/ui/section_card.dart';
import '../widgets/ui/skeleton.dart';
import '../widgets/ui/subpage_header.dart';
import 'auth/phone_screen.dart';

/// «Розыгрыш» as a landing: the picture edge to edge with the title, pitch
/// and prize; the countdown; «Как участвовать» step cards; the customer's
/// tickets («Ваши билеты»); and — once drawn — the winners. One pinned
/// button does the next thing: «Войти и участвовать» / «Участвовать» /
/// «Выбрать товары». Opens from the Home tile, a giveaway banner, the Profile
/// «Розыгрыши» list and `https://app.yoko-sun.kz/promo/<id>`.
///
/// Contract: API_CONTRACT.md › GET /giveaways/{id}, POST /giveaways/{id}/join.
class GiveawayScreen extends StatefulWidget {
  const GiveawayScreen({super.key, required this.id, this.api});

  /// Same id as the giveaway banner.
  final String id;
  final GiveawayApi? api;

  @override
  State<GiveawayScreen> createState() => _GiveawayScreenState();
}

class _GiveawayScreenState extends State<GiveawayScreen> {
  late final GiveawayApi _api = widget.api ?? GiveawayApi();

  Giveaway? _g;
  bool _loading = true;
  bool _failed = false;
  bool _notFound = false;
  bool _signedIn = false;
  bool _joining = false;
  String? _joinError;

  /// Tickets that arrived with the last «Участвовать» — they pop in.
  Set<String> _fresh = const {};

  /// Bumps on a successful join; remounts the confetti.
  int _celebration = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = _g == null;
      _failed = false;
      _notFound = false;
    });
    // Waits for the session restore (cold start from a link).
    final token = await context.read<AuthProvider>().getAccessToken();
    try {
      final g = await _api.get(token, widget.id);
      if (!mounted) return;
      setState(() {
        _g = g;
        _signedIn = token != null;
        _loading = false;
      });
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() {
        _notFound = e.response?.statusCode == 404;
        _failed = !_notFound;
        _loading = false;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _failed = true;
          _loading = false;
        });
      }
    }
  }

  Future<String?> _token() async {
    if (!context.read<AuthProvider>().isAuthenticated) {
      await Navigator.of(context)
          .push<void>(MaterialPageRoute(builder: (_) => const PhoneScreen()));
      if (!mounted || !context.read<AuthProvider>().isAuthenticated) {
        return null;
      }
    }
    return context.read<AuthProvider>().getAccessToken();
  }

  Future<void> _signIn() async {
    final token = await _token();
    if (token != null) _load();
  }

  Future<void> _join() async {
    if (_joining) return;
    final token = await _token();
    if (token == null || !mounted) return;
    setState(() {
      _joining = true;
      _joinError = null;
    });
    try {
      final before = _g?.tickets.toSet() ?? const <String>{};
      final g = await _api.join(token, widget.id);
      if (!mounted) return;
      HapticFeedback.mediumImpact();
      setState(() {
        _g = g;
        _signedIn = true;
        _fresh = g.tickets.toSet().difference(before);
        _celebration++;
      });
    } catch (_) {
      if (mounted) {
        setState(() => _joinError = 'Не получилось. Попробуйте ещё раз.');
      }
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  /// Guest on a giveaway that needs «Участвовать»: sign in, then join.
  Future<void> _signInAndJoin() async {
    final token = await _token();
    if (token == null || !mounted) return;
    await _load();
    if (mounted && (_g?.canJoin ?? false)) await _join();
  }

  /// «Выбрать товары»: back to the root, Catalog tab.
  void _shop() {
    Navigator.of(context).popUntil((r) => r.isFirst);
    TabRequests.openCatalog();
  }

  /// The pinned button: what the customer can do next, or nothing once
  /// tickets are no longer collected.
  ({String label, Key key, VoidCallback onTap})? _cta(Giveaway g) {
    if (!g.isActive) return null;
    if (!_signedIn) {
      return g.joinRequired
          ? (
              label: 'Войти и участвовать',
              key: const Key('giveaway-sign-in'),
              onTap: _signInAndJoin,
            )
          : (
              label: 'Войти',
              key: const Key('giveaway-sign-in'),
              onTap: _signIn,
            );
    }
    if (g.canJoin) {
      return (
        label: 'Участвовать',
        key: const Key('giveaway-join'),
        onTap: _join,
      );
    }
    return (
      label: g.tickets.isEmpty ? 'Выбрать товары' : 'Получить ещё билеты',
      key: const Key('giveaway-shop'),
      onTap: _shop,
    );
  }

  @override
  Widget build(BuildContext context) {
    final g = _g;
    if (_loading || _notFound || _failed || g == null) {
      return Scaffold(
        backgroundColor: AppColors.peachBottom,
        body: SafeArea(
          bottom: false,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SubpageHeader(title: 'Розыгрыш'),
              Expanded(child: _state()),
            ],
          ),
        ),
      );
    }
    final cta = _cta(g);
    final bottom = MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: Stack(
        children: [
          RefreshIndicator(
            color: AppColors.brandRed,
            edgeOffset: MediaQuery.paddingOf(context).top,
            onRefresh: _load,
            child: ListView(
              key: const Key('giveaway-list'),
              padding: EdgeInsets.only(
                bottom: (cta == null ? 32 : 112) + bottom,
              ),
              children: [
                _Hero(giveaway: g),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.page,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _sections(g),
                  ),
                ),
              ],
            ),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            left: 12,
            child: const _BackButton(),
          ),
          if (cta != null)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _PinnedCta(
                child: BrandButton(
                  key: cta.key,
                  label: cta.label,
                  loading: _joining && cta.key == const Key('giveaway-join'),
                  onPressed: cta.onTap,
                ),
              ),
            ),
          if (_celebration > 0)
            // «Билет получен»: one burst over the whole page (it never
            // scrolls or blocks touches).
            Positioned.fill(
              child: IgnorePointer(
                child: ConfettiBurst(
                  key: ValueKey(_celebration),
                  pieces: 36,
                  delay: const Duration(milliseconds: 150),
                  child: const SizedBox.expand(),
                ),
              ),
            ),
        ],
      ),
    );
  }

  List<Widget> _sections(Giveaway g) {
    const gap = SizedBox(height: AppSpacing.section);
    final steps = g.isFinished ? const <GiveawayStep>[] : g.landingSteps;
    // Rules already shown as the steps are not repeated.
    final rulesAsSteps = g.steps.isEmpty && g.rules.isNotEmpty;
    return [
      _status(g),
      if (steps.isNotEmpty) ...[
        gap,
        Semantics(
          header: true,
          child: Text(
            'Как участвовать',
            key: const Key('giveaway-steps'),
            style: AppType.title2.copyWith(color: AppColors.ink),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0) const SizedBox(height: AppSpacing.md),
          _StepCard(
            key: Key('giveaway-step-${i + 1}'),
            number: i + 1,
            step: steps[i],
          ),
        ],
      ],
      gap,
      _tickets(g),
      if (g.rules.isNotEmpty && !rulesAsSteps && !g.isFinished) ...[
        gap,
        SectionCard(
          title: 'Условия',
          children: [for (final r in g.rules) _Bullet(text: r)],
        ),
      ],
      if (g.description case final d? when d.isNotEmpty) ...[
        gap,
        SectionCard(
          title: 'О розыгрыше',
          children: [
            Text(d, style: AppType.subhead.copyWith(color: AppColors.ink)),
          ],
        ),
      ],
    ];
  }

  Widget _state() {
    if (_loading) {
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        children: const [
          Skeleton(height: 260, radius: AppRadii.card),
          SizedBox(height: AppSpacing.md),
          Skeleton(height: 120, radius: AppRadii.card),
          SizedBox(height: AppSpacing.md),
          Skeleton(height: 140, radius: AppRadii.card),
        ],
      );
    }
    if (_notFound) {
      return const SingleChildScrollView(
        child: EmptyState(
          key: Key('giveaway-not-found'),
          illustration: Illustrations.emptyGiveaways,
          icon: Icon(
            Icons.emoji_events_outlined,
            size: 56,
            color: AppColors.brandOrange,
          ),
          headline: 'Розыгрыш не найден',
          body: 'Возможно, он уже закончился. Все розыгрыши — в Профиле.',
        ),
      );
    }
    return SingleChildScrollView(
      child: EmptyState(
        key: const Key('giveaway-error'),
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

  // ── Status: countdown / waiting for results / winners ─────────────────

  Widget _status(Giveaway g) {
    final draw = g.drawAt == null ? null : 'Итоги — ${formatSendAt(g.drawAt!)}';
    if (g.isActive && g.endsAt != null) {
      return SectionCard(
        key: const Key('giveaway-countdown'),
        title: 'До конца приёма билетов',
        children: [
          FlipCountdown(until: g.endsAt!, onDone: _load),
          if (draw != null) ...[
            const SizedBox(height: AppSpacing.md),
            Text(draw, style: _muted),
          ],
        ],
      );
    }
    if (!g.isFinished) {
      return SectionCard(
        key: const Key('giveaway-drawing'),
        title: 'Приём билетов завершён',
        children: [
          Text(
            draw == null ? 'Скоро объявим победителей.' : '$draw. Удачи!',
            style: AppType.subhead.copyWith(color: AppColors.ink),
          ),
        ],
      );
    }
    return SectionCard(
      key: const Key('giveaway-results'),
      title: 'Итоги',
      children: [
        if (g.isWinner) ...[
          Container(
            key: const Key('giveaway-you-won'),
            padding: const EdgeInsets.all(AppSpacing.md),
            decoration: BoxDecoration(
              color: AppColors.successSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.emoji_events_rounded,
                  color: AppColors.success,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Вы выиграли! Мы позвоним, чтобы договориться о вручении.',
                    style: AppType.subhead.copyWith(
                      color: AppColors.success,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
        ],
        if (g.winners.isEmpty)
          Text('Победители скоро появятся здесь.', style: _muted)
        else
          for (final w in g.winners) _WinnerRow(winner: w),
      ],
    );
  }

  // ── «Ваши билеты» ─────────────────────────────────────────────────────
  // The actions (Войти / Участвовать / Выбрать товары) are on the pinned
  // button; this card only explains and shows the tickets.

  Widget _tickets(Giveaway g) {
    final List<Widget> children;
    if (!_signedIn) {
      children = [
        Text(
          g.isActive
              ? 'Войдите, чтобы участвовать и видеть свои билеты.'
              : 'Войдите, чтобы увидеть свои билеты.',
          style: AppType.subhead.copyWith(color: AppColors.ink),
        ),
        if (!g.isActive) ...[
          const SizedBox(height: AppSpacing.md),
          AppButton(
            key: const Key('giveaway-sign-in'),
            label: 'Войти',
            variant: AppButtonVariant.secondary,
            onPressed: _signIn,
          ),
        ],
      ];
    } else if (g.tickets.isNotEmpty) {
      final n = g.tickets.length;
      children = [
        Semantics(
          liveRegion: true,
          child: Text(
            'У вас $n ${pluralRu(n, 'билет', 'билета', 'билетов')}',
            key: const Key('giveaway-ticket-count'),
            style: AppType.headline.copyWith(color: AppColors.ink),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        Wrap(
          spacing: AppSpacing.sm,
          runSpacing: AppSpacing.sm,
          children: [
            for (final t in g.tickets)
              _Ticket(
                key: Key('giveaway-ticket-$t'),
                number: t,
                fresh: _fresh.contains(t),
              ),
          ],
        ),
        if (g.isActive) ...[
          const SizedBox(height: AppSpacing.md),
          Text(
            'Чем больше билетов, тем выше шанс. Новые билеты появятся здесь '
            'после оплаты заказа.',
            style: _muted,
          ),
        ],
      ];
    } else if (g.canJoin) {
      children = [
        Text(
          'Нажмите «Участвовать» — и первый билет ваш.',
          style: AppType.subhead.copyWith(color: AppColors.ink),
        ),
        if (_joinError != null) ...[
          const SizedBox(height: AppSpacing.sm),
          Text(
            _joinError!,
            key: const Key('giveaway-join-error'),
            style: AppType.footnote.copyWith(color: AppColors.error),
          ),
        ],
      ];
    } else {
      children = [
        Text(
          g.isActive
              ? 'Пока билетов нет. Оформите заказ — билеты добавятся сами.'
              : 'Вы не участвовали в этом розыгрыше.',
          style: AppType.subhead.copyWith(color: AppColors.ink),
        ),
      ];
    }
    return SectionCard(
      key: const Key('giveaway-tickets'),
      title: 'Ваши билеты',
      children: children,
    );
  }

  static final _muted = AppType.footnote.copyWith(
    color: AppColors.navyMuted,
    fontWeight: FontWeight.w400,
  );
}

/// Landing cover: the giveaway picture edge to edge, fading into the page,
/// then the title, the one-line pitch and the prize. No picture — the warm
/// loyalty gradient with a trophy.
class _Hero extends StatelessWidget {
  const _Hero({required this.giveaway});

  final Giveaway giveaway;

  @override
  Widget build(BuildContext context) {
    final g = giveaway;
    final image = g.imageUrl;
    final top = MediaQuery.paddingOf(context).top;
    final size = MediaQuery.sizeOf(context);
    final hasImage = image != null && image.isNotEmpty;
    final coverHeight = hasImage
        ? math.min(size.width, size.height * 0.55)
        : 180 + top;
    return Column(
      key: const Key('giveaway-prize'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: coverHeight,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (hasImage)
                Image.network(
                  image,
                  key: const Key('giveaway-cover'),
                  fit: BoxFit.cover,
                  cacheWidth:
                      (size.width * MediaQuery.devicePixelRatioOf(context))
                          .round()
                          .clamp(800, 2048),
                  errorBuilder: (_, _, _) => const _CoverFallback(),
                )
              else
                const _CoverFallback(),
              // Fades the picture into the page under the title.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 96,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        AppColors.peachBottom.withValues(alpha: 0),
                        AppColors.peachBottom,
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            0,
            AppSpacing.page,
            AppSpacing.section,
          ),
          child: Column(
            children: [
              Semantics(
                header: true,
                child: Text(
                  g.title,
                  textAlign: TextAlign.center,
                  style: AppType.largeTitle.copyWith(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w800,
                    height: 1.15,
                  ),
                ),
              ),
              if (g.subtitle case final s?) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  s,
                  textAlign: TextAlign.center,
                  style: AppType.body.copyWith(color: AppColors.navyMuted),
                ),
              ],
              if (g.prize case final p?) ...[
                const SizedBox(height: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: const BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.all(
                      Radius.circular(AppRadii.capsule),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const ExcludeSemantics(
                        child: Icon(
                          Icons.emoji_events_rounded,
                          size: 20,
                          color: AppColors.brandAmber,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          'Приз: $p',
                          textAlign: TextAlign.center,
                          style: AppType.subhead.copyWith(
                            color: AppColors.ink,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _CoverFallback extends StatelessWidget {
  const _CoverFallback();

  @override
  Widget build(BuildContext context) {
    return const DecoratedBox(
      decoration: BoxDecoration(gradient: AppGradients.loyalty),
      child: Center(
        child: ExcludeSemantics(
          child: Icon(
            Icons.emoji_events_rounded,
            size: 72,
            color: AppColors.brandAmber,
          ),
        ),
      ),
    );
  }
}

/// Round back button floating over the cover.
class _BackButton extends StatelessWidget {
  const _BackButton();

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: const CircleBorder(),
      elevation: 1,
      shadowColor: AppColors.ink.withValues(alpha: 0.2),
      child: IconButton(
        tooltip: 'Назад',
        icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20),
        color: AppColors.ink,
        constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
    );
  }
}

/// The landing's one action, pinned above the home indicator; the page
/// fades out under it.
class _PinnedCta extends StatelessWidget {
  const _PinnedCta({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          stops: const [0, 0.35],
          colors: [
            AppColors.peachBottom.withValues(alpha: 0),
            AppColors.peachBottom,
          ],
        ),
      ),
      child: SafeArea(
        top: false,
        minimum: const EdgeInsets.only(bottom: AppSpacing.md),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.page,
            AppSpacing.x2l,
            AppSpacing.page,
            0,
          ),
          child: child,
        ),
      ),
    );
  }
}

/// «Шаг N» card of «Как участвовать»: a photo on top when the server sends
/// one, otherwise a number tile beside the text.
class _StepCard extends StatelessWidget {
  const _StepCard({super.key, required this.number, required this.step});

  final int number;
  final GiveawayStep step;

  static const _icons = [
    Icons.shopping_bag_outlined,
    Icons.confirmation_number_outlined,
    Icons.emoji_events_outlined,
  ];

  @override
  Widget build(BuildContext context) {
    final image = step.imageUrl;
    final label = Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: const BoxDecoration(
        color: AppColors.peachSoft,
        borderRadius: AppRadii.chipBorder,
      ),
      child: Text(
        'Шаг $number',
        style: AppType.footnote.copyWith(
          color: AppColors.brandRed,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (image == null) ...[label, const SizedBox(height: AppSpacing.sm)],
        Text(
          step.title,
          style: AppType.headline.copyWith(color: AppColors.ink),
        ),
        if (step.text case final t?) ...[
          const SizedBox(height: AppSpacing.xs),
          Text(t, style: AppType.subhead.copyWith(color: AppColors.navyMuted)),
        ],
      ],
    );
    return Semantics(
      container: true,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: const BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppRadii.cardBorder,
        ),
        child: image != null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AspectRatio(
                    aspectRatio: 16 / 10,
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Image.network(
                          image,
                          fit: BoxFit.cover,
                          errorBuilder: (_, _, _) =>
                              const ColoredBox(color: AppColors.peachSoft),
                        ),
                        Positioned(top: 12, left: 12, child: label),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(AppSpacing.page),
                    child: text,
                  ),
                ],
              )
            : Padding(
                padding: const EdgeInsets.all(AppSpacing.page),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ExcludeSemantics(
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: const BoxDecoration(
                          gradient: AppGradients.brand,
                          borderRadius: AppRadii.buttonBorder,
                        ),
                        child: Icon(
                          _icons[(number - 1) % _icons.length],
                          color: AppColors.surface,
                        ),
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: text),
                  ],
                ),
              ),
      ),
    );
  }
}

/// A raffle ticket: «№ 004217» on a stub with side notches. A ticket that
/// just arrived drops in with a small spin and spring.
class _Ticket extends StatelessWidget {
  const _Ticket({super.key, required this.number, this.fresh = false});

  final String number;
  final bool fresh;

  @override
  Widget build(BuildContext context) {
    final ticket = Semantics(
      label: 'Билет номер $number',
      excludeSemantics: true,
      child: ClipPath(
        clipper: const _TicketClipper(),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
          color: AppColors.peachSoft,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.confirmation_number_rounded,
                size: 18,
                color: AppColors.brandRed,
              ),
              const SizedBox(width: 6),
              Text(
                '№ $number',
                style: AppType.subhead.copyWith(
                  color: AppColors.ink,
                  fontWeight: FontWeight.w700,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (!fresh || Motion.reduced(context)) return ticket;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 520),
      curve: Motion.spring,
      child: ticket,
      builder: (context, t, child) => Opacity(
        opacity: t.clamp(0.0, 1.0),
        child: Transform.rotate(
          angle: (1 - t) * -10 * math.pi / 180,
          child: Transform.scale(scale: 0.6 + 0.4 * t, child: child),
        ),
      ),
    );
  }
}

class _TicketClipper extends CustomClipper<Path> {
  const _TicketClipper();

  @override
  Path getClip(Size size) {
    const r = 6.0;
    final cy = size.height / 2;
    final card = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(8)),
      );
    final notches = Path()
      ..addOval(Rect.fromCircle(center: Offset(0, cy), radius: r))
      ..addOval(Rect.fromCircle(center: Offset(size.width, cy), radius: r));
    return Path.combine(PathOperation.difference, card, notches);
  }

  @override
  bool shouldReclip(_TicketClipper oldClipper) => false;
}

class _WinnerRow extends StatelessWidget {
  const _WinnerRow({required this.winner});

  final GiveawayWinner winner;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.emoji_events_rounded,
              size: 20,
              color: AppColors.brandAmber,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  winner.name,
                  style: AppType.subhead.copyWith(
                    color: AppColors.ink,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  ['Билет № ${winner.ticket}', ?winner.prize].join(' · '),
                  style: AppType.footnote.copyWith(
                    color: AppColors.navyMuted,
                    fontWeight: FontWeight.w400,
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

class _Bullet extends StatelessWidget {
  const _Bullet({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              Icons.check_circle_rounded,
              size: 18,
              color: AppColors.brandRed,
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              text,
              style: AppType.subhead.copyWith(color: AppColors.ink),
            ),
          ),
        ],
      ),
    );
  }
}
