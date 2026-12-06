import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_config.dart';
import '../providers/address_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/orders_provider.dart';
import '../services/legal_settings_api.dart';
import '../services/push_service.dart';
import '../theme/app_theme.dart';
import '../widgets/profile/profile_menu.dart';
import '../widgets/push/push_prompt.dart';
import '../widgets/ui/subpage_header.dart';
import 'delete_account_screen.dart';
import 'dev/ui_gallery_screen.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.legalApi});

  /// Injected in tests; defaults to [LegalSettingsApi()].
  final LegalSettingsApi? legalApi;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  String _version = '';
  LegalUrls? _legal;
  PushPermission? _push;

  @override
  void initState() {
    super.initState();
    _loadVersion();
    _loadLegal();
    _loadPush();
  }

  Future<void> _loadPush() async {
    final push = PushService.instance;
    if (push == null) return;
    try {
      final p = await push.permission();
      if (mounted) setState(() => _push = p);
    } catch (_) {}
  }

  /// Not asked yet → our sheet, then the system prompt. Answered → the
  /// switch lives in the phone's settings (iOS asks only once).
  Future<void> _onPushTap() async {
    final push = PushService.instance;
    if (push == null) return;
    if (_push == PushPermission.notAsked) {
      final auth = context.read<AuthProvider>();
      final yes = await showPushAskSheet(context);
      if (yes != true || !mounted) return;
      await push.markAsked();
      final p = await push.enable(await auth.getAccessToken());
      if (mounted) setState(() => _push = p);
      return;
    }
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('settings-push-help'),
        title: Text(
          _push == PushPermission.granted
              ? 'Уведомления включены'
              : 'Уведомления выключены',
        ),
        content: const Text(
          'Включить или выключить их можно в настройках телефона: '
          'Настройки › YO market › Уведомления.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Понятно'),
          ),
        ],
      ),
    );
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() => _version = '${info.version} (сборка ${info.buildNumber})');
  }

  Future<void> _loadLegal() async {
    try {
      final urls = await (widget.legalApi ?? LegalSettingsApi()).getLegalUrls();
      if (!mounted) return;
      setState(() => _legal = urls);
    } catch (_) {
      // Legal section stays hidden on network error — non-critical
    }
  }

  Future<void> _openUrl(String rawUrl) async {
    final uri = Uri.tryParse(rawUrl);
    if (uri == null) {
      _showLinkError();
      return;
    }
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched && mounted) _showLinkError();
    } catch (_) {
      if (mounted) _showLinkError();
    }
  }

  void _showLinkError() {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Не удалось открыть ссылку')));
  }

  void _confirmLogout() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Выйти из аккаунта?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Отмена'),
          ),
          TextButton(
            key: const Key('settings-logout-confirm'),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () {
              ctx.read<OrdersProvider>().clearOrders();
              ctx.read<AddressProvider>().clear();
              ctx.read<AuthProvider>().logout();
              Navigator.pop(ctx);
              // Return to profile which will rebuild to guest view
              Navigator.of(context).pop();
            },
            child: const Text('Выйти'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isAuthenticated = context.watch<AuthProvider>().isAuthenticated;
    final legal = _legal;

    return Scaffold(
      backgroundColor: AppColors.peachBottom,
      body: SafeArea(
        bottom: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SubpageHeader(title: 'Настройки'),
            Expanded(
              child: ListView(
                key: const Key('settings-list'),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                children: [
                  if (legal != null && legal.hasAny) ...[
                    ProfileMenuGroup(
                      title: 'Правовая информация',
                      children: [
                        if (legal.privacyUrl.isNotEmpty)
                          ProfileMenuRow(
                            icon: Icons.privacy_tip_outlined,
                            title: 'Политика конфиденциальности',
                            onTap: () => _openUrl(legal.privacyUrl),
                          ),
                        if (legal.termsUrl.isNotEmpty)
                          ProfileMenuRow(
                            icon: Icons.description_outlined,
                            title: 'Условия использования',
                            onTap: () => _openUrl(legal.termsUrl),
                          ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.section),
                  ],
                  if (_push != null && isAuthenticated) ...[
                    ProfileMenuGroup(
                      title: 'Уведомления',
                      children: [
                        ProfileMenuRow(
                          key: const Key('settings-push'),
                          icon: Icons.notifications_active_outlined,
                          title: 'Push-уведомления',
                          value: _push == PushPermission.granted
                              ? 'Включены'
                              : 'Выключены',
                          onTap: _onPushTap,
                        ),
                      ],
                    ),
                    const SizedBox(height: AppSpacing.section),
                  ],
                  ProfileMenuGroup(
                    title: 'О приложении',
                    children: [
                      ProfileMenuRow(
                        key: const Key('settings-version'),
                        icon: Icons.info_outline_rounded,
                        title: 'Версия',
                        value: _version.isEmpty ? '…' : _version,
                        onTap: null,
                      ),
                    ],
                  ),
                  if (isAuthenticated) ...[
                    const SizedBox(height: AppSpacing.section),
                    ProfileMenuGroup(
                      title: 'Аккаунт',
                      children: [
                        ProfileMenuRow(
                          key: const Key('settings-logout'),
                          icon: Icons.logout_rounded,
                          title: 'Выйти',
                          destructive: true,
                          onTap: _confirmLogout,
                        ),
                        ProfileMenuRow(
                          key: const Key('settings-delete-account'),
                          icon: Icons.no_accounts_outlined,
                          title: 'Удалить аккаунт',
                          destructive: true,
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const DeleteAccountScreen(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  if (AppConfig.uiPreview) ...[
                    const SizedBox(height: AppSpacing.section),
                    ProfileMenuGroup(
                      title: 'Dev',
                      children: [
                        ProfileMenuRow(
                          icon: Icons.palette_outlined,
                          title: 'Галерея компонентов (dev)',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const UiGalleryScreen(),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
