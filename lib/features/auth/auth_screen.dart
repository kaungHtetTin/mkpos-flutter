import '../legal_link.dart';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/theme/auth_theme.dart';
import '../../core/ui/reference_icon.dart';
import 'auth_controller.dart';
import 'auth_copy.dart';

import 'auth_frame.dart';

class AuthScreen extends StatefulWidget {
  final AuthController auth;
  final bool signup;
  const AuthScreen({super.key, required this.auth, this.signup = false});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController(), _password = TextEditingController();
  final _business = TextEditingController(),
      _owner = TextEditingController(),
      _confirmation = TextEditingController();
  bool _remember = false;
  AuthController get auth => widget.auth;
  AuthCopy get t => AuthCopy(auth.myanmar);
  @override
  void dispose() {
    for (final field in [_email, _password, _business, _owner, _confirmation]) {
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (auth.busy || !_form.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    final success = widget.signup
        ? await auth.signup(
            businessName: _business.text,
            ownerName: _owner.text,
            email: _email.text,
            password: _password.text,
            confirmation: _confirmation.text,
          )
        : await auth.login(_email.text, _password.text, remember: _remember);
    if (success) TextInput.finishAutofillContext();
  }

  void _open(String path) {
    auth.clearErrors();
    context.push(path);
  }

  Widget _field(
    String name,
    String label,
    TextEditingController controller, {
    bool email = false,
  }) => MkTextField(
    key: ValueKey(name),
    label: t(label),
    controller: controller,
    required: true,
    stackedLabel: true,
    prefix: Center(
      widthFactor: 1,
      child: MkReferenceIcon(
        email
            ? 'mail'
            : name == 'business_name'
            ? 'store'
            : 'user-round',
        size: widget.signup ? 18 : 20,
      ),
    ),
    hint: email
        ? 'owner@example.com'
        : t(name == 'business_name' ? 'Example Store' : 'Your full name'),
    enabled: !auth.busy,
    error: auth.fieldErrors[name],
    autocorrect: false,
    keyboardType: email ? TextInputType.emailAddress : TextInputType.text,
    autofillHints: [
      email
          ? AutofillHints.email
          : name == 'owner_name'
          ? AutofillHints.name
          : AutofillHints.organizationName,
    ],
    textInputAction: TextInputAction.next,
    validator: (value) =>
        email ? emailError(value, t) : requiredValue(value, t, max: 255),
    onChanged: (_) => auth.clearFieldError(name),
  );
  Widget _secret(
    String name,
    String label,
    TextEditingController controller, {
    bool last = false,
  }) => MkPasswordField(
    key: ValueKey(name),
    label: t(label),
    controller: controller,
    enabled: !auth.busy,
    newPassword: widget.signup,
    stackedLabel: true,
    hint: t(
      name == 'password_confirmation'
          ? 'Enter it again'
          : 'Enter your password',
    ),
    help: widget.signup && name == 'password'
        ? t('Must be at least 8 characters')
        : null,
    showLabel: t('Show password'),
    hideLabel: t('Hide password'),
    error: auth.fieldErrors[name],
    textInputAction: last ? TextInputAction.done : TextInputAction.next,
    onSubmitted: last ? (_) => _submit() : null,
    onChanged: (_) => auth.clearFieldError(name),
    validator: (value) {
      if (name == 'password_confirmation') {
        if (value == null || value.isEmpty) return t('This field is required.');
        return value != _password.text ? t('Passwords do not match.') : null;
      }
      if (widget.signup) return newPasswordError(value, t);
      return value == null || value.isEmpty
          ? t('This field is required.')
          : null;
    },
  );
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: auth,
    builder: (context, _) {
      return AuthFrame(
        auth: auth,
        title: widget.signup ? 'Create account' : 'Login',
        back: widget.signup,
        busy: auth.busy,
        child: Builder(
          builder: (context) => AutofillGroup(
            child: Form(
              key: _form,
              child: MkStack(
                children: [
                  if (!widget.signup)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 5),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            t('Welcome back'),
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            t('Sign in to manage your shop'),
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                  if (auth.notice != null) MkNotice(message: t(auth.notice!)),
                  if (auth.error != null)
                    MkNotice(message: t(auth.error!), tone: MkTone.danger),
                  if (widget.signup)
                    MkResponsiveColumns(
                      breakpoint: 450,
                      primary: _field(
                        'business_name',
                        'Business name',
                        _business,
                      ),
                      secondary: _field('owner_name', 'Owner name', _owner),
                    ),
                  _field('email', 'Email', _email, email: true),
                  _secret(
                    'password',
                    'Password',
                    _password,
                    last: !widget.signup,
                  ),
                  if (widget.signup)
                    _secret(
                      'password_confirmation',
                      'Confirm password',
                      _confirmation,
                      last: true,
                    ),
                  if (!widget.signup)
                    Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      runSpacing: 6,
                      children: [
                        InkWell(
                          onTap: auth.busy
                              ? null
                              : () => setState(() => _remember = !_remember),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: Checkbox(
                                    value: _remember,
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                    onChanged: auth.busy
                                        ? null
                                        : (value) => setState(
                                            () => _remember = value ?? false,
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Flexible(
                                  child: Text(
                                    t('Remember me'),
                                    style: const TextStyle(
                                      fontSize: 13,
                                      height: 1.5,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        MkButton(
                          label: t('Forgot password?'),
                          textStyle: MkAuthStyle.forgot,
                          variant: MkButtonVariant.ghost,
                          onPressed: auth.busy
                              ? null
                              : () => _open('/forgot-password'),
                        ),
                      ],
                    ),
                  MkButton(
                    label: t(widget.signup ? 'Create account' : 'Login'),
                    busy: auth.busy,
                    busyLabel: t(
                      widget.signup ? 'Creating account...' : 'Signing in...',
                    ),
                    onPressed: _submit,
                  ),
                  const Divider(height: 1),
                  Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Text(
                        t(
                          widget.signup
                              ? 'Already have an account?'
                              : "Don't have an account?",
                        ),
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      MkButton(
                        label: t(widget.signup ? 'Login' : 'Create account'),
                        variant: MkButtonVariant.ghost,
                        onPressed: auth.busy
                            ? null
                            : () {
                                auth.clearErrors();
                                if (widget.signup) {
                                  backToLogin(context);
                                } else {
                                  context.push('/signup');
                                }
                              },
                      ),
                    ],
                  ),
                  if (widget.signup)
                    const MkLabel(
                      'By creating an account, you agree to the acceptable use rules in our privacy policy.',
                      textAlign: TextAlign.center,
                    ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    children: [
                      if (widget.signup) ...[
                        const LegalLink(LegalPage.terms),
                        const SizedBox(width: 16),
                      ],
                      const LegalLink(LegalPage.privacy),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
