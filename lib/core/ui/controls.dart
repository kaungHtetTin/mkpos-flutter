import 'motion.dart';
import 'mk_icons.dart';
import 'icon_style.dart';
import '../l10n/mk_locale.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart'
    show TextInputFormatter, LengthLimitingTextInputFormatter;

import '../theme/app_theme.dart';
import 'progress.dart';
import 'reference_icon.dart';

enum MkButtonVariant { primary, secondary, ghost, danger, dangerGhost, cancel }

/// Compact wrapping choices shared by price types and payment methods.
class MkChoiceButton extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onPressed;
  const MkChoiceButton({
    super.key,
    required this.label,
    required this.selected,
    required this.onPressed,
  });
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      child: FilledButton(
        onPressed: onPressed,
        style: FilledButton.styleFrom(
          backgroundColor: selected
              ? colors.primaryContainer
              : Colors.transparent,
          foregroundColor: selected
              ? colors.onPrimaryContainer
              : colors.onSurface,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              const MkIconPop(child: MkReferenceIcon('check', size: 20)),
              const SizedBox(width: MkSpace.sm),
            ],
            Flexible(child: MkLabel(label)),
          ],
        ),
      ),
    );
  }
}

/// Shared filter trigger. Native Badge matches the cart's error-color counter.
class MkFilterButton extends StatelessWidget {
  final int count;
  final String label;
  final VoidCallback? onPressed;
  const MkFilterButton({
    super.key,
    required this.count,
    required this.label,
    required this.onPressed,
  });
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: context.tr(label),
      onPressed: onPressed,
      style: IconButton.styleFrom(
        minimumSize: const Size.square(AppLayout.touchTarget),
        maximumSize: const Size.square(AppLayout.touchTarget),
        padding: const EdgeInsets.all(12),
        foregroundColor: colors.onPrimaryContainer,
        backgroundColor: count > 0 ? colors.primaryContainer : colors.surface,
        side: BorderSide(
          color: count > 0 ? colors.primary : colors.outlineVariant,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MkSurfaceStyle.inputRadius),
        ),
      ),
      icon: Badge(
        isLabelVisible: count > 0,
        label: AnimatedSwitcher(
          duration: MkIconStyle.duration(context),
          child: Text('$count', key: ValueKey(count)),
        ),
        child: const MkReferenceIcon('sliders-horizontal', size: 22),
      ),
    );
  }
}

/// Shared borderless dismiss control for drawers, sheets and dismissible notices.
class MkDismissButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final Color? color;
  final double iconSize;
  const MkDismissButton({
    this.iconSize = 24,
    super.key,
    required this.label,
    required this.onPressed,
    this.color,
  });
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: AppLayout.touchTarget,
    child: IconButton(
      tooltip: context.tr(label),
      onPressed: onPressed,
      style: IconButton.styleFrom(
        minimumSize: const Size.square(AppLayout.touchTarget),
        maximumSize: const Size.square(AppLayout.touchTarget),
        padding: const EdgeInsets.all(12),
        side: BorderSide.none,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MkRadius.control),
        ),
        backgroundColor: Colors.transparent,
        foregroundColor:
            color ?? Theme.of(context).colorScheme.onSurfaceVariant,
        elevation: 0,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      icon: MkReferenceIcon('x', size: iconSize, color: color),
    ),
  );
}

class MkButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final Widget? trailing;
  final bool busy;
  final String? busyLabel;
  final MkButtonVariant variant;
  final TextStyle? textStyle;
  final bool singleLine;
  final bool literal;
  const MkButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailing,
    this.busy = false,
    this.busyLabel,
    this.variant = MkButtonVariant.primary,
    this.textStyle,
    this.singleLine = false,
    this.literal = false,
  });
  @override
  Widget build(BuildContext context) {
    final content = MkMotion(
      value: busy,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          if (busy) ...[
            const MkSpinner(size: 18),
            const SizedBox(width: MkSpace.sm),
          ] else if (icon != null) ...[
            MkIcon(icon, size: 20),
            const SizedBox(width: MkSpace.sm),
          ],
          Flexible(
            child: singleLine
                ? FittedBox(
                    fit: BoxFit.scaleDown,
                    child: MkLabel(
                      busy ? busyLabel ?? label : label,
                      literal: literal && (!busy || busyLabel == null),
                      maxLines: 1,
                      softWrap: false,
                      style: textStyle,
                    ),
                  )
                : MkLabel(
                    busy ? busyLabel ?? label : label,
                    literal: literal && (!busy || busyLabel == null),
                    textAlign: TextAlign.center,
                    style: textStyle,
                  ),
          ),
          if (trailing != null) ...[
            const SizedBox(width: MkSpace.sm),
            trailing!,
          ],
        ],
      ),
    );
    final handler = busy ? null : onPressed;
    return Semantics(
      liveRegion: busy,
      child: switch (variant) {
        MkButtonVariant.cancel => FilledButton(
          onPressed: handler,
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.surface,
            foregroundColor: Theme.of(context).colorScheme.onPrimaryContainer,
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: content,
        ),
        MkButtonVariant.secondary => OutlinedButton(
          onPressed: handler,
          child: content,
        ),
        MkButtonVariant.dangerGhost => FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.errorContainer,
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: handler,
          child: content,
        ),
        MkButtonVariant.ghost => TextButton(onPressed: handler, child: content),
        MkButtonVariant.danger => FilledButton(
          onPressed: handler,
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          child: content,
        ),
        MkButtonVariant.primary => FilledButton(
          onPressed: handler,
          child: content,
        ),
      },
    );
  }
}

