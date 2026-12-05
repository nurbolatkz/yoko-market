import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../models/otp_request.dart';
import '../../providers/auth_provider.dart';
import '../../services/pending_invite.dart';
import '../../theme/app_theme.dart';
import '../../widgets/ui/app_button.dart';
import 'invite_code_screen.dart';

class OtpScreen extends StatefulWidget {
  const OtpScreen({
    super.key,
    required this.phone,
    required this.request,
    this.onSuccess,
    this.returnResultOnSuccess = false,
    this.fromCheckout = false,
    this.codeVerifier,
    this.resendCode,
    this.purposeLabel,
  });

  final String phone;

  /// Answer of request-otp: TTL, channel (WhatsApp / SMS), resend delay.
  final OtpRequest request;
  final VoidCallback? onSuccess;

  /// When true: verifies OTP and pops with `true` without updating AuthProvider
  /// state or calling [onSuccess]. Use for identity confirmation flows (e.g.
  /// account deletion) where a full login side-effect is undesirable.
  final bool returnResultOnSuccess;

  /// Passed through from PhoneScreen; may be used by downstream screens.
  final bool fromCheckout;

  /// Registration / password reset: checks the code without signing in
  /// (`/auth/verify-code`) and pops with what it returns (the ticket).
  final Future<String> Function(String code)? codeVerifier;

  /// New code for that purpose (same WhatsApp → SMS rules).
  final Future<OtpRequest> Function(OtpChannel? channel)? resendCode;

  /// Line under the headline, e.g. «для сброса пароля».
  final String? purposeLabel;

  /// Text for a failed code request — `too_many_requests` with the server's
  /// `retry_after` becomes «Попробуйте через 58 мин».
  static String resendErrorText(DioException e) =>
      _OtpScreenState.resendErrorText(e);

  @override
  State<OtpScreen> createState() => _OtpScreenState();
}

class _OtpScreenState extends State<OtpScreen> {
  // TTL and resend delay come from the server (request-otp answer).
  late OtpRequest _request = widget.request;
  OtpChannel get _channel => _request.channel;

  final _otpController = TextEditingController();
  final _otpFocusNode = FocusNode();

  String get _code => _otpController.text;

  bool _loading = false;
  bool _resending = false;
  bool _tooManyAttempts = false;
  bool _submitted = false; // prevents double-submit from auto-fill + button tap
  bool _hasError = false;
  String? _error;

