import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/push_service.dart';
import '../../theme/app_theme.dart';
import '../ui/app_button.dart';
import '../ui/brand_button.dart';

/// Asks for push once, right after the first order — the moment the
/// customer wants to hear «заказ в пути». A soft sheet first; the system
/// prompt only after «Включить», so a «Не сейчас» keeps the system prompt
/// for later (Settings › «Уведомления»).
class PushAskOnce extends StatefulWidget {
  const PushAskOnce({
    super.key,
    this.delay = const Duration(milliseconds: 1400),
  });

  /// Lets the order-placed check and confetti play first.
  final Duration delay;

  @override
  State<PushAskOnce> createState() => _PushAskOnceState();
}

class _PushAskOnceState extends State<PushAskOnce> {
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(widget.delay, _maybeAsk);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _maybeAsk() async {
    final push = PushService.instance;
    if (push == null || !mounted) return;
    if (!await push.shouldAsk() || !mounted) return;
    await push.markAsked();
    if (!mounted) return;
    final yes = await showPushAskSheet(context);
    if (yes != true || !mounted) return;
    final token = await context.read<AuthProvider>().getAccessToken();
    await push.enable(token);
  }

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}

/// «Сообщим, когда заказ в пути» — true when the customer taps «Включить».
Future<bool?> showPushAskSheet(BuildContext context) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        key: const Key('push-ask'),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Center(
              child: Container(
                width: 64,
                height: 64,
                decoration: const BoxDecoration(
                  gradient: AppGradients.brand,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.notifications_active_rounded,
                  color: AppColors.surface,
                  size: 32,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            Text(
              'Сообщим, когда заказ в пути',
              textAlign: TextAlign.center,
              style: AppType.title2.copyWith(color: AppColors.ink),
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              'Статус заказа, начисление кэшбэка и подарки — '
              'без рекламы каждый день.',
              textAlign: TextAlign.center,
              style: AppType.body.copyWith(color: AppColors.navyMuted),
            ),
            const SizedBox(height: AppSpacing.xl),
            BrandButton(
              key: const Key('push-ask-yes'),
              label: 'Включить уведомления',
              onPressed: () => Navigator.pop(ctx, true),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppButton(
              key: const Key('push-ask-later'),
              label: 'Не сейчас',
              variant: AppButtonVariant.secondary,
              onPressed: () => Navigator.pop(ctx, false),
            ),
          ],
        ),
      ),
    ),
  );
}

/// A push that arrives while the app is open: a floating banner with
/// «Открыть».
void showPushBanner(
  BuildContext context,
  PushMessage message, {
  required VoidCallback onOpen,
}) {
  final title = message.title?.trim() ?? '';
  final body = message.body?.trim() ?? '';
  if (title.isEmpty && body.isEmpty) return;
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        key: const Key('push-banner'),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
        persist: false,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (title.isNotEmpty)
              Text(
                title,
                style: AppType.headline.copyWith(color: AppColors.surface),
              ),
            if (body.isNotEmpty)
              Text(
                body,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: AppType.footnote.copyWith(
                  color: AppColors.surface,
                  fontWeight: FontWeight.w400,
                ),
              ),
          ],
        ),
        action: SnackBarAction(
          label: 'Открыть',
          textColor: AppColors.brandYellow,
          onPressed: onOpen,
        ),
      ),
    );
}
