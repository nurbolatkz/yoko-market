import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../providers/auth_provider.dart';
import '../../services/fast_login_service.dart';
import '../../services/password_auth_api.dart';
import '../../services/pending_invite.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui/app_button.dart';
import 'fast_login_setup_screen.dart';
import 'invite_code_screen.dart';
import 'otp_screen.dart';

/// Phone + password sign-in (waiting-backend-endpoints/password-auth.md).
///
/// [PasswordAuthFlow] wires the steps; the screens below are the steps:
/// [PasswordLoginScreen] (existing customer) and [CreatePasswordScreen]
/// (after a register / reset code). The code step reuses [OtpScreen] with
/// its WhatsApp → SMS reserve and the server's growing resend pauses.
abstract final class PasswordAuthFlow {
  /// From the phone screen: password for an existing customer, a code and a
  /// new password for a new one. Returns true when signed in.
  static Future<bool> start(BuildContext context, String phone) async {
    final status = await context.read<AuthProvider>().checkPhone(phone);
    if (!context.mounted) return false;
    if (!status.exists) return register(context, phone);
    if (!status.hasPassword) {
      // Signed in with codes only so far: confirm the number, set a password.
      return reset(context, phone, firstPassword: true);
    }
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => PasswordLoginScreen(phone: phone)),
    );
    return ok ?? false;
  }

  static Future<bool> register(BuildContext context, String phone) async {
    final ticket = await _code(context, phone, CodePurpose.register);
    if (ticket == null || !context.mounted) return false;
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CreatePasswordScreen(
          phone: phone,
          ticket: ticket,
          purpose: CodePurpose.register,
        ),
      ),
    );
    if (ok != true || !context.mounted) return false;
    // New customer: invite code → (fast login) → name and city, as today.
    final pendingCode = await PendingInvite.consume();
    if (!context.mounted) return true;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => InviteCodeScreen(pendingCode: pendingCode),
      ),
    );
    return true;
  }

  /// «Забыли пароль?» (or the first password of a code-only customer).
  static Future<bool> reset(
    BuildContext context,
    String phone, {
    bool firstPassword = false,
  }) async {
    final ticket = await _code(context, phone, CodePurpose.reset);
    if (ticket == null || !context.mounted) return false;
    final ok = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => CreatePasswordScreen(
          phone: phone,
          ticket: ticket,
          purpose: CodePurpose.reset,
          firstPassword: firstPassword,
        ),
      ),
    );
    if (ok != true || !context.mounted) return false;
    await offerFastLogin(context);
    return true;
  }

  /// Code screen for [purpose]; returns the ticket, or null when left.
  static Future<String?> _code(
    BuildContext context,
    String phone,
    CodePurpose purpose,
  ) async {
    final auth = context.read<AuthProvider>();
    final request = await auth.requestPurposeCode(phone, purpose);
    if (!context.mounted) return null;
    return Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => OtpScreen(
          phone: phone,
          request: request,
          purposeLabel: purpose == CodePurpose.reset
              ? 'для нового пароля'
              : 'для регистрации',
          codeVerifier: (code) => auth.verifyPurposeCode(phone, code, purpose),
          resendCode: (channel) =>
              auth.requestPurposeCode(phone, purpose, channel: channel),
        ),
      ),
    );
  }

  /// Face ID / PIN after signing in, once — unless already set up.
  static Future<void> offerFastLogin(
    BuildContext context, {
    FastLoginService? service,
  }) async {
    if (!AppConfig.fastLoginEnabled) return;
    var enabled = false;
    try {
      enabled = await (service ?? FastLoginService()).isEnabled();
    } catch (_) {}
    if (enabled || !context.mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(builder: (_) => const FastLoginSetupScreen()),
    );
  }
}

String? _detail(DioException e) => e.response?.data is Map
    ? (e.response!.data as Map)['detail'] as String?
    : null;