class MkIconButton extends StatelessWidget {
  final String label;
  final IconData icon;
  final Widget? graphic;
  final VoidCallback? onPressed;
  const MkIconButton({
    super.key,
    required this.label,
    required this.icon,
    this.graphic,
    required this.onPressed,
  });
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: context.tr(label),
    onPressed: onPressed,
    icon: graphic ?? MkIcon(icon),
  );
}

/// Keep labels, errors and the editable surface aligned even in a stretched panel.
class MkFieldWidth extends StatelessWidget {
  const MkFieldWidth({
    super.key,
    required this.child,
    this.maxWidth = AppLayout.fieldWidth,
  });
  final Widget child;
  final double maxWidth;
  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    widthFactor: 1,
    heightFactor: 1,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

class MkTextField extends StatelessWidget {
  final FocusNode? focusNode;
  final TextStyle? textStyle;
  final String label;
  final TextEditingController? controller;
  final String? hint;
  final String? help;
  final String? error;
  final bool required;
  final bool enabled;
  final bool obscureText;
  final int maxLines;
  final TextInputType? keyboardType;
  final FormFieldValidator<String>? validator;
  final ValueChanged<String>? onChanged;
  final Widget? prefix;
  final Widget? suffix;
  final Iterable<String>? autofillHints;
  final TextInputAction? textInputAction;
  final ValueChanged<String>? onSubmitted;
  final bool autocorrect;
  final bool readOnly;
  final bool stackedLabel;
  final bool showLabel;
  final List<TextInputFormatter>? inputFormatters;
  const MkTextField({
    this.focusNode,
    super.key,
    required this.label,
    this.textStyle,
    this.controller,
    this.hint,
    this.help,
    this.error,
    this.required = false,
    this.enabled = true,
    this.obscureText = false,
    this.maxLines = 1,
    this.keyboardType,
    this.validator,
    this.onChanged,
    this.prefix,
    this.suffix,
    this.autofillHints,
    this.textInputAction,
    this.onSubmitted,
    this.autocorrect = true,
    this.readOnly = false,
    this.stackedLabel = false,
    this.showLabel = true,
    this.inputFormatters,
  });
  @override
  Widget build(BuildContext context) {
    final field = MkMotion(
      effect: MkEffect.shake,
      value: error,
      child: TextFormField(
        focusNode: focusNode,
        style: textStyle,
        controller: controller,
        inputFormatters: inputFormatters,
        enabled: enabled,
        obscureText: obscureText,
        maxLines: obscureText ? 1 : maxLines,
        keyboardType: keyboardType,
        validator: validator == null
            ? null
            : (value) => context.trOptional(validator!(value)),
        onChanged: onChanged,
        autofillHints: autofillHints,
        textInputAction: textInputAction,
        onFieldSubmitted: onSubmitted,
        autocorrect: autocorrect,
        enableSuggestions: autocorrect && !obscureText,
        readOnly: readOnly,
        decoration: InputDecoration(
          labelText: stackedLabel || !showLabel
              ? null
              : required
              ? "${context.tr(label)} *"
              : context.tr(label),
          hintText: context.trOptional(hint),
          helperText: context.trOptional(help),
          errorText: context.trOptional(error),
          errorMaxLines: 5,
          helperMaxLines: 5,
          prefixIcon: prefix,
          suffixIcon: suffix,
        ),
      ),
    );
    final content = !showLabel
        ? Semantics(label: context.tr(label), child: field)
        : stackedLabel
        ? _stackedField(context, label, field)
        : field;
    if (textInputAction == TextInputAction.search) return content;
    return MkFieldWidth(
      maxWidth: maxLines > 1
          ? AppLayout.maxForm
          : keyboardType?.index == TextInputType.number.index
          ? AppLayout.numberWidth
          : AppLayout.fieldWidth,
      child: content,
    );
  }
}

Widget _stackedField(BuildContext context, String label, Widget field) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      MkLabel(label, style: Theme.of(context).textTheme.labelMedium),
      const SizedBox(height: 5),
      Semantics(label: context.tr(label), child: field),
    ],
  );
}

