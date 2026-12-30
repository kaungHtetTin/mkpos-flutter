import 'package:material_ui/material_ui.dart';

import '../ui/icon_style.dart';

import 'app_typography.dart';
import 'surface_style.dart';
import 'action_style.dart';
import 'app_bar_style.dart';
export 'surface_style.dart';
export 'action_style.dart';
export 'app_bar_style.dart';
import 'design_tokens.dart';
export 'app_typography.dart';
export 'design_tokens.dart';

abstract final class AppTheme {
  static const primary = Color(0xff086b50);
  static ThemeData get light => build();
  static ThemeData get dark => build(brightness: Brightness.dark);

  /// Future platform branding has one entry point: pass its validated primary.
  static ThemeData build({
    Brightness brightness = Brightness.light,
    MkDensity density = MkDensity.compact,
    Color brand = primary,
  }) {
    final dark = brightness == Brightness.dark;
    final neutral = Color.lerp(brand, const Color(0xff687078), .85)!;
    final standard = !dark && brand == primary;
    final surface = dark
        ? Color.lerp(neutral, const Color(0xff11161e), .84)!
        : Colors.white;
    final background = standard
        ? const Color(0xfff7f9fa)
        : Color.lerp(
            neutral,
            dark ? const Color(0xff070a10) : Colors.white,
            dark ? .87 : .94,
          )!;
    final text = standard
        ? const Color(0xff162928)
        : mkReadable(
            Color.lerp(neutral, dark ? Colors.white : Colors.black, .85)!,
            surface,
            7,
          );
    final primarySoft = standard
        ? const Color(0xffe8f5ef)
        : Color.lerp(brand, surface, dark ? .78 : .90)!;
    final onPrimary = mkReadable(Colors.white, brand);
    final accent = dark && brand == primary
        ? const Color(0xff67dbb2)
        : mkReadable(brand, surface);
    final scheme =
        ColorScheme.fromSeed(seedColor: brand, brightness: brightness).copyWith(
          primary: accent,
          onPrimary: mkReadable(Colors.white, accent),
          primaryContainer: primarySoft,
          onPrimaryContainer: standard
              ? const Color(0xff064e3b)
              : mkReadable(brand, primarySoft),
          surface: surface,
          surfaceContainerHighest: Color.lerp(
            surface,
            neutral,
            dark ? .23 : .10,
          ),
          error: dark ? const Color(0xffffa6b5) : const Color(0xffb52545),
          errorContainer: dark
              ? const Color(0xff45232e)
              : const Color(0xffffedf0),
          onErrorContainer: dark
              ? const Color(0xffffb5c0)
              : const Color(0xffa31939),
          onSurface: text,
          onSurfaceVariant: standard
              ? const Color(0xff586979)
              : mkReadable(Color.lerp(text, surface, .30)!, surface, 4.8),
          outlineVariant: standard
              ? const Color(0xffe4e9ed)
              : Color.lerp(neutral, surface, dark ? .55 : .70),
          outline: Color.lerp(neutral, surface, dark ? .15 : .38),
        );
    MkToneColors status(Color seed) {
      final soft = Color.lerp(seed, surface, dark ? .82 : .91)!;
      return MkToneColors(mkReadable(seed, soft), soft);
    }

    final compact = density == MkDensity.compact;
    final tokens = MkTokens(
      success: status(const Color(0xff087651)),
      automated: status(const Color(0xff7548b5)),
      warning: status(const Color(0xffaa6706)),
      info: status(const Color(0xff246ab6)),
      chartColors: List.unmodifiable(
        [
          brand,
          const Color(0xff6356a5),
          const Color(0xff3577b8),
          const Color(0xff168252),
          const Color(0xffbd790e),
          const Color(0xffc23a4b),
        ].map((color) => mkReadable(color, surface, 3)),
      ),
      panelPadding: compact ? MkSpace.cardInset : MkSpace.xl,
      itemGap: compact ? MkSpace.listGap : MkSpace.lg,
    );
    final border = BorderRadius.circular(MkRadius.control);
    final shape = RoundedRectangleBorder(borderRadius: border);
    final textTheme =
        (compact ? MkTypography.compactTextTheme : MkTypography.textTheme)
            .apply(bodyColor: text, displayColor: text)
            .copyWith(bodyLarge: MkSurfaceStyle.inputText(scheme));
    ButtonStyle button(Color foreground, {Color? fill}) => TextButton.styleFrom(
      foregroundColor: foreground,
      backgroundColor: fill,
      minimumSize: const Size(AppLayout.touchTarget, AppLayout.touchTarget),
      padding: const EdgeInsets.symmetric(
        horizontal: MkSpace.lg,
        vertical: MkSpace.md,
      ),
      textStyle: textTheme.labelLarge,
      shape: shape,
      tapTargetSize: MaterialTapTargetSize.padded,
    );
    return ThemeData(
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          ...const PageTransitionsTheme().builders,
          TargetPlatform.android: const _MkAndroidTransitions(),
        },
      ),
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      fontFamily: MkTypography.family,
      fontFamilyFallback: MkTypography.fallback,
      textTheme: textTheme,
      extensions: [tokens],
      visualDensity: VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: text,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: MkAppBarStyle.baseHeight,
        titleTextStyle: textTheme.titleLarge?.merge(MkTypography.appBarTitle),
      ),
      cardTheme: MkSurfaceStyle.card(scheme),
      filledButtonTheme: FilledButtonThemeData(
        style: MkActionStyle.primary(
          brand,
          onPrimary,
        ).copyWith(foregroundBuilder: MkIconStyle.actionPress),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: MkActionStyle.secondary(scheme)
            .copyWith(foregroundBuilder: MkIconStyle.actionPress),
      ),
      textButtonTheme: TextButtonThemeData(
        style: button(mkReadable(brand, surface)),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size.square(AppLayout.touchTarget),
          foregroundColor: text,
          shape: shape,
        ).copyWith(foregroundBuilder: MkIconStyle.press),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        sizeConstraints: const BoxConstraints.tightFor(
          width: AppLayout.touchTarget,
          height: AppLayout.touchTarget,
        ),
        iconSize: 24,
        elevation: 0,
        highlightElevation: 1,
        backgroundColor: brand,
        foregroundColor: onPrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MkRadius.fab),
        ),
      ),
      inputDecorationTheme: MkSurfaceStyle.input(scheme),
      chipTheme: ChipThemeData(
        shape: shape,
        side: BorderSide(color: scheme.outlineVariant),
        labelStyle: textTheme.labelMedium,
        checkmarkColor: scheme.onPrimaryContainer,
        deleteIconColor: scheme.onPrimaryContainer,
        backgroundColor: surface,
        selectedColor: primarySoft,
        padding: const EdgeInsets.all(MkSpace.sm),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: .82),
        thickness: .75,
        space: tokens.itemGap,
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: compact
            ? const EdgeInsets.symmetric(
                horizontal: MkSpace.md,
                vertical: MkSpace.xs,
              )
            : EdgeInsets.all(tokens.itemGap),
        minTileHeight: AppLayout.touchTarget,
        titleTextStyle: textTheme.titleSmall,
        subtitleTextStyle: textTheme.bodySmall?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(MkRadius.modal),
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        showDragHandle: false,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(MkRadius.modal),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: shape,
      ),
      dataTableTheme: DataTableThemeData(
        headingTextStyle: textTheme.labelLarge,
        dataTextStyle: textTheme.bodyMedium,
        dataRowMinHeight: AppLayout.touchTarget,
        dataRowMaxHeight: double.infinity,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: surface,
        surfaceTintColor: Colors.transparent,
        shape: shape,
      ),
    );
  }
}

