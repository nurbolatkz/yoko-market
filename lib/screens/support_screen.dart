import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/support_api.dart';
import '../theme/app_theme.dart';
import '../widgets/profile/profile_menu.dart';
import '../widgets/ui/app_illustration.dart';
import '../widgets/ui/empty_state.dart';
import '../widgets/ui/skeleton.dart';
import '../widgets/ui/subpage_header.dart';
import 'auth/account_recovery_screen.dart';

class SupportScreen extends StatefulWidget {
  const SupportScreen({super.key, this.api});

  /// Injected in tests; defaults to [SupportApi()].
  final SupportApi? api;

  @override
  State<SupportScreen> createState() => _SupportScreenState();
}

class _SupportScreenState extends State<SupportScreen> {
  late final _api = widget.api ?? SupportApi();

  List<_FaqNode> _roots = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final nodes = await _api.getTree();
      setState(() {
        _roots = _buildTree(nodes);
        _loading = false;
      });
    } on DioException catch (e) {
      setState(() {
        _error = e.message ?? 'Ошибка сети';
        _loading = false;
      });
    } catch (_) {
      setState(() {
        _error = 'Не удалось загрузить FAQ';
        _loading = false;
      });
    }
  }

  List<_FaqNode> _buildTree(List<Map<String, dynamic>> raw) {
    final roots = raw.where((n) => n['parent_id'] == null).toList();
    roots.sort(
      (a, b) => (a['sort_order'] as int).compareTo(b['sort_order'] as int),
    );

    return roots.map((r) {
      final children = raw.where((n) => n['parent_id'] == r['id']).toList()
        ..sort(
          (a, b) => (a['sort_order'] as int).compareTo(b['sort_order'] as int),
        );

      return _FaqNode(
        label: r['button_label'] as String,
        answer: r['bot_message'] as String,
        action: r['action'] as String,
        children: children
            .map(
              (c) => _FaqNode(
                label: c['button_label'] as String,
                answer: c['bot_message'] as String,
                action: c['action'] as String,
              ),
            )
            .toList(),
      );
    }).toList();
  }

  /// Shop's work number in WhatsApp. wa.me opens the app, or the web page
  /// that offers to install it.
  static const managerPhone = '+7 776 695 00 00';
  static final managerChat = Uri.parse(
    'https://wa.me/77766950000?text='
    '${Uri.encodeComponent('Здравствуйте! Вопрос по приложению YO market')}',
  );

  Future<void> _openManager() async {
    var opened = false;
    try {
      opened = await launchUrl(
        managerChat,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
    if (opened || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Не удалось открыть WhatsApp. Напишите нам: $managerPhone',
        ),
      ),
    );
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
            const SubpageHeader(title: 'Поддержка'),
            Expanded(child: _buildBody()),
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
          Skeleton(height: 76, radius: AppRadii.card),
          SizedBox(height: AppSpacing.section),
          Skeleton(height: 220, radius: AppRadii.card),
        ],
      );
    }

    if (_error != null) {
      return SingleChildScrollView(
        child: EmptyState(
          key: const Key('support-error'),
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

    return ListView(
      key: const Key('support-list'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        _ContactCard(onTap: _openManager),
        const SizedBox(height: AppSpacing.section),
        if (_roots.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
            child: Semantics(
              header: true,
              child: Text(
                'Часто задаваемые вопросы',
                style: AppType.footnote.copyWith(
                  color: AppColors.navyMuted,
                  fontWeight: FontWeight.w400,
                ),
              ),
            ),
          ),
          Material(
            color: AppColors.surface,
            borderRadius: AppRadii.cardBorder,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < _roots.length; i++) ...[
                  if (i > 0)
                    const Divider(
                      height: 1,
                      indent: 16,
                      color: AppColors.border,
                    ),
                  _FaqTile(node: _roots[i], onOpenManager: _openManager),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.section),
        ],
        ProfileMenuGroup(
          children: [
            ProfileMenuRow(
              key: const Key('support-recovery'),
              icon: Icons.manage_accounts_outlined,
              title: 'Восстановить аккаунт',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const AccountRecoveryScreen(),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

// ── Contact card ──────────────────────────────────────────────────────────────

/// «Написать менеджеру» — the main way to get help: white card with the
/// brand icon, WhatsApp number and chevron; the whole card is the button.
class _ContactCard extends StatelessWidget {
  const _ContactCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label:
          'Написать менеджеру в WhatsApp, ${_SupportScreenState.managerPhone}',
      excludeSemantics: true,
      child: Material(
        key: const Key('support-contact'),
        color: AppColors.surface,
        borderRadius: AppRadii.cardBorder,
        child: InkWell(
          borderRadius: AppRadii.cardBorder,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 8, 14),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(
                    gradient: AppGradients.brand,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.headset_mic_rounded,
                    color: AppColors.surface,
                    size: 24,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Написать менеджеру',
                        style: AppType.body.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        'WhatsApp ${_SupportScreenState.managerPhone}',
                        style: AppType.subhead.copyWith(
                          color: AppColors.navyMuted,
                        ),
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
      ),
    );
  }
}

// ── FAQ tile ──────────────────────────────────────────────────────────────────

class _FaqTile extends StatefulWidget {
  const _FaqTile({required this.node, required this.onOpenManager});

  final _FaqNode node;
  final VoidCallback onOpenManager;

  @override
  State<_FaqTile> createState() => _FaqTileState();
}

class _FaqTileState extends State<_FaqTile> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final node = widget.node;
    final hasChildren = node.children.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ToggleRow(
          label: node.label,
          expanded: _expanded,
          strong: true,
          onTap: () => setState(() => _expanded = !_expanded),
        ),
        if (_expanded)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
            child: hasChildren
                ? _ChildList(
                    children: node.children,
                    onOpenManager: widget.onOpenManager,
                  )
                : _Answer(node: node, onOpenManager: widget.onOpenManager),
          ),
      ],
    );
  }
}

/// Question row: wraps at any text size, 52 pt min, chevron turns.
class _ToggleRow extends StatelessWidget {
  const _ToggleRow({
    required this.label,
    required this.expanded,
    required this.onTap,
    this.strong = false,
  });

  final String label;
  final bool expanded;
  final VoidCallback onTap;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      expanded: expanded,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: EdgeInsets.fromLTRB(strong ? 16 : 12, 12, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: (strong ? AppType.body : AppType.subhead).copyWith(
                      color: AppColors.ink,
                      fontWeight: strong ? FontWeight.w600 : FontWeight.w500,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedRotation(
                  turns: expanded ? 0.5 : 0,
                  duration: reduce
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  child: const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    color: AppColors.navyMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Answer extends StatelessWidget {
  const _Answer({required this.node, required this.onOpenManager});

  final _FaqNode node;
  final VoidCallback onOpenManager;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (node.answer.isNotEmpty)
          Text(
            node.answer,
            style: AppType.subhead.copyWith(color: AppColors.navyMuted),
          ),
        if (node.action == 'open_manager') ...[
          const SizedBox(height: AppSpacing.md),
          _ContactButton(onTap: onOpenManager),
        ],
      ],
    );
  }
}

// ── Child list inside expanded tile ──────────────────────────────────────────

class _ChildList extends StatefulWidget {
  const _ChildList({required this.children, required this.onOpenManager});

  final List<_FaqNode> children;
  final VoidCallback onOpenManager;

  @override
  State<_ChildList> createState() => _ChildListState();
}

class _ChildListState extends State<_ChildList> {
  int? _openIndex;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < widget.children.length; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: AppColors.peachBottom,
              borderRadius: BorderRadius.circular(12),
              clipBehavior: Clip.antiAlias,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _ToggleRow(
                    label: widget.children[i].label,
                    expanded: _openIndex == i,
                    onTap: () =>
                        setState(() => _openIndex = _openIndex == i ? null : i),
                  ),
                  if (_openIndex == i)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: _Answer(
                        node: widget.children[i],
                        onOpenManager: widget.onOpenManager,
                      ),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

// ── Contact button ────────────────────────────────────────────────────────────

class _ContactButton extends StatelessWidget {
  const _ContactButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: const Icon(Icons.send_rounded, size: 18),
      label: Text(
        'Написать менеджеру',
        style: AppType.subhead.copyWith(
          color: AppColors.brandRed,
          fontWeight: FontWeight.w600,
        ),
      ),
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.brandRed,
        side: const BorderSide(color: AppColors.brandRed),
        minimumSize: const Size.fromHeight(AppSpacing.minTouch),
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadii.buttonBorder,
        ),
      ),
    );
  }
}

// ── Data model ────────────────────────────────────────────────────────────────

class _FaqNode {
  const _FaqNode({
    required this.label,
    required this.answer,
    required this.action,
    this.children = const [],
  });

  final String label;
  final String answer;
  final String action;
  final List<_FaqNode> children;
}
