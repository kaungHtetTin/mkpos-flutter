import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/network/api_client.dart';
import '../../core/ui/mk_ui.dart';
import '../../core/ui/reference_icon.dart';
import 'auth_controller.dart';
import 'auth_copy.dart';
import 'auth_frame.dart';

class PasswordResetScreen extends StatefulWidget {
  final AuthController auth;
  const PasswordResetScreen({super.key, required this.auth});
  @override
  State<PasswordResetScreen> createState() => _PasswordResetScreenState();
}

class _PasswordResetScreenState extends State<PasswordResetScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController(), _code = TextEditingController();
  final _password = TextEditingController(),
      _confirmation = TextEditingController();
  bool _sent = false, _busy = false, _done = false;
  DateTime? _resendAt;
  Timer? _timer;
  String? _message, _error;
  Map<String, String> _errors = {};
  AuthCopy get t => AuthCopy(widget.auth.myanmar);
  int get _seconds => _resendAt == null
      ? 0
      : ((_resendAt!.difference(DateTime.now()).inMilliseconds) / 1000)
            .ceil()
            .clamp(0, 3600);
  @override
  void dispose() {
    _timer?.cancel();
    for (final field in [_email, _code, _password, _confirmation]) {
      field.dispose();
    }
    super.dispose();
  }

  void _clear(String key) {
    if (_errors.containsKey(key)) setState(() => _errors.remove(key));
  }

  void _failure(Object failure) {
    _error = failure is ApiException
        ? failure.message
        : 'Unable to complete this request. Please try again.';
    final errors = failure is ApiException
        ? (failure.payload?['errors'])
        : null;
    if (errors is Map) {
      _errors = errors.map(
        (key, value) => MapEntry(
          key.toString(),
          value is List && value.isNotEmpty
              ? value.first.toString()
              : value.toString(),
        ),
      );
    }
  }

  Future<void> _send({bool resend = false}) async {
    if (_busy ||
        (resend && _seconds > 0) ||
        (!resend && !_form.currentState!.validate())) {
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _errors = {};
    });
    try {
      final result = await widget.auth.api.request(
        '/auth/forgot-password',
        method: 'POST',
        authenticated: false,
        body: {'email': _email.text.trim().toLowerCase()},
      );
      if (!mounted) return;
      setState(() {
        _sent = true;
        _message = result is Map && result['message'] is String
            ? result['message'] as String
            : 'Check your email. The reset code expires after 10 minutes.';
        final delay = result is Map && result['resend_after'] is num
            ? (result['resend_after'] as num).toInt()
            : 60;
        _resendAt = DateTime.now().add(Duration(seconds: delay.clamp(1, 3600)));
      });
      _timer?.cancel();
      _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted || _seconds == 0) timer.cancel();
        if (mounted) setState(() {});
      });
    } catch (failure) {
      if (mounted) setState(() => _failure(failure));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reset() async {
    if (_busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _errors = {};
    });
    try {
      await widget.auth.api.request(
        '/auth/reset-password',
        method: 'POST',
        authenticated: false,
        body: {
          'email': _email.text.trim().toLowerCase(),
          'code': _code.text.trim(),
          'password': _password.text,
          'password_confirmation': _confirmation.text,
        },
      );
      if (!mounted) return;
      _timer?.cancel();
      _code.clear();
      _password.clear();
      _confirmation.clear();
      setState(() {
        _done = true;
        _message = 'Password updated. Sign in with your new password.';
      });
    } catch (failure) {
      if (mounted) setState(() => _failure(failure));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.auth,
    builder: (context, _) => AuthFrame(
      auth: widget.auth,
      title: 'Forgot password',
      back: true,
      busy: _busy,
      child: Form(
        key: _form,
        child: MkStack(
          children: [
            if (_message != null)
              MkNotice(
                message: t(_message!),
                tone: _done ? MkTone.success : MkTone.info,
              ),
            if (_error != null)
              MkNotice(message: t(_error!), tone: MkTone.danger),
            if (!_done) ...[
              Text(
                t(
                  _sent
                      ? 'Check your email. The reset code expires after 10 minutes.'
                      : 'Enter your business owner email to receive a reset code.',
                ),
              ),
              MkTextField(
                key: const ValueKey('reset-email'),
                stackedLabel: true,
                hint: 'owner@example.com',
                prefix: const Center(
                  widthFactor: 1,
                  child: MkReferenceIcon('mail', size: 20),
                ),
                label: t('Email'),
                controller: _email,
                required: true,
                enabled: !_busy,
                readOnly: _sent,
                keyboardType: TextInputType.emailAddress,
                autocorrect: false,
                autofillHints: const [AutofillHints.email],
                error: _errors['email'],
                validator: (value) => emailError(value, t),
                onChanged: (_) => _clear('email'),
                textInputAction: TextInputAction.done,
                onSubmitted: _sent ? null : (_) => _send(),
              ),
              if (_sent) ...[
                MkTextField(
                  key: const ValueKey('reset-code'),
                  stackedLabel: true,
                  label: t('Reset code'),
                  controller: _code,
                  required: true,
                  enabled: !_busy,
                  keyboardType: TextInputType.number,
                  autofillHints: const [AutofillHints.oneTimeCode],
                  error: _errors['code'],
                  textInputAction: TextInputAction.next,
                  onChanged: (_) => _clear('code'),
                  validator: (value) =>
                      RegExp(r'^\d{6}$').hasMatch(value?.trim() ?? '')
                      ? null
                      : t('Enter the 6-digit code.'),
                ),
                MkPasswordField(
                  stackedLabel: true,
                  label: t('New password'),
                  controller: _password,
                  enabled: !_busy,
                  newPassword: true,
                  error: _errors['password'],
                  help: t('Must be at least 8 characters'),
                  showLabel: t('Show password'),
                  hideLabel: t('Hide password'),
                  validator: (value) => newPasswordError(value, t, max: 128),
                  onChanged: (_) => _clear('password'),
                ),
                MkPasswordField(
                  stackedLabel: true,
                  label: t('Confirm password'),
                  controller: _confirmation,
                  enabled: !_busy,
                  newPassword: true,
                  error: _errors['password_confirmation'],
                  showLabel: t('Show password'),
                  hideLabel: t('Hide password'),
                  validator: (value) => value == null || value.isEmpty
                      ? t('This field is required.')
                      : value != _password.text
                      ? t('Passwords do not match.')
                      : null,
                  onChanged: (_) => _clear('password_confirmation'),
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => _reset(),
                ),
              ],
              MkButton(
                label: t(_sent ? 'Reset password' : 'Send reset code'),
                busy: _busy,
                busyLabel: t(_sent ? 'Saving...' : 'Sending...'),
                onPressed: _sent ? _reset : () => _send(),
              ),
              if (_sent) ...[
                MkButton(
                  label:
                      '${t('Resend code')}${_seconds > 0 ? ' (${_seconds}s)' : ''}',
                  variant: MkButtonVariant.secondary,
                  onPressed: _busy || _seconds > 0
                      ? null
                      : () => _send(resend: true),
                ),
                MkButton(
                  label: t('Use a different email'),
                  variant: MkButtonVariant.ghost,
                  onPressed: _busy
                      ? null
                      : () {
                          _timer?.cancel();
                          _code.clear();
                          _password.clear();
                          _confirmation.clear();
                          setState(() {
                            _sent = false;
                            _resendAt = null;
                            _message = null;
                            _error = null;
                            _errors = {};
                          });
                          _form.currentState?.reset();
                        },
                ),
              ],
            ],
            if (_done)
              MkButton(
                label: t('Back to login'),
                onPressed: () => backToLogin(context),
              ),
          ],
        ),
      ),
    ),
  );
}