  // Two separate counters managed by a single timer.
  // _ttlSeconds    — how long the current code is still valid (starts from widget.ttl = 300).
  // _resendSeconds — rate-limit cooldown before another OTP can be requested (starts from 60).
  late int _ttlSeconds;
  late int _resendSeconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startTimers();
  }

  void _startTimers() {
    _ttlSeconds = _request.ttl;
    _resendSeconds = _request.resendAfter;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      setState(() {
        if (_ttlSeconds > 0) _ttlSeconds--;
        if (_resendSeconds > 0) _resendSeconds--;
        if (_ttlSeconds == 0 && _resendSeconds == 0) t.cancel();
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _otpController.dispose();
    _otpFocusNode.dispose();
    super.dispose();
  }

  static String _formatTimer(int s) =>
      '${(s ~/ 60).toString().padLeft(2, '0')}:${(s % 60).toString().padLeft(2, '0')}';

  String _maskPhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 4) return phone;
    final last4 = digits.substring(digits.length - 4);
    return '+7 ••• ••• ${last4.substring(0, 2)} ${last4.substring(2)}';
  }

  Future<void> _verify() async {
    final code = _code.trim();
    if (code.length != 6 ||
        _loading ||
        _submitted ||
        _tooManyAttempts ||
        _ttlSeconds == 0) {
      return;
    }
    _submitted = true; // set before setState — blocks any concurrent call
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final verifier = widget.codeVerifier;
      if (verifier != null) {
        final ticket = await verifier(code);
        if (!mounted) return;
        Navigator.of(context).pop(ticket);
        return;
      }
      if (widget.returnResultOnSuccess) {
        await context.read<AuthProvider>().verifyOtpSilent(widget.phone, code);
        if (!mounted) return;
        Navigator.of(context).pop(true);
      } else {
        await context.read<AuthProvider>().login(widget.phone, code);
        if (!mounted) return;
        final auth = context.read<AuthProvider>();
        if ((auth.user?.fullName ?? '').isEmpty) {
          // New user: show invite code screen (pre-filled from deep link if
          // available), which then leads to ProfileSetupScreen.
          final pendingCode = await PendingInvite.consume();
          if (!mounted) return;
          await Navigator.of(context).push<void>(
            MaterialPageRoute(
              builder: (_) => InviteCodeScreen(pendingCode: pendingCode),
            ),
          );
          if (!mounted) return;
        }
        widget.onSuccess?.call();
        Navigator.of(context).pop(true);
      }
    } on DioException catch (e) {
      if (!mounted) return;
      final detail = _detail(e);
      if (detail == 'too_many_attempts') _tooManyAttempts = true;
      // Server expired the Redis key before the client timer hit zero (clock drift).
      // Force the client timer to zero so the verify button is disabled consistently.
      if (detail == 'code_expired') _ttlSeconds = 0;
      _submitted = false; // allow retry after a real error
      final hasError = detail == 'invalid_code';
      setState(() {
        _hasError = hasError;
        _error = _mapVerifyError(detail);
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// New code on the same channel, or [channel] (the SMS reserve).
  Future<void> _resend({OtpChannel? channel}) async {
    if (_resending || _resendSeconds > 0 || _loading) return;
    setState(() {
      _resending = true;
      _error = null;
      _hasError = false;
      _tooManyAttempts = false;
    });
    try {
      final wanted = channel ?? _channel;
      final custom = widget.resendCode;
      final next = custom != null
          ? await custom(wanted)
          : await context.read<AuthProvider>().requestLoginCode(
              widget.phone,
              channel: wanted,
            );
      if (!mounted) return;
      _otpController.clear();
      _hasError = false;
      _submitted = false;
      _request = next;
      _startTimers(); // fresh TTL and resend cooldown from the server
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() => _error = resendErrorText(e));
    } finally {
      if (mounted) setState(() => _resending = false);
    }
  }

  static String? _detail(DioException e) => (e.response?.data is Map)
      ? (e.response!.data as Map)['detail'] as String?
      : null;

  String _mapVerifyError(String? detail) => switch (detail) {
    'code_expired' => 'Код истёк. Запросите новый.',
    'too_many_attempts' => 'Превышено число попыток. Запросите новый код.',
    'invalid_code' => 'Неверный код. Попробуйте ещё раз.',
    _ => 'Ошибка соединения. Проверьте сеть.',
  };

  Future<void> _openWhatsApp() async {
    final ok = await launchUrl(
      Uri.parse('whatsapp://'),
      mode: LaunchMode.externalApplication,
    ).catchError((_) => false);
    if (!ok && mounted) {
      setState(
        () => _error = 'Не удалось открыть WhatsApp. Откройте его вручную.',
      );
    }
  }

  /// WhatsApp's «Скопировать код» → this button. Reads the clipboard only on
  /// tap (no surprise paste prompts on iOS).
  Future<void> _pasteCode() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final digits = (data?.text ?? '').replaceAll(RegExp(r'\D'), '');
    if (!mounted) return;
    if (digits.length != 6) {
      setState(() => _error = 'В буфере нет кода из 6 цифр.');
      return;
    }
    _otpController.text = digits;
    setState(() {
      _hasError = false;
      _error = null;
    });
    _verify();
  }

  /// Resend error text; `too_many_requests` with `retry_after` (the server's
  /// growing pause) becomes «Попробуйте через 58 мин».
  static String resendErrorText(DioException e) {
    final data = e.response?.data;
    final retry = data is Map ? (data['retry_after'] as num?)?.toInt() : null;
    if (_detail(e) == 'too_many_requests' && retry != null && retry > 0) {
      final m = (retry / 60).ceil();
      final when = m >= 60 ? '${(m / 60).ceil()} ч' : '$m мин';
      return 'Слишком много попыток. Попробуйте через $when.';
    }
    return _mapResendError(_detail(e));
  }

  static String _mapResendError(String? detail) => switch (detail) {
    'too_many_requests' => 'Слишком много запросов. Подождите минуту.',
    'whatsapp_not_available' =>
      'На этом номере нет WhatsApp. Получите код по SMS.',
    'otp_send_failed' => 'Не удалось отправить код. Попробуйте через минуту.',
    'sms_not_configured' => 'SMS-сервис временно недоступен.',
    'sms_send_failed' =>
      'Не удалось отправить SMS. Попробуйте снова через минуту.',
    'invalid_phone' => 'Неверный номер телефона.',
    _ => 'Ошибка соединения. Проверьте сеть.',
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final codeExpired = _ttlSeconds == 0;
    final canResend = _resendSeconds == 0 && !_resending && !_loading;
    final canVerify =
        !_loading && !_tooManyAttempts && !codeExpired && _code.length == 6;

    final viaWhatsApp = _channel == OtpChannel.whatsapp;
    final headline = _hasError
        ? 'Попробуйте ещё раз'
        : viaWhatsApp
        ? 'Проверьте WhatsApp'
        : 'Проверьте сообщения';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _hasError
              ? 'Неверный код'
              : (viaWhatsApp ? 'Код из WhatsApp' : 'Код из SMS'),
        ),
      ),
      body: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          24,
          24,
          MediaQuery.of(context).viewInsets.bottom + 32,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              headline,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              (viaWhatsApp
                      ? 'Отправили код в WhatsApp на ${_maskPhone(widget.phone)}'
                      : 'Отправили SMS с кодом на ${_maskPhone(widget.phone)}') +
                  (widget.purposeLabel != null
                      ? ' ${widget.purposeLabel}'
                      : ''),
              key: const Key('otp-sent-to'),
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.navyMuted,
              ),
            ),
            if (_request.whatsappUnavailable)
              Container(
                key: const Key('otp-whatsapp-unavailable'),
                margin: const EdgeInsets.only(top: 12),
                padding: const EdgeInsets.all(12),
                decoration: const BoxDecoration(
                  color: AppColors.warnSoft,
                  borderRadius: AppRadii.cardBorder,
                ),
                child: const Text(
                  'На этом номере нет WhatsApp — отправили код по SMS.',
                  style: TextStyle(
                    color: AppColors.warn,
                    fontSize: 13,
                    height: 1.4,
                  ),
                ),
              ),
            if (viaWhatsApp) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('otp-open-whatsapp'),
                      onPressed: _openWhatsApp,
                      icon: const Icon(Icons.chat_rounded, size: 18),
                      label: const Text('Открыть WhatsApp'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      key: const Key('otp-paste'),
                      onPressed: _loading ? null : _pasteCode,
                      icon: const Icon(Icons.content_paste_rounded, size: 18),
                      label: const Text('Вставить код'),
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            const SizedBox(height: 24),
            if (widget.fromCheckout)
              Container(
                margin: const EdgeInsets.only(bottom: 16),
                padding: const EdgeInsets.all(14),
                decoration: const BoxDecoration(
                  color: AppColors.peachSoft,
                  borderRadius: AppRadii.cardBorder,
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.shopping_bag_outlined,
                      color: AppColors.brandRed,
                      size: 20,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Ваши данные сохранятся — после входа вернём вас к оформлению.',
                        style: TextStyle(
                          color: AppColors.brandRed,
                          fontSize: 13,
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            // 6-cell OTP input
            GestureDetector(
              onTap: () => _otpFocusNode.requestFocus(),
              child: Stack(
                children: [
                  // Visual cells (non-interactive)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List.generate(
                      6,
                      (i) => _OtpCell(
                        char: i < _code.length ? _code[i] : '',
                        active:
                            !_hasError &&
                            !_tooManyAttempts &&
                            i == _code.length,
                        error:
                            _hasError || (_error != null && i < _code.length),
                      ),
                    ),
                  ),
                  // Transparent input field that captures keyboard
                  Positioned.fill(
                    child: Opacity(
                      opacity: 0,
                      child: TextField(
                        controller: _otpController,
                        focusNode: _otpFocusNode,
                        autofocus: true,
                        keyboardType: TextInputType.number,
                        autofillHints: const [AutofillHints.oneTimeCode],
                        textInputAction: TextInputAction.done,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        onChanged: (v) {
                          if (_hasError) {
                            setState(() {
                              _hasError = false;
                              _error = null;
                            });
                          }
                          setState(() {});
                          if (v.length == 6 && canVerify) _verify();
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (_tooManyAttempts)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  'Слишком много попыток. Запросите новый код через несколько минут.',
                  style: const TextStyle(
                    color: AppColors.error,
                    fontSize: 13,
                    height: 1.4,
                  ),
                  textAlign: TextAlign.center,
                ),
              )
            else if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  _error!,
                  style: const TextStyle(
                    color: AppColors.error,
                    fontSize: 13,
                    height: 1.4,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            const SizedBox(height: 24),
            AppButton(
              label: 'Подтвердить',
              loading: _loading,
              variant: canVerify
                  ? AppButtonVariant.primary
                  : AppButtonVariant.disabled,
              onPressed: canVerify ? _verify : null,
            ),
            const SizedBox(height: 16),
            Center(
              child: canResend
                  ? (_resending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : TextButton(
                            key: const Key('otp-resend'),
                            onPressed: () => _resend(),
                            child: Text(
                              viaWhatsApp
                                  ? 'Отправить код ещё раз в WhatsApp'
                                  : 'Отправить код повторно',
                              style: const TextStyle(
                                color: AppColors.brandRed,
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                          ))
                  : Text(
                      'Отправить повторно через ${_formatTimer(_resendSeconds)}',
                      key: const Key('otp-resend-timer'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: AppColors.navyMuted,
                        fontSize: 13,
                      ),
                    ),
            ),
            // SMS reserve: only after the same cooldown, so a slow WhatsApp
            // message is not doubled by an SMS.
            if (viaWhatsApp && canResend)
              Center(
                child: TextButton(
                  key: const Key('otp-sms-fallback'),
                  onPressed: () => _resend(channel: OtpChannel.sms),
                  child: const Text(
                    'Не пришёл? Получить код по SMS',
                    style: TextStyle(
                      color: AppColors.navyMuted,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            AppButton(
              label: 'Изменить номер',
              variant: AppButtonVariant.secondary,
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ),
      ),
    );
  }
}

class _OtpCell extends StatelessWidget {
  const _OtpCell({
    required this.char,
    required this.active,
    required this.error,
  });
  final String char;
  final bool active;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final borderColor = error
        ? AppColors.error
        : active
        ? AppColors.brandRed
        : AppColors.border;
    return Container(
      width: 44,
      height: 56,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadii.inputBorder,
        border: Border.all(
          color: borderColor,
          width: error || active ? 2 : 1.5,
        ),
      ),
      alignment: Alignment.center,
      child: char.isNotEmpty
          ? Text(
              char,
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            )
          : (active
                ? Container(width: 2, height: 24, color: AppColors.brandRed)
                : null),
    );
  }
}