// Keep Android's interactive Back gesture, but never cross-fade page text.
class _MkAndroidTransitions extends PredictiveBackPageTransitionsBuilder {
  const _MkAndroidTransitions();
  static final _slide = Tween<Offset>(
    begin: const Offset(1, 0),
    end: Offset.zero,
  ).chain(CurveTween(curve: Curves.easeInOutCubic));

  @override
  Duration get transitionDuration => const Duration(milliseconds: 240);
  @override
  Duration get reverseTransitionDuration => const Duration(milliseconds: 210);
  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (!route.opaque) return child;
    // Workspace routes share a Scaffold. Cover gaps between rows as well as
    // the rows themselves while the previous route is still being painted.
    final page = Material(
      color:
          Scaffold.maybeOf(context)?.widget.backgroundColor ??
          Theme.of(context).scaffoldBackgroundColor,
      child: child,
    );
    if (MediaQuery.disableAnimationsOf(context)) return page;
    return ValueListenableBuilder<bool>(
      valueListenable: route.navigator!.userGestureInProgressNotifier,
      child: page,
      builder: (context, gesturing, page) {
        // Keep Flutter's gesture detector mounted. Pin its ordinary fade
        // fallback at rest, and drive only the opaque foreground page.
        return super.buildTransitions<T>(
          route,
          context,
          gesturing ? animation : kAlwaysCompleteAnimation,
          gesturing ? secondaryAnimation : kAlwaysDismissedAnimation,
          SlideTransition(
            position: gesturing
                ? const AlwaysStoppedAnimation(Offset.zero)
                : animation.drive(_slide),
            textDirection: Directionality.of(context),
            child: page,
          ),
        );
      },
    );
  }
}
