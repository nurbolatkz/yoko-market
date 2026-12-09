import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/pending_invite.dart';
import '../../services/referral_api.dart';
import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../../widgets/ui/brand_button.dart';
import '../../widgets/ui/celebration.dart';
import '../../widgets/ui/motion.dart';
import '../auth/phone_screen.dart';

/// First thing an invited person sees after tapping a friend's
/// `app.yoko-sun.kz/invite/<code>` link (cold start or while the app runs):
/// «Вы — новый участник нашей заботы», the friend's gift, how both get
/// YoCoin, then sign-up. The code stays saved until sign-up uses it
/// (OTP → [InviteCodeScreen], prefilled), so «Позже» loses nothing.
///
/// Keys: `invite-welcome`, `invite-bonus`, `invite-register`, `invite-later`.
class InviteWelcomeScreen extends StatefulWidget {
  const InviteWelcomeScreen({
    super.key,
    required this.code,
    this.api,
    this.openSignUp,
  });

  final String code;
  final ReferralApi? api;

  /// Opens sign-up (tests); defaults to [PhoneScreen].
  final Future<void> Function(BuildContext context)? openSignUp;

  @override
  State<InviteWelcomeScreen> createState() => _InviteWelcomeScreenState();
}

class _InviteWelcomeScreenState extends State<InviteWelcomeScreen>
    with SingleTickerProviderStateMixin {
  late InvitePreview _invite = InvitePreview(code: widget.code);
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_c.status != AnimationStatus.dismissed) return;
    if (Motion.reduced(context)) {
      _c.value = 1;
    } else {
      _c.forward();
    }
  }

  Future<void> _load() async {
    final p = await (widget.api ?? ReferralApi()).getInvite(widget.code);
    if (!mounted) return;
    setState(() => _invite = p);
    if (!p.valid) PendingInvite.clear();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Animation<double> _step(double from, double to, [Curve c = Curves.easeOut]) =>
      CurvedAnimation(
        parent: _c,
        curve: Interval(from, to, curve: c),
      );

  Widget _rise(Animation<double> a, Widget child) => FadeTransition(
    opacity: a,
    child: SlideTransition(
      position: Tween(
        begin: const Offset(0, 0.15),
        end: Offset.zero,
      ).animate(a),
      child: child,
    ),
  );

  Future<void> _register() async {
    final open =
        widget.openSignUp ??
        (BuildContext ctx) => Navigator.of(ctx)
            .push<void>(MaterialPageRoute(builder: (_) => const PhoneScreen()));
    await open(context);
    if (!mounted) return;
    final auth = context.read<AuthProvider>();
    if (auth.isAuthenticated) {
      // A returning customer signed in instead: the invite is for new ones.
      await PendingInvite.clear();
      if (mounted) Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _invite;
    final friend = p.referrerName ?? 'Друг';
    return Scaffold(
      key: const Key('invite-welcome'),
      backgroundColor: AppColors.peachBottom,
      body: ConfettiBurst(
        pieces: 28,
        delay: const Duration(milliseconds: 600),
        child: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight - 32),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          key: const Key('invite-later'),
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text(
                            'Позже',
                            style: TextStyle(color: AppColors.navyMuted),
                          ),
                        ),
                      ),
                      const Spacer(),
                      Center(
                        child: ScaleTransition(
                          scale: _step(0, 0.5, Curves.elasticOut),
                          child: const _CareBadge(),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.section),
                      _rise(
                        _step(0.2, 0.55),
                        Text(
                          'Вы — новый участник нашей заботы',
                          textAlign: TextAlign.center,
                          style: AppType.largeTitle.copyWith(fontSize: 28),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      _rise(
                        _step(0.3, 0.65),
                        Text(
                          p.valid
                              ? '$friend приглашает вас в YO market и дарит '
                                    'бонус на первые покупки.'
                              : 'Эта ссылка больше не действует, но вы '
                                    'всё равно можете присоединиться.',
                          textAlign: TextAlign.center,
                          style: AppType.body.copyWith(
                            color: AppColors.navyMuted,
                          ),
                        ),
                      ),
                      if (p.valid) ...[
                        const SizedBox(height: AppSpacing.section),
                        _rise(_step(0.45, 0.8), _GiftCard(invite: p)),
                        const SizedBox(height: AppSpacing.md),
                        _rise(
                          _step(0.6, 1),
                          _HowItWorks(invite: p, friend: friend),
                        ),
                      ],
                      const Spacer(),
                      const SizedBox(height: AppSpacing.section),
                      BrandButton(
                        key: const Key('invite-register'),
                        label: p.valid
                            ? 'Зарегистрироваться и получить бонус'
                            : 'Зарегистрироваться',
                        onPressed: _register,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Heart in the brand gradient with a soft halo.
class _CareBadge extends StatelessWidget {
  const _CareBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 132,
      height: 132,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.peachSoft,
        border: Border.all(color: AppColors.peachTop, width: 10),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 88,
        height: 88,
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: AppGradients.brand,
        ),
        child: const Icon(
          Icons.favorite_rounded,
          color: AppColors.surface,
          size: 46,
        ),
      ),
    );
  }
}

class _GiftCard extends StatelessWidget {
  const _GiftCard({required this.invite});
  final InvitePreview invite;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.lg),
      decoration: const BoxDecoration(
        gradient: AppGradients.brand,
        borderRadius: AppRadii.cardBorder,
      ),
      child: Row(
        children: [
          const Icon(Icons.redeem_rounded, color: AppColors.surface, size: 36),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Подарок от друга',
                  style: AppType.subhead.copyWith(color: AppColors.surface),
                ),
                CountUpText(
                  value: invite.bonusUser,
                  duration: const Duration(milliseconds: 900),
                  format: (v) => '+${formatNumber(v)} YoCoin',
                  textKey: const Key('invite-bonus'),
                  maxLines: 1,
                  style: AppType.title2.copyWith(
                    color: AppColors.surface,
                    fontSize: 26,
                  ),
                ),
                Text(
                  '1 YoCoin = 1 ₸ — сразу после регистрации',
                  style: AppType.footnote.copyWith(color: AppColors.surface),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _HowItWorks extends StatelessWidget {
  const _HowItWorks({required this.invite, required this.friend});
  final InvitePreview invite;
  final String friend;

  @override
  Widget build(BuildContext context) {
    Widget row(IconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, color: AppColors.brandRed, size: 22),
          const SizedBox(width: AppSpacing.md),
          Expanded(child: Text(text, style: AppType.subhead)),
        ],
      ),
    );
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.cardBorder,
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          row(
            Icons.person_add_alt_1_rounded,
            'Зарегистрируйтесь — получите '
            '${formatNumber(invite.bonusUser)} YoCoin',
          ),
          row(
            Icons.shopping_bag_rounded,
            'Сделайте первый заказ — $friend получит '
            '${formatNumber(invite.bonusReferrer)} YoCoin',
          ),
        ],
      ),
    );
  }
}
