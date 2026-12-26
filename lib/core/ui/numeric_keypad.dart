import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../l10n/mk_locale.dart';

import '../theme/app_theme.dart';
import 'reference_icon.dart';

/// Accessible numeric entry without opening a second, system keypad.
class MkNumericKeypad extends StatelessWidget {
  final ValueChanged<String>? onKey;
  final VoidCallback? onClear;
  final String backspaceLabel, clearLabel;
  final bool decimal;
  const MkNumericKeypad({
    super.key,
    required this.onKey,
    this.onClear,
    this.backspaceLabel = 'Backspace',
    this.clearLabel = 'Clear amount',
    this.decimal = false,
  });
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final height = math.max(
      48.0,
      MediaQuery.textScalerOf(context).scale(22) * 1.3 + 8,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final row in [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
          [decimal ? '.' : '00', '0', 'backspace'],
        ]) ...[
          if (row.first != '1') const SizedBox(height: 4),
          Row(
            children: [
              for (var index = 0; index < row.length; index++) ...[
                if (index > 0) const SizedBox(width: MkSpace.xs),
                Expanded(
                  child: SizedBox(
                    height: height,
                    child: OutlinedButton(
                      key: ValueKey('keypad-${row[index]}'),
                      onPressed: onKey == null
                          ? null
                          : () => onKey!(row[index]),
                      onLongPress: row[index] == 'backspace' && onKey != null
                          ? onClear
                          : null,
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 48),
                        padding: const EdgeInsets.all(4),
                        foregroundColor: colors.onSurface,
                        backgroundColor: colors.surfaceContainerLow,
                        side: BorderSide(color: colors.outlineVariant),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(MkRadius.control),
                        ),
                      ),
                      child: row[index] == 'backspace'
                          ? Tooltip(
                              triggerMode: TooltipTriggerMode.manual,
                              message: '$backspaceLabel ($clearLabel)',
                              child: Semantics(
                                label: context.tr(backspaceLabel),
                                child: const MkReferenceIcon(
                                  'delete',
                                  size: 24,
                                ),
                              ),
                            )
                          : FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                row[index],
                                style: const TextStyle(
                                  fontSize: 22,
                                  height: 1.2,
                                  fontWeight: FontWeight.w400,
                                ),
                              ),
                            ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}
