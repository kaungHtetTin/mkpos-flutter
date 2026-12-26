import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/ui/startup_screen.dart';
import '../auth/auth_controller.dart';
import '../sell/sell_controller.dart';
import 'workspace_controller.dart';

/// Retain one opening surface until the authorized landing page is ready.
/// Once opened, searches, refreshes and pagination never trigger this gate.
class StartupGate extends StatefulWidget {
  final WorkspaceController workspace;
  final SellController sell;
  final String Function() landingPath;
  final Listenable routeChanges;
  final Widget child;
  const StartupGate({
    super.key,
    required this.workspace,
    required this.sell,
    required this.landingPath,
    required this.routeChanges,
    required this.child,
  });
  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  String? _identity;
  bool _opened = false, _warming = false;
  int _generation = 0;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.workspace,
      widget.workspace.auth,
      widget.routeChanges,
    ]),
    builder: (context, _) {
      final workspace = widget.workspace;
      final identity = workspace.auth.status == AuthStatus.signedIn
          ? workspace.identity
          : null;
      if (identity != _identity) {
        _identity = identity;
        _opened = false;
        _warming = false;
        ++_generation;
      }
      // Keep the same painted mark and animation while the router replaces /session.
      final waiting =
          workspace.auth.status == AuthStatus.restoring ||
          (identity != null && !_opened);
      if (waiting && identity != null && workspace.ready && !_warming) {
        _warming = true;
        final generation = _generation;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted || generation != _generation) return;
          unawaited(_prepare(generation));
        });
      }
      return Stack(
        fit: StackFit.expand,
        children: [
          Offstage(offstage: waiting, child: widget.child),
          if (waiting) const MkStartupScreen(),
        ],
      );
    },
  );
  Future<void> _prepare(int generation) async {
    final path = widget.landingPath();
    if ((path == '/sell' || path.startsWith('/sell/')) && widget.sell.enabled) {
      await widget.sell.ensureLoaded();
    }
    if (mounted &&
        generation == _generation &&
        widget.workspace.auth.status == AuthStatus.signedIn) {
      setState(() => _opened = true);
    }
  }
}