class MkSelect<T> extends StatefulWidget {
  final String label;
  final T? value;
  final Map<T, String> options;
  final ValueChanged<T?>? onChanged;
  final String? error;
  final bool stackedLabel;
  final bool translateOptions;
  const MkSelect({
    this.translateOptions = false,
    this.stackedLabel = false,
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.error,
  });
  @override
  State<MkSelect<T>> createState() => _MkSelectState<T>();
}

class _MkSelectState<T> extends State<MkSelect<T>> {
  final _field = GlobalKey<FormFieldState<T>>();
  bool _syncing = false;
  @override
  void didUpdateWidget(covariant MkSelect<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value &&
        _field.currentState?.value != widget.value) {
      _syncing = true;
      try {
        _field.currentState?.didChange(widget.value);
      } finally {
        _syncing = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final field = DropdownButtonFormField<T>(
      key: _field,
      initialValue: widget.value,
      isExpanded: true,
      onChanged: widget.onChanged == null
          ? null
          : (value) {
              if (!_syncing) widget.onChanged?.call(value);
            },
      decoration: InputDecoration(
        labelText: widget.stackedLabel ? null : context.tr(widget.label),
        errorText: context.trOptional(widget.error),
      ),
      items: [
        for (final option in widget.options.entries)
          DropdownMenuItem(
            value: option.key,
            child: Text(
              widget.translateOptions ? context.tr(option.value) : option.value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
    );
    return MkFieldWidth(
      child: widget.stackedLabel
          ? _stackedField(context, widget.label, field)
          : field,
    );
  }
}

class MkSearchField extends StatefulWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final String label;
  final String clearLabel;
  final Widget? scannerAction;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onClear;
  final int? maxLength;
  const MkSearchField({
    this.maxLength,
    super.key,
    required this.controller,
    required this.onChanged,
    this.label = 'Search',
    this.clearLabel = 'Clear search',
    this.scannerAction,
    this.onSubmitted,
    this.onClear,
  });
  @override
  State<MkSearchField> createState() => _MkSearchFieldState();
}

class _MkSearchFieldState extends State<MkSearchField> {
  final _focus = FocusNode();
  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<TextEditingValue>(
        valueListenable: widget.controller,
        builder: (context, value, _) => MkTextField(
          controller: widget.controller,
          focusNode: _focus,
          inputFormatters: widget.maxLength == null
              ? null
              : [LengthLimitingTextInputFormatter(widget.maxLength)],
          label: widget.label,
          hint: widget.label,
          showLabel: false,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          textInputAction: TextInputAction.search,
          // Match the clear and scanner targets even when both are absent.
          prefix: const SizedBox(
            height: AppLayout.touchTarget,
            child: MkIcon(MkIcons.search, size: 19),
          ),
          suffix: value.text.isEmpty && widget.scannerAction == null
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (value.text.isNotEmpty)
                      MkDismissButton(
                        label: widget.clearLabel,
                        onPressed: () {
                          widget.controller.clear();
                          _focus.requestFocus();
                          if (widget.onClear != null) {
                            widget.onClear!();
                          } else {
                            widget.onChanged('');
                          }
                        },
                      ),
                    if (widget.scannerAction != null) widget.scannerAction!,
                  ],
                ),
        ),
      );
}

/// Standard product search: Products CRUD input appearance and scan icon.
class MkProductSearchField extends StatelessWidget {
  final TextEditingController controller;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback onScan;
  final VoidCallback? onClear;
  final String label, scanLabel, clearLabel;
  const MkProductSearchField({
    super.key,
    required this.controller,
    required this.onChanged,
    required this.onScan,
    this.onClear,
    this.onSubmitted,
    this.label = 'Search products',
    this.scanLabel = 'Scan product barcode',
    this.clearLabel = 'Clear search',
  });

