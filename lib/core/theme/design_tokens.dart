import 'package:material_ui/material_ui.dart';

abstract final class MkSpace {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
  static const labelGap = xs;
  static const fieldGap = sm;
  static const listGap = sm;
  static const sectionGap = lg;
  static const cardInset = md;
  static const cardPadding = EdgeInsets.all(cardInset);
  static const pageEdge = 14.0;
  static const pagePadding = EdgeInsets.symmetric(
    horizontal: pageEdge,
    vertical: md,
  );
}

abstract final class MkRadius {
  static const small = 6.0;
  static const control = 8.0;
  static const card = 10.0;
  static const surface = 12.0;
  static const sheet = 14.0;
  static const fab = 16.0;
  static const modal = 10.0;
  static const pill = 999.0;
}

abstract final class AppLayout {
  static const workspace = 600.0;
  static bool isWorkspace(BuildContext context) =>
      (context.dependOnInheritedWidgetOfExactType<WorkspaceViewport>()?.width ??
          MediaQuery.sizeOf(context).width) >=
      workspace;
  static const rail = 640.0;
  static const desktop = 1024.0;
  static const tablet = 768.0;
  static const splitView = 840.0;
  static const wide = 1100.0;
  static const maxContent = 1200.0;
  static const maxForm = 640.0;
  static const fieldWidth = 480.0;
  static const numberWidth = 360.0;
  static const maxSheet = 640.0;
  static const maxDialog = 440.0;
  static const touchTarget = 48.0;
}

enum MkDensity { comfortable, compact }

enum MkTone { neutral, primary, success, warning, danger, info, automated }

/// Map canonical API states before translating labels.
MkTone mkStatusTone(String? status) =>
    switch (status?.trim().toLowerCase().replaceAll(' ', '_')) {
      'paid' ||
      'completed' ||
      'settled' ||
      'recorded' ||
      'approved' ||
      'resolved' ||
      'in_stock' ||
      'active' => MkTone.success,
      'pending' ||
      'refund_pending' ||
      'return_pending' ||
      'partial' ||
      'part_paid' ||
      'partial_payment' ||
      'partially_paid' ||
      'low_stock' => MkTone.warning,
      'due' ||
      'unpaid' ||
      'failed' ||
      'suspended' ||
      'out_of_stock' ||
      'rejected' ||
      'blocked' => MkTone.danger,
      'cancelled' ||
      'canceled' ||
      'expired' ||
      'inactive' ||
      'refunded' => MkTone.neutral,
      'ai' || 'automated' => MkTone.automated,
      _ => MkTone.info,
    };

@immutable
class MkToneColors {
  final Color foreground;
  final Color background;
  const MkToneColors(this.foreground, this.background);
  static MkToneColors lerp(MkToneColors a, MkToneColors b, double t) =>
      MkToneColors(
        Color.lerp(a.foreground, b.foreground, t)!,
        Color.lerp(a.background, b.background, t)!,
      );
}

/// The same semantic palette roles as shared/theme/themeRuntime.js.
/// Layout values live here; module widgets must not invent their own tokens.
@immutable
class MkTokens extends ThemeExtension<MkTokens> {
  final MkToneColors success;
  final MkToneColors warning;
  final MkToneColors info, automated;
  final List<Color> chartColors;
  final double panelPadding;
  final double itemGap;
  const MkTokens({
    required this.success,
    required this.warning,
    required this.info,
    required this.automated,
    this.chartColors = const [],
    this.panelPadding = MkSpace.cardInset,
    this.itemGap = MkSpace.listGap,
  });

  static MkTokens of(BuildContext context) =>
      Theme.of(context).extension<MkTokens>()!;

  MkToneColors tone(BuildContext context, MkTone tone) {
    final scheme = Theme.of(context).colorScheme;
    return switch (tone) {
      MkTone.success => success,
      MkTone.warning => warning,
      MkTone.info => info,
      MkTone.automated => automated,
      MkTone.danger => MkToneColors(
        scheme.onErrorContainer,
        scheme.errorContainer,
      ),
      MkTone.primary => MkToneColors(
        scheme.onPrimaryContainer,
        scheme.primaryContainer,
      ),
      MkTone.neutral => MkToneColors(
        scheme.onSurfaceVariant,
        scheme.surfaceContainerHighest,
      ),
    };
  }

  @override
  MkTokens copyWith({
    MkToneColors? success,
    MkToneColors? warning,
    MkToneColors? info,
    MkToneColors? automated,
    List<Color>? chartColors,
    double? panelPadding,
    double? itemGap,
  }) => MkTokens(
    success: success ?? this.success,
    warning: warning ?? this.warning,
    info: info ?? this.info,
    automated: automated ?? this.automated,
    chartColors: chartColors ?? this.chartColors,
    panelPadding: panelPadding ?? this.panelPadding,
    itemGap: itemGap ?? this.itemGap,
  );

  @override
  MkTokens lerp(covariant MkTokens? other, double t) => other == null
      ? this
      : MkTokens(
          success: MkToneColors.lerp(success, other.success, t),
          warning: MkToneColors.lerp(warning, other.warning, t),
          info: MkToneColors.lerp(info, other.info, t),
          automated: MkToneColors.lerp(automated, other.automated, t),
          chartColors: chartColors.length != other.chartColors.length
              ? other.chartColors
              : List.generate(
                  chartColors.length,
                  (index) => Color.lerp(
                    chartColors[index],
                    other.chartColors[index],
                    t,
                  )!,
                ),
          panelPadding: panelPadding + (other.panelPadding - panelPadding) * t,
          itemGap: itemGap + (other.itemGap - itemGap) * t,
        );
}

/// Raise contrast toward black/white using the existing mobile palette rule.
Color mkReadable(Color color, Color background, [double minimum = 4.5]) {
  double contrast(Color a, Color b) {
    final x = a.computeLuminance(), y = b.computeLuminance();
    return (x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05));
  }

  final target =
      contrast(Colors.white, background) > contrast(Colors.black, background)
      ? Colors.white
      : Colors.black;
  for (var step = 0; step <= 100; step++) {
    final candidate = Color.lerp(color, target, step / 100)!;
    if (contrast(candidate, background) >= minimum) return candidate;
  }
  return target;
}

/// Full usable width before navigation consumes part of the workspace.
class WorkspaceViewport extends InheritedWidget {
  final double width;
  const WorkspaceViewport({
    super.key,
    required this.width,
    required super.child,
  });
  @override
  bool updateShouldNotify(WorkspaceViewport oldWidget) =>
      width != oldWidget.width;
}
