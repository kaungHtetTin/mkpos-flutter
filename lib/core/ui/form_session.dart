import 'dart:async';
import 'dart:convert';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import 'mk_ui.dart';

typedef FormSnapshot = Map<String, dynamic>;

/// Own the exit check for the active route, including shell and Android Back.
class FormSession with WidgetsBindingObserver {
  FormSession(
    this.context,
    this.exits,
    this.snapshot,
    this.busy, {
    this.key,
    this.restore,
  }) {
    path = GoRouterState.of(context).uri.path;
    exits[path] = leave;
    _original = _signature();
    WidgetsBinding.instance.addObserver(this);
    if (key != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _recover());
    }
  }
  final BuildContext context;
  final Map<String, Future<bool> Function()> exits;
  final FormSnapshot Function() snapshot;
  final bool Function() busy;
  final String? key;
  final void Function(FormSnapshot)? restore;
  late final String path, _original;
  bool _disposed = false,
      _done = false,
      _dialog = false,
      _ready = false,
      _warned = false;
  Timer? _timer;
  String _signature() => jsonEncode(snapshot()..remove('step'));
  bool get dirty => _signature() != _original;
  bool get active => !_disposed && !_done && context.mounted;
  Future<void> _recover() async {
    if (!active) return;
    try {
      final data = await WorkStore.read(key!);
      if (!context.mounted ||
          !active ||
          data == null ||
          dirty ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
      _dialog = true;
      final choice = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => PopScope(
          canPop: false,
          child: MkDecisionDialog(
            title: const MkLabel('Continue draft?'),
            content: const MkLabel('This device has an unfinished form.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const MkLabel('Start new'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const MkLabel('Continue draft'),
              ),
            ],
          ),
        ),
      );
      if (!active) return;
      if (choice == true) {
        restore!(Map<String, dynamic>.from(data));
      }
      if (choice == false) await WorkStore.write(key!, null);
    } catch (_) {
      _warn();
    } finally {
      _dialog = false;
      _ready = true;
      if (active && dirty) changed();
    }
  }

  void _warn() {
    if (!active || _warned) return;
    _warned = true;
    showMkSnackBar(context, 'Draft storage unavailable', tone: MkTone.warning);
  }

  void changed() {
    if (!active || key == null || !_ready || busy()) return;
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 450), _flush);
  }

  Future<bool> _flush() async {
    if (!active || key == null || !_ready || busy()) return false;
    try {
      await WorkStore.write(key!, dirty ? snapshot() : null);
      return true;
    } catch (_) {
      _warn();
      return false;
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      _flush();
    }
  }

  void finish() {
    _timer?.cancel();
    _done = true;
    if (key != null) WorkStore.write(key!, null).catchError((Object _) {});
  }

  Future<bool> leave() async {
    if (_dialog || busy()) return false;
    if (!active || !dirty) return true;
    _dialog = true;
    try {
      final decision = await showDialog<int>(
        context: context,
        builder: (ctx) => MkDecisionDialog(
          title: const MkLabel('Unsaved changes'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const MkLabel('Keep editing'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, 0),
              child: Text(
                ctx.tr('Discard'),
                style: TextStyle(color: Theme.of(ctx).colorScheme.error),
              ),
            ),
            if (key != null)
              FilledButton(
                onPressed: () => Navigator.pop(ctx, 1),
                child: const MkLabel('Save draft'),
              ),
          ],
        ),
      );
      if (!active || decision == null) return false;
      if (decision == 0) {
        finish();
        return true;
      }
      if (!await _flush()) return false;
      _timer?.cancel();
      _done = true;
      return true;
    } finally {
      _dialog = false;
    }
  }

  void dispose() {
    if (exits[path] == leave) exits.remove(path);
    _disposed = true;
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }
}

void focusFormError(BuildContext context, TextEditingController? target) {
  if (target == null) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!context.mounted) return;
    bool found = false;
    void visit(Element element) {
      if (found) return;
      final field = element.widget;
      if (field is EditableText && field.controller == target) {
        found = true;
        field.focusNode.requestFocus();
        Scrollable.ensureVisible(
          element,
          alignment: .26,
          duration: MkIconStyle.duration(context),
        );
      } else {
        element.visitChildren(visit);
      }
    }

    context.visitChildElements(visit);
  });
}
