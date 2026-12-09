import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../theme/app_theme.dart';
import '../../utils/format.dart';
import '../ui/brand_button.dart';
import '../ui/celebration.dart';
import '../ui/motion.dart';

/// Full-screen «+N YoCoin» moment: a gift pops in, confetti falls and the
/// amount counts up. Used when the invited friend gets the sign-up bonus
/// and when the inviter is paid for the friend's first order.
///
/// Keys: `reward-celebration`, `reward-amount`, `reward-done`.
Future<void> showRewardCelebration(
  BuildContext context, {
  required int amount,
  required String title,
  required String subtitle,
  String button = 'Отлично',
}) {
  return Navigator.of(context).push<void>(
    PageRouteBuilder<void>(
      opaque: false,
      barrierDismissible: false,
      transitionDuration: Motion.reduced(context)
          ? Duration.zero
          : const Duration(milliseconds: 260),
      pageBuilder: (_, _, _) => RewardCelebration(
        amount: amount,
        title: title,
        subtitle: subtitle,
        button: button,
      ),
      transitionsBuilder: (_, a, _, child) =>
          FadeTransition(opacity: a, child: child),
    ),
  );
}

class RewardCelebration extends StatefulWidget {
  const RewardCelebration({
    super.key,
    required this.amount,
    required this.title,
    required this.subtitle,
    this.button = 'Отлично',
  });

  final int amount;
  final String title;
  final String subtitle;
  final String button;

  @override
  State<RewardCelebration> createState() => _RewardCelebrationState();
}

class _RewardCelebrationState extends State<RewardCelebration>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void initState() {
    super.initState();
    HapticFeedback.mediumImpact();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_pop.status != AnimationStatus.dismissed) return;
    if (Motion.reduced(context)) {
      _pop.value = 1;
    } else {
      _pop.forward();
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('reward-celebration'),
      backgroundColor: AppColors.peachBottom,
      body: ConfettiBurst(
        delay: const Duration(milliseconds: 250),
        child: SafeArea(
          child: LayoutBuilder(
            // Large text on a small phone scrolls instead of overflowing.
            builder: (context, box) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight - 40),
                child: IntrinsicHeight(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Spacer(),
                      Center(
                        child: ScaleTransition(
                          scale: CurvedAnimation(
                            parent: _pop,
                            curve: Curves.elasticOut,
                          ),
                          child: Container(
                            width: 128,
                            height: 128,
                            decoration: const BoxDecoration(
                              gradient: AppGradients.brand,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.redeem_rounded,
                              color: AppColors.surface,
                              size: 64,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.section),
                      Semantics(
                        label: '+${formatNumber(widget.amount)} YoCoin',
                        excludeSemantics: true,
                        child: CountUpText(
                          value: widget.amount,
                          duration: const Duration(milliseconds: 900),
                          format: (v) => '+${formatNumber(v)} YoCoin',
                          textKey: const Key('reward-amount'),
                          textAlign: TextAlign.center,
                          maxLines: 1,
                          style: AppType.largeTitle.copyWith(
                            color: AppColors.brandRed,
                            fontSize: 40,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        widget.title,
                        textAlign: TextAlign.center,
                        style: AppType.title2,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        widget.subtitle,
                        textAlign: TextAlign.center,
                        style: AppType.subhead.copyWith(
                          color: AppColors.navyMuted,
                        ),
                      ),
                      const Spacer(),
                      BrandButton(
                        key: const Key('reward-done'),
                        label: widget.button,
                        onPressed: () => Navigator.of(context).pop(),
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