int? _intField(DioException e, String key) => e.response?.data is Map
    ? ((e.response!.data as Map)[key] as num?)?.toInt()
    : null;

String _maskPhone(String phone) {
  final d = phone.replaceAll(RegExp(r'\D'), '');
  if (d.length < 4) return phone;
  return '+7 ••• ••• ${d.substring(d.length - 4, d.length - 2)} '
      '${d.substring(d.length - 2)}';
}

// ── Password sign-in ────────────────────────────────────────────────────────

/// Existing customer: password, «Забыли пароль?», «Войти по коду».
/// Wrong password → attempts left; 5 wrong → locked with a countdown
/// (code sign-in still works). Pops with true when signed in.
class PasswordLoginScreen extends StatefulWidget {
  const PasswordLoginScreen({super.key, required this.phone, this.fastLogin});

  final String phone;

  /// Injected in tests.
  final FastLoginService? fastLogin;

  @override
  State<PasswordLoginScreen> createState() => _PasswordLoginScreenState();
}

class _PasswordLoginScreenState extends State<PasswordLoginScreen> {
  final _password = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;
  int _lockedSeconds = 0;
  Timer? _lockTimer;

  @override
  void dispose() {
    _lockTimer?.cancel();
    _password.dispose();
    super.dispose();
  }

  void _startLock(int seconds) {
    _lockTimer?.cancel();
    setState(() => _lockedSeconds = seconds);
    _lockTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return t.cancel();
      setState(() {
        _lockedSeconds--;
        if (_lockedSeconds <= 0) {
          _lockedSeconds = 0;
          _error = null;
          t.cancel();
        }
      });
    });
  }

  Future<void> _login() async {
    if (_loading || _password.text.isEmpty || _lockedSeconds > 0) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      await context.read<AuthProvider>().loginWithPassword(
        widget.phone,
        _password.text,
      );
      if (!mounted) return;
      await PasswordAuthFlow.offerFastLogin(context, service: widget.fastLogin);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on DioException catch (e) {
      if (!mounted) return;
      switch (_detail(e)) {
        case 'invalid_credentials':
          final left = _intField(e, 'attempts_left');
          setState(
            () => _error = left != null
                ? 'Неверный пароль. Осталось попыток: $left.'
                : 'Неверный пароль.',
          );
        case 'account_locked':
          setState(() => _error = 'Слишком много попыток.');
          _startLock(_intField(e, 'retry_after') ?? 900);
        case 'no_password':
          final ok = await PasswordAuthFlow.reset(
            context,
            widget.phone,
            firstPassword: true,
          );
          if (ok && mounted) Navigator.of(context).pop(true);
        default:
          setState(
            () => _error = 'Ошибка соединения. Проверьте интернет и повторите.',
          );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _forgot() async {
    try {
      final ok = await PasswordAuthFlow.reset(context, widget.phone);
      if (ok && mounted) Navigator.of(context).pop(true);
    } on DioException catch (e) {
      if (mounted) setState(() => _error = OtpScreen.resendErrorText(e));
    }
  }

  Future<void> _codeLogin() async {
    try {
      final auth = context.read<AuthProvider>();
      final request = await auth.requestLoginCode(widget.phone);
      if (!mounted) return;
      final ok = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => OtpScreen(phone: widget.phone, request: request),
        ),
      );
      if (ok == true && mounted) Navigator.of(context).pop(true);
    } on DioException catch (e) {
      if (mounted) setState(() => _error = OtpScreen.resendErrorText(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = _lockedSeconds > 0;
    final mm = (_lockedSeconds ~/ 60).toString().padLeft(2, '0');
    final ss = (_lockedSeconds % 60).toString().padLeft(2, '0');
    return Scaffold(
      appBar: AppBar(title: const Text('Вход')),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          16,
          24,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Введите пароль', style: AppType.title2),
            const SizedBox(height: 4),
            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  _maskPhone(widget.phone),
                  style: AppType.subhead.copyWith(color: AppColors.navyMuted),
                ),
                TextButton(
                  key: const Key('password-change-phone'),
                  onPressed: () => Navigator.of(context).pop(),
                  child: const Text('Изменить'),
                ),
              ],
            ),
            const SizedBox(height: 16),
            _PasswordField(
              key: const Key('password-field'),
              controller: _password,
              label: 'Пароль',
              obscure: _obscure,
              onToggle: () => setState(() => _obscure = !_obscure),
              onChanged: (_) => setState(() {
                if (!locked) _error = null;
              }),
              onSubmitted: (_) => _login(),
              autofocus: true,
              autofill: const [AutofillHints.password],
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                locked ? '$_error Попробуйте через $mm:$ss.' : _error!,
                key: const Key('password-error'),
                style: AppType.subhead.copyWith(color: AppColors.error),
              ),
            ],
            const SizedBox(height: 20),
            AppButton(
              key: const Key('password-login'),
              label: 'Войти',
              loading: _loading,
              variant: _password.text.isNotEmpty && !locked
                  ? AppButtonVariant.primary
                  : AppButtonVariant.disabled,
              onPressed: _login,
            ),
            const SizedBox(height: 8),
            TextButton(
              key: const Key('password-forgot'),
              onPressed: _loading ? null : _forgot,
              child: const Text('Забыли пароль?'),
            ),
            TextButton(
              key: const Key('password-code-login'),
              onPressed: _loading ? null : _codeLogin,
              child: const Text('Войти по коду'),
            ),
          ],
        ),
      ),
    );
  }
}