  @override
  Widget build(BuildContext context) => MkSearchField(
    controller: controller,
    label: label,
    clearLabel: clearLabel,
    onChanged: onChanged,
    onClear: onClear,
    onSubmitted: onSubmitted,
    scannerAction: IconButton(
      tooltip: context.tr(scanLabel),
      onPressed: onScan,
      icon: const MkIcon(MkIcons.barcode),
    ),
  );
}

class MkFilterBar extends StatelessWidget {
  final Widget search;
  final List<Widget> actions;
  const MkFilterBar({super.key, required this.search, this.actions = const []});
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => box.maxWidth < AppLayout.tablet
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              search,
              if (actions.isNotEmpty) ...[
                const SizedBox(height: MkSpace.md),
                Wrap(
                  spacing: MkSpace.sm,
                  runSpacing: MkSpace.sm,
                  children: actions,
                ),
              ],
            ],
          )
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: search),
              if (actions.isNotEmpty) ...[
                const SizedBox(width: MkSpace.md),
                Flexible(
                  child: Wrap(
                    spacing: MkSpace.sm,
                    runSpacing: MkSpace.sm,
                    children: actions,
                  ),
                ),
              ],
            ],
          ),
  );
}

/// Scaffold consumes keyboard insets when resizing its body. Keep the original
/// visibility available to floating controls inside retained tab navigators.
class MkKeyboardScope extends InheritedWidget {
  const MkKeyboardScope({
    super.key,
    required this.visible,
    required super.child,
  });
  final bool visible;
  static bool shown(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<MkKeyboardScope>()?.visible ??
      (MediaQuery.viewInsetsOf(context).bottom > 0);
  @override
  bool updateShouldNotify(MkKeyboardScope oldWidget) =>
      visible != oldWidget.visible;
}

/// Compact create action shared by list pages in the retained tab navigator.
class MkAddButton extends StatelessWidget {
  final String tooltip;
  final VoidCallback? onPressed;
  const MkAddButton({
    super.key,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) => MkKeyboardScope.shown(context)
      ? const SizedBox.shrink()
      : DecoratedBox(
          decoration: const BoxDecoration(
            borderRadius: BorderRadius.all(Radius.circular(MkRadius.fab)),
            boxShadow: [
              BoxShadow(
                color: Color(0x38064e3b),
                blurRadius: 12,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: FloatingActionButton(
            heroTag: null,
            tooltip: tooltip,
            onPressed: onPressed,
            child: const MkIcon(MkIcons.addBold, size: 24),
          ),
        );
}

class MkActiveFilters extends StatelessWidget {
  const MkActiveFilters(
    this.values,
    this.apply, {
    super.key,
    this.defaults = const {},
  });
  final Map<String, String> values, defaults;
  final ValueChanged<Map<String, String>> apply;
  @override
  Widget build(BuildContext context) {
    const dateKeys = {
      'start',
      'end',
      'date_from',
      'date_to',
      'preset',
      'from',
      'to',
    };
    final active = values.entries.where(
      (e) => e.value.isNotEmpty && defaults[e.key] != e.value,
    );
    final items = active.where((e) => !dateKeys.contains(e.key)).toList();
    if (active.any((e) => dateKeys.contains(e.key))) {
      final start =
          values['start'] ?? values['date_from'] ?? values['from'] ?? '';
      final end = values['end'] ?? values['date_to'] ?? values['to'] ?? '';
      final date = start == end && start.isNotEmpty
          ? start
          : [if (start.isNotEmpty) start, if (end.isNotEmpty) end].join(' – ');
      items.insert(
        0,
        MapEntry(
          'preset',
          date.isEmpty ? values['preset'] ?? 'All time' : date,
        ),
      );
    }
    String label(MapEntry<String, String> e) {
      if (e.key == 'requests') return context.tr('Customer requests');
      final value = e.value.replaceAll('_', ' ');
      return context.tr(value[0].toUpperCase() + value.substring(1));
    }

    if (items.isEmpty) return const SizedBox.shrink();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final e in items)
            MkIconPop(
              key: ValueKey((e.key, e.value)),
              child: Padding(
                padding: const EdgeInsets.only(right: 6),
                child: InputChip(
                  backgroundColor: Theme.of(context)
                      .colorScheme
                      .primaryContainer,
                  labelStyle: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onPrimaryContainer,
                  ),
                  side: BorderSide.none,
                  deleteIcon: const MkIcon(MkIcons.close, size: 16),
                  label: Text(label(e)),
                  onDeleted: () {
                    final next = {...values};
                    const dates = dateKeys;
                    for (final key in dates.contains(e.key) ? dates : {e.key}) {
                      next.remove(key);
                      if (defaults.containsKey(key)) next[key] = defaults[key]!;
                    }
                    apply(next);
                  },
                ),
              ),
            ),
          if (items.length > 1)
            TextButton(
              onPressed: () => apply({...defaults}),
              child: const MkLabel('Clear filters'),
            ),
        ],
      ),
    );
  }
}
