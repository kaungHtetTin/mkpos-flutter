import 'mk_icons.dart';

import 'package:material_ui/material_ui.dart';

import 'controls.dart';
import 'reference_icon.dart';

/// Shared password behavior for authentication and future account settings.
class MkPasswordField extends StatefulWidget {
  final String label;
  final TextEditingController controller;
  final bool enabled;
  final bool newPassword;
  final String? error;
  final String? help;
  final String showLabel;
  final String hideLabel;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final TextInputAction textInputAction;
  final bool stackedLabel;
  final String? hint;
  const MkPasswordField({
    super.key,
    required this.label,
    required this.controller,
    this.enabled = true,
    this.newPassword = false,
    this.error,
    this.help,
    this.showLabel = 'Show password',
    this.hideLabel = 'Hide password',
    this.validator,
    this.onChanged,
    this.onSubmitted,
    this.textInputAction = TextInputAction.next,
    this.stackedLabel = false,
    this.hint,
  });
  @override
  State<MkPasswordField> createState() => _MkPasswordFieldState();
}

class _MkPasswordFieldState extends State<MkPasswordField> {
  bool _hidden = true;
  @override
  Widget build(BuildContext context) => MkTextField(
    label: widget.label,
    stackedLabel: widget.stackedLabel,
    hint: widget.hint,
    prefix: widget.stackedLabel
        ? const Center(
            widthFactor: 1,
            child: MkReferenceIcon('lock-keyhole', size: 19),
          )
        : null,
    controller: widget.controller,
    required: true,
    enabled: widget.enabled,
    obscureText: _hidden,
    autocorrect: false,
    keyboardType: TextInputType.visiblePassword,
    autofillHints: [
      widget.newPassword ? AutofillHints.newPassword : AutofillHints.password,
    ],
    error: widget.error,
    help: widget.help,
    validator: widget.validator,
    onChanged: widget.onChanged,
    onSubmitted: widget.onSubmitted,
    textInputAction: widget.textInputAction,
    suffix: MkIconButton(
      label:
          '${_hidden ? widget.showLabel : widget.hideLabel}: ${widget.label}',
      icon: _hidden ? MkIcons.eye : MkIcons.eyeSlash,
      graphic: widget.stackedLabel
          ? MkReferenceIcon(
              _hidden ? 'eye' : 'eye-off',
              color: Theme.of(context).colorScheme.primary,
            )
          : null,
      onPressed: widget.enabled
          ? () => setState(() => _hidden = !_hidden)
          : null,
    ),
  );
}
