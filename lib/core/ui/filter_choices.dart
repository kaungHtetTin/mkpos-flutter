import '../theme/app_theme.dart';
import 'icon_style.dart';
import '../l10n/mk_locale.dart';

import 'package:material_ui/material_ui.dart';

import '../theme/filter_theme.dart';
import 'reference_icon.dart';

/// Compact radio choices for the shared filter-drawer layout.
class MkFilterChoices extends StatelessWidget {
  final String label, value;
  final Map<String, String> options;
  final ValueChanged<String> onChanged;
  final String? icon;
  final bool enabled;
  const MkFilterChoices({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.icon,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          if (icon != null) ...[
            MkReferenceIcon(icon!, size: 18),
            const SizedBox(width: 8),
          ],
          Expanded(child: MkLabel(label, style: MkFilterStyle.heading)),
        ],
      ),
      const SizedBox(height: 8),
      RadioGroup<String>(
        groupValue: value,
        onChanged: (next) {
          if (next != null && enabled) onChanged(next);
        },
        child: Column(
          children: [
            for (final item in options.entries)
              Material(
                color: item.key == value
                    ? Theme.of(context).colorScheme.primaryContainer
                    : Colors.transparent,
                animationDuration: MkIconStyle.duration(context),
                borderRadius: BorderRadius.circular(MkRadius.control),
                child: InkWell(
                  borderRadius: BorderRadius.circular(MkRadius.control),
                  onTap: enabled ? () => onChanged(item.key) : null,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: 4,
                        horizontal: MkSpace.sm,
                      ),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 18,
                            height: 18,
                            child: Radio<String>(
                              value: item.key,
                              enabled: enabled,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              visualDensity: VisualDensity.compact,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              item.key != item.value
                                  ? context.tr(item.value)
                                  : label == 'Payment method'
                                  ? context.paymentLabel(item.value)
                                  : item.value,
                              style: item.key == value
                                  ? MkFilterStyle.option.copyWith(
                                      fontWeight: FontWeight.w600,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onPrimaryContainer,
                                    )
                                  : MkFilterStyle.option,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    ],
  );
}