// ── New password (registration / reset) ─────────────────────────────────────

/// Password + repeat with live rules (8+ characters, letters and digits,
/// not the phone number). Pops with true when the account is signed in.
class CreatePasswordScreen extends StatefulWidget {
  const CreatePasswordScreen({
    super.key,
    required this.phone,
    required this.ticket,
    required this.purpose,
    this.firstPassword = false,
  });

  final String phone;
  final String ticket;
  final CodePurpose purpose;

  /// Code-only customer setting a password for the first time.
  final bool firstPassword;

  @override
  State<CreatePasswordScreen> createState() => _CreatePasswordScreenState();
}

class _CreatePasswordScreenState extends State<CreatePasswordScreen> {
  final _password = TextEditingController();
  final _repeat = TextEditingController();
  bool _obscure = true;
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  bool get _long => _password.text.length >= 8;
  bool get _mixed =>
      RegExp(r'\d').hasMatch(_password.text) &&
      passwordLetter.hasMatch(_password.text);
  bool get _matches =>
      _repeat.text.isNotEmpty && _repeat.text == _password.text;
  bool get _valid =>
      passwordProblem(_password.text, phone: widget.phone) == null && _matches;

  static String _reasonText(String? reason) => switch (reason) {
    'too_short' => 'Пароль короче 8 символов.',
    'no_digit' => 'Добавьте хотя бы одну цифру.',
    'no_letter' => 'Добавьте хотя бы одну букву.',
    'same_as_phone' => 'Пароль не должен совпадать с номером телефона.',
    _ => 'Пароль слишком простой.',
  };

