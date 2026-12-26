import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/network/api_client.dart';
import '../../core/ui/mk_ui.dart';
import '../settings/backup_download.dart';
import '../workspace/workspace_controller.dart';

Future<void> openAccountDeletion(
  BuildContext context,
  WorkspaceController w,
) async {
  if (w.auth.session == null) return;
  if (w.auth.offline) {
    showMkSnackBar(context, 'Connect to the internet to delete your account.');
    return;
  }
  await Navigator.of(
    context,
    rootNavigator: true,
  ).push(MaterialPageRoute<void>(builder: (_) => _AccountDeletion(w)));
}

class _AccountDeletion extends StatefulWidget {
  const _AccountDeletion(this.workspace);
  final WorkspaceController workspace;

  @override
  State<_AccountDeletion> createState() => _AccountDeletionState();
}

class _AccountDeletionState extends State<_AccountDeletion> {
  WorkspaceController get w => widget.workspace;
  late final identity = w.identity;
  late final session = w.auth.session!;
  late final owner = session.user['role'] == 'owner';
  String get scope => owner ? 'business' : 'account';
  bool get current =>
      mounted &&
      identity == w.identity &&
      !w.auth.offline &&
      session.user['role'] == w.auth.session?.user['role'] &&
      session.email == w.auth.session?.email;
  final password = TextEditingController();
  final code = TextEditingController();
  String? challenge, error;
  bool busy = false;
  String get impact => owner
      ? 'Your entire business, storefront, orders, sales and all staff accounts will be deleted. Subscription access ends immediately. This cannot be undone.'
      : 'Your staff account and private conversations will be deleted. The shop and its transactions will remain. This cannot be undone.';

  @override
  void dispose() {
    password.dispose();
    code.dispose();
    super.dispose();
  }

  Future<void> run(Future<void> Function() action) async {
    if (busy || !current) return;
    FocusScope.of(context).unfocus();
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
    } catch (e) {
      if (current) {
        setState(
          () => error = e is ApiException
              ? e.message
              : 'Something went wrong. Please try again.',
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> backup() => run(() async {
    final saved = await downloadBusinessBackup(w.auth.api, () => current);
    if (mounted && current && saved) {
      showMkSnackBar(context, 'Business backup saved.', tone: MkTone.success);
    }
  });

  Future<void> send() => run(() async {
    if (password.text.isEmpty) {
      throw const ApiException('Enter your current password.');
    }
    final result = await w.auth.api.request(
      '/auth/account-deletion/code',
      method: 'POST',
      body: {'current_password': password.text, 'scope': scope},
    );
    if (!current) return;
    if (result is! Map ||
        result['challenge'] is! String ||
        (result['challenge'] as String).length != 64 ||
        result['email'] != session.email) {
      throw const ApiException(
        'Account access changed. Reopen account settings.',
      );
    }
    password.clear();
    setState(() => challenge = result['challenge'] as String);
  });

  Future<void> confirm() async {
    if (!current || busy || challenge == null) return;
    if (code.text.length != 6) {
      setState(() => error = 'Enter the six-digit code.');
      return;
    }
    FocusScope.of(context).unfocus();
    final confirmed = await showMkConfirmation(
      context,
      title: owner ? 'Delete entire business?' : 'Delete staff account?',
      message: impact,
      confirmLabel: 'Delete permanently',
      danger: true,
    );
    if (!confirmed || !current) return;
    await run(() async {
      final auth = w.auth;
      final result = await auth.api.request(
        '/auth/account-deletion/confirm',
        method: 'POST',
        body: {'challenge': challenge, 'scope': scope, 'code': code.text},
        requestTimeout: const Duration(minutes: 2),
      );
      if (result is! Map ||
          result['deleted'] != true ||
          result['scope'] != scope) {
        throw const ApiException(
          'Deletion could not be confirmed. Check your account before trying again.',
        );
      }
      if (auth.session?.user['id'] == session.user['id'] &&
          auth.session?.business['id'] == session.business['id']) {
        await auth.signOut(accountDeleted: true);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final subscription = session.data['subscription'];
    final canBackup =
        owner &&
        subscription is Map &&
        subscription['is_valid'] == true &&
        subscription['access_type'] != 'trial';
    final verify = challenge != null;
    return ListenableBuilder(
      listenable: w,
      builder: (context, _) {
        final enabled = current && !busy;
        return PopScope(
          canPop: !busy,
          child: MkPageScaffold(
            title: 'Delete account',
            body: Column(
              children: [
                Expanded(
                  child: MkPageBody(
                    child: MkStack(
                      children: [
                        MkPanel(
                          child: MkStack(
                            children: [
                              Text(
                                session.businessName,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              Text(session.email),
                              MkNotice(message: impact, tone: MkTone.danger),
                              if (!verify) ...[
                                const Text(
                                  'Sync offline sales on all devices first. Unsynced sales on this device will be lost.',
                                ),
                                if (canBackup) ...[
                                  const Text(
                                    'Optional POS backup excludes online orders and does not restore your account.',
                                  ),
                                  MkButton(
                                    label: 'Download backup',
                                    variant: MkButtonVariant.secondary,
                                    onPressed: enabled ? backup : null,
                                  ),
                                ],
                              ],
                            ],
                          ),
                        ),
                        MkPanel(
                          child: MkStack(
                            children: [
                              if (!current)
                                const MkNotice(
                                  message: 'Account access changed. Reopen account settings.',
                                  tone: MkTone.warning,
                                )
                              else if (verify) ...[
                                const Text(
                                  'Enter the code sent to the email above. It expires in 10 minutes.',
                                ),
                                MkTextField(
                                  key: const ValueKey('delete-code'),
                                  label: 'Email verification code',
                                  controller: code,
                                  enabled: enabled,
                                  stackedLabel: true,
                                  keyboardType: TextInputType.number,
                                  autofillHints: const [
                                    AutofillHints.oneTimeCode,
                                  ],
                                  inputFormatters: [
                                    FilteringTextInputFormatter.digitsOnly,
                                    LengthLimitingTextInputFormatter(6),
                                  ],
                                ),
                                MkButton(
                                  label: 'Request a new code',
                                  variant: MkButtonVariant.secondary,
                                  onPressed: !enabled
                                      ? null
                                      : () => setState(() {
                                          challenge = null;
                                          code.clear();
                                          error = null;
                                        }),
                                ),
                              ] else ...[
                                const Text(
                                  'Confirm your password to get a code by email.',
                                ),
                                MkPasswordField(
                                  key: const ValueKey('delete-password'),
                                  label: 'Current password',
                                  controller: password,
                                  enabled: enabled,
                                  stackedLabel: true,
                                ),
                              ],
                              if (error != null)
                                MkNotice(message: error!, tone: MkTone.danger),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                MkFormActions(
                  secondary: MkButton(
                    label: 'Cancel',
                    variant: MkButtonVariant.cancel,
                    onPressed: busy
                        ? null
                        : () => Navigator.of(context).maybePop(),
                  ),
                  primary: MkButton(
                    key: const ValueKey('deletion-submit'),
                    label: verify ? 'Delete account' : 'Send code',
                    variant: verify
                        ? MkButtonVariant.danger
                        : MkButtonVariant.primary,
                    busy: busy,
                    onPressed: !enabled
                        ? null
                        : verify
                        ? confirm
                        : send,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
