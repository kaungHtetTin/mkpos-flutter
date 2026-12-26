import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/ui/startup_screen.dart';
import 'auth_controller.dart';
import 'auth_copy.dart';

class AccountScreen extends StatefulWidget {
  final AuthController auth;
  const AccountScreen({super.key, required this.auth});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  bool _leaving = false, _refreshing = false;
  Future<void> _logout() async {
    if (_leaving) return;
    setState(() => _leaving = true);
    await widget.auth.signOut();
    if (mounted) setState(() => _leaving = false);
  }

  Future<void> _refresh() async {
    if (_refreshing || _leaving) return;
    setState(() => _refreshing = true);
    await widget.auth.refreshSession();
    if (mounted) setState(() => _refreshing = false);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.auth,
    builder: (context, _) {
      final auth = widget.auth,
          t = AuthCopy(widget.auth.myanmar),
          session = widget.auth.session;
      if (session == null) return const SizedBox.shrink();
      return MkPageScaffold(
        title: t('Your account'),
        showBrand: true,
        actions: [
          TextButton(
            onPressed: auth.toggleLanguage,
            child: Text(auth.myanmar ? 'English' : 'မြန်မာ'),
          ),
          if (kDebugMode)
            MkIconButton(
              label: 'Components',
              icon: MkIcons.palette,
              onPressed: () => context.push('/components'),
            ),
        ],
        body: MkPageBody(
          maxWidth: AppLayout.maxForm,
          refreshApp: _refresh,
          child: MkStack(
            children: [
              MkPageHeading(
                title: session.businessName,
                subtitle: session.name,
              ),
              if (auth.error != null)
                MkNotice(message: auth.error!, tone: MkTone.danger),
              MkPanel(
                title: t('Your account'),
                child: MkStack(
                  children: [
                    MkKeyValue(t('Owner name'), session.name),
                    MkKeyValue(t('Email'), session.email),
                    MkKeyValue(t('Business'), session.businessName),
                    MkKeyValue(t('Role'), session.role),
                  ],
                ),
              ),
              MkButton(
                label: t('Refresh account'),
                icon: MkIcons.refresh,
                busy: _refreshing,
                onPressed: _leaving ? null : _refresh,
                variant: MkButtonVariant.secondary,
              ),
              MkButton(
                label: t('Sign out'),
                busy: _leaving,
                onPressed: _logout,
                variant: MkButtonVariant.ghost,
              ),
            ],
          ),
        ),
      );
    },
  );
}

class SessionScreen extends StatelessWidget {
  final AuthController auth;
  const SessionScreen({super.key, required this.auth});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: auth,
    builder: (context, _) {
      final t = AuthCopy(auth.myanmar);
      return MkStartupScreen(
        recovery: auth.status == AuthStatus.restoreFailed
            ? MkStack(
                children: [
                  MkNotice(
                    message: auth.error ?? 'Unable to restore your session.',
                    tone: MkTone.danger,
                  ),
                  MkButton(label: t('Retry'), onPressed: auth.restore),
                  MkButton(
                    label: t('Sign out'),
                    onPressed: auth.signOut,
                    variant: MkButtonVariant.ghost,
                  ),
                ],
              )
            : null,
      );
    },
  );
}