  Future<void> _save() async {
    if (!_valid || _loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    final auth = context.read<AuthProvider>();
    try {
      if (widget.purpose == CodePurpose.register) {
        await auth.register(widget.phone, widget.ticket, _password.text);
      } else {
        await auth.resetPassword(widget.phone, widget.ticket, _password.text);
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on DioException catch (e) {
      if (!mounted) return;
      final data = e.response?.data;
      setState(
        () => _error = switch (_detail(e)) {
          'weak_password' => _reasonText(
            data is Map ? data['reason'] as String? : null,
          ),
          'invalid_ticket' => 'Код устарел. Вернитесь и запросите новый.',
          'phone_taken' => 'Этот номер уже зарегистрирован. Войдите по паролю.',
          _ => 'Ошибка соединения. Проверьте интернет и повторите.',
        },
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final register = widget.purpose == CodePurpose.register;
    final samePhone =
        passwordProblem(_password.text, phone: widget.phone) == 'same_as_phone';
    return Scaffold(
      appBar: AppBar(title: Text(register ? 'Регистрация' : 'Новый пароль')),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          16,
          24,
          MediaQuery.viewInsetsOf(context).bottom + 24,
        ),
        child: AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                register || widget.firstPassword
                    ? 'Придумайте пароль'
                    : 'Задайте новый пароль',
                style: AppType.title2,
              ),
              const SizedBox(height: 4),
              Text(
                register
                    ? 'С ним вы будете входить без кода.'
                    : 'Остальные устройства выйдут из аккаунта.',
                style: AppType.subhead.copyWith(color: AppColors.navyMuted),
              ),
              const SizedBox(height: 16),
              _PasswordField(
                key: const Key('new-password'),
                controller: _password,
                label: 'Пароль',
                obscure: _obscure,
                onToggle: () => setState(() => _obscure = !_obscure),
                onChanged: (_) => setState(() => _error = null),
                autofocus: true,
                autofill: const [AutofillHints.newPassword],
              ),
              const SizedBox(height: 10),
              _Rule(ok: _long, text: 'Не меньше 8 символов'),
              _Rule(ok: _mixed, text: 'Буквы и цифры'),
              if (samePhone)
                const _Rule(ok: false, text: 'Не совпадает с номером телефона'),
              const SizedBox(height: 12),
              _PasswordField(
                key: const Key('repeat-password'),
                controller: _repeat,
                label: 'Повторите пароль',
                obscure: _obscure,
                onChanged: (_) => setState(() => _error = null),
                onSubmitted: (_) => _save(),
                autofill: const [AutofillHints.newPassword],
                errorText: _repeat.text.isNotEmpty && !_matches
                    ? 'Пароли не совпадают'
                    : null,
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  key: const Key('create-password-error'),
                  style: AppType.subhead.copyWith(color: AppColors.error),
                ),
              ],
              const SizedBox(height: 20),
              AppButton(
                key: const Key('create-password-save'),
                label: register ? 'Создать аккаунт' : 'Сохранить и войти',
                loading: _loading,
                variant: _valid
                    ? AppButtonVariant.primary
                    : AppButtonVariant.disabled,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule({required this.ok, required this.text});
  final bool ok;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
            size: 18,
            color: ok ? AppColors.success : AppColors.navyMuted,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: AppType.subhead.copyWith(
                color: ok ? AppColors.success : AppColors.navyMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PasswordField extends StatelessWidget {
  const _PasswordField({
    super.key,
    required this.controller,
    required this.label,
    required this.obscure,
    required this.onChanged,
    this.onToggle,
    this.onSubmitted,
    this.autofocus = false,
    this.autofill = const [],
    this.errorText,
  });

  final TextEditingController controller;
  final String label;
  final bool obscure;
  final ValueChanged<String> onChanged;
  final VoidCallback? onToggle;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;
  final List<String> autofill;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      autofocus: autofocus,
      autofillHints: autofill,
      enableSuggestions: false,
      autocorrect: false,
      keyboardType: TextInputType.visiblePassword,
      textInputAction: onSubmitted != null
          ? TextInputAction.done
          : TextInputAction.next,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      style: AppType.body,
      decoration: InputDecoration(
        labelText: label,
        errorText: errorText,
        prefixIcon: const Icon(Icons.lock_outline_rounded),
        suffixIcon: onToggle == null
            ? null
            : IconButton(
                tooltip: obscure ? 'Показать пароль' : 'Скрыть пароль',
                icon: Icon(
                  obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
                onPressed: onToggle,
              ),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
