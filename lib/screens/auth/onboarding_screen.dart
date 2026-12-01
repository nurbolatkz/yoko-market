import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../theme/app_theme.dart';
import '../../widgets/yo_market_logo.dart';
import '../../widgets/ui/app_button.dart';
import 'phone_screen.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((prefs) {
      prefs.setBool('onboarding_shown', true);
    });
  }

  void _startShopping() {
    Navigator.of(context).pop();
  }

  Future<void> _signIn() async {
    final success = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const PhoneScreen()));
    if (success == true && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      // Scrolls on small phones / large text; centred like before otherwise.
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: viewport.maxHeight),
              child: IntrinsicHeight(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Spacer(),
                      // Caption
                      Text(
                        'Добро пожаловать',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: AppColors.navyMuted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      // The client's logo image (not redrawn in code).
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: YoMarketLogo(height: 52),
                      ),
                      const SizedBox(height: 6),
                      // Tagline
                      Text(
                        'Всё для вашей семьи',
                        style: theme.textTheme.titleMedium?.copyWith(
                          color: AppColors.ink,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 20),
                      // Body description
                      Text(
                        'Любимые товары, удобная доставка и бонусы в одном приложении.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: AppColors.navyMuted,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 28),
                      // Two hints; they wrap under each other at large text.
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          Text(
                            'Покупайте без регистрации',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.navyMuted,
                            ),
                          ),
                          Text(
                            '•',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.border,
                            ),
                          ),
                          Text(
                            'Войдите, когда будете готовы',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: AppColors.navyMuted,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      // Buttons pinned to bottom
                      Padding(
                        padding: const EdgeInsets.only(bottom: 32),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            AppButton(
                              label: 'Начать покупки',
                              variant: AppButtonVariant.primary,
                              onPressed: _startShopping,
                            ),
                            const SizedBox(height: 12),
                            AppButton(
                              label: 'Войти в аккаунт',
                              variant: AppButtonVariant.secondary,
                              onPressed: _signIn,
                            ),
                          ],
                        ),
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
