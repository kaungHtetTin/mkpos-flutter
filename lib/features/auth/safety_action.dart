import 'package:material_ui/material_ui.dart';

import '../../core/ui/mk_ui.dart';
import '../workspace/workspace_controller.dart';

/// Support verifies account requests manually. Reporting never sends the
/// whole conversation or attachments from the device.
class SafetyAction extends StatefulWidget {
  final WorkspaceController workspace;
  final String path;
  final bool deletion;
  final Widget Function(VoidCallback? report)? builder;
  const SafetyAction(this.workspace, this.path, {super.key, this.builder})
    : deletion = false;
  const SafetyAction.deleteAccount(this.workspace, {super.key})
    : builder = null,
      path = '/auth/deletion-request',
      deletion = true;
  @override
  State<SafetyAction> createState() => _SafetyActionState();
}

class _SafetyActionState extends State<SafetyAction> {
  bool busy = false;
  int? ticket;
  @override
  void didUpdateWidget(SafetyAction old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path || old.workspace != widget.workspace) {
      ticket = null;
      busy = false;
    }
  }

  String get label =>
      widget.deletion ? 'Request account deletion' : 'Report content';
  Future<void> submit() async {
    final w = widget.workspace, identity = w.identity, path = widget.path;
    bool active() =>
        mounted &&
        identity == w.identity &&
        path == widget.path &&
        !w.auth.offline;
    if (!active() || busy || ticket != null) return;
    try {
      final confirmed = await showMkConfirmation(
        context,
        title: label,
        message: widget.deletion
            ? 'Ask MKPOS support to delete your account and associated data? Support will verify your identity first. Shared business and legally required records may be retained.'
            : 'Report this message or review and its author to MKPOS? Support will receive its text, reference and your account ID for review.',
        confirmLabel: widget.deletion ? 'Send request' : 'Report',
        danger: true,
      );
      if (!confirmed || !active() || busy) return;
      setState(() => busy = true);
      final response = await w.auth.api.request(
        path,
        method: 'POST',
        body: const {},
      );
      if (!active()) return;
      if (response is! Map || response['id'] is! int) {
        throw const FormatException();
      }
      ticket = response['id'];
      if (mounted) {
        final result = context.tr(
          widget.deletion ? 'Deletion request received' : 'Content reported',
        );
        showMkSnackBar(context, '$result #$ticket');
      }
    } catch (_) {
      if (mounted && active()) {
        showMkSnackBar(
          context,
          'Could not send the request. Please try again.',
          tone: MkTone.danger,
        );
      }
    } finally {
      if (mounted && widget.path == path) {
        setState(() => busy = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.builder != null) {
      return widget.builder!(
        widget.workspace.auth.offline || busy || ticket != null ? null : submit,
      );
    }
    if (widget.workspace.auth.offline) return const SizedBox.shrink();
    if (widget.deletion) {
      return ticket == null
          ? MkButton(label: label, busy: busy, onPressed: busy ? null : submit)
          : Text('${context.tr('Deletion request received')} #$ticket');
    }
    return IconButton(
      tooltip: context.tr(ticket == null ? label : 'Content reported'),
      icon: MkIcon(ticket == null ? MkIcons.flag : MkIcons.flagFill, size: 17),
      onPressed: busy || ticket != null ? null : submit,
    );
  }
}
