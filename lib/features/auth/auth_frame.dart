import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';

import '../../core/ui/mk_ui.dart';
import '../../core/ui/auth_mark.dart';
import '../../core/theme/auth_theme.dart';
import 'auth_controller.dart';
import 'auth_copy.dart';

void backToLogin(BuildContext context) {
  if (context.canPop()) {
    context.pop();
  } else {
    context.go('/login');
  }
}

class AuthFrame extends StatelessWidget {
  final AuthController auth;
  final String title;
  final Widget child;
  final bool back;
  final bool busy;
  const AuthFrame({
    super.key,
    required this.auth,
    required this.title,
    required this.child,
    this.back = false,
    this.busy = false,
  });
  @override
  Widget build(BuildContext context) => Theme(
    data: MkAuthStyle.theme(
      Theme.of(context),
      signup: title == 'Create account',
    ),
    child: Builder(
      builder: (context) {
        final t = AuthCopy(auth.myanmar),
            theme = Theme.of(context),
            colors = Theme.of(context).colorScheme;
        final size = MediaQuery.sizeOf(context);
        final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
        final wide = size.width >= 900 && size.height >= 560 && scale <= 1.45;
        final short = size.height < 540;
        final banner =
            !wide &&
            scale <= 1.25 &&
            size.height >= (title == 'Create account' ? 800 : 640);
        final background = Color.lerp(
          theme.scaffoldBackgroundColor,
          colors.primary,
          .035,
        )!;
        return PopScope(
          canPop: !busy,
          child: _AuthViewport(
            child: Scaffold(
              backgroundColor: background,
              appBar: AppBar(
                backgroundColor: background,
                surfaceTintColor: Colors.transparent,
                elevation: 0,
                scrolledUnderElevation: 0,
                shape: const Border(),
                automaticallyImplyLeading: false,
                toolbarHeight: MkAppBarStyle.height(context),
                leadingWidth:
                    MkAppBarStyle.inset(MediaQuery.sizeOf(context).width) +
                    MkAppBarStyle.target,
                titleSpacing: back
                    ? MkAppBarStyle.titleGap
                    : MkAppBarStyle.inset(MediaQuery.sizeOf(context).width),
                actionsPadding: EdgeInsets.only(
                  right: MkAppBarStyle.inset(MediaQuery.sizeOf(context).width),
                ),
                leading: back
                    ? Padding(
                        padding: EdgeInsets.only(
                          left: MkAppBarStyle.inset(
                            MediaQuery.sizeOf(context).width,
                          ),
                        ),
                        child: IconButton(
                          tooltip: t('Back to login'),
                          style: MkAppBarStyle.icon(colors),
                          onPressed: busy ? null : () => backToLogin(context),
                          icon: const MkNavigationIcon(MkNavGlyph.back),
                        ),
                      )
                    : null,
                title: wide || banner
                    ? null
                    : LayoutBuilder(
                        builder: (context, box) => Row(
                          children: [
                            SizedBox.square(
                              dimension: box.maxWidth.clamp(0.0, 34.0),
                              child: const MkAuthMark(size: 34),
                            ),
                            if (box.maxWidth >= 158 * scale) ...[
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  mkAppName,
                                  style: theme.textTheme.titleLarge,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                actions: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: TextButton(
                      onPressed: busy ? null : auth.toggleLanguage,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(0, MkAppBarStyle.target),
                        backgroundColor: colors.surface,
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(color: colors.outlineVariant),
                        ),
                      ),
                      child: Semantics(
                        label: 'English / မြန်မာ',
                        toggled: auth.myanmar,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final lang in ['EN', 'မြန်မာ'])
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: (lang == 'EN') != auth.myanmar
                                      ? colors.primary
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(
                                    MkRadius.small,
                                  ),
                                ),
                                child: Text(
                                  lang,
                                  style: TextStyle(
                                    fontSize: 12,
                                    height: 1.8,
                                    color: (lang == 'EN') != auth.myanmar
                                        ? colors.onPrimary
                                        : colors.onSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              body: SafeArea(
                top: false,
                child: LayoutBuilder(
                  builder: (context, box) {
                    final edge = short
                        ? 8.0
                        : box.maxWidth < 420
                        ? 14.0
                        : 24.0;
                    final signup = title == 'Create account';
                    final inset = short
                        ? 16.0
                        : box.maxWidth < 420
                        ? 18.0
                        : wide
                        ? 36.0
                        : 28.0;
                    final formWidth = signup ? AppLayout.fieldWidth : 448.0;
                    final maxWidth = wide ? 944.0 : formWidth + 2 * inset;
                    return SingleChildScrollView(
                      key: PageStorageKey('auth-$title'),
                      padding: EdgeInsets.all(edge),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          minHeight: (box.maxHeight - 2 * edge).clamp(
                            0.0,
                            double.infinity,
                          ),
                        ),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: maxWidth),
                            child: _AuthPanel(
                              inset: inset,
                              wide: wide,
                              banner: banner,
                              formWidth: formWidth,
                              tagline: t('Simple POS for Everyday Business'),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (back) ...[
                                    if (!signup && !short && !banner) ...[
                                      Align(
                                        alignment: Alignment.centerLeft,
                                        child: Container(
                                          padding: const EdgeInsets.all(12),
                                          decoration: BoxDecoration(
                                            color: colors.primaryContainer,
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                          child: MkIcon(
                                            MkIcons.lockKey,
                                            color: colors.primary,
                                            size: 26,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 16),
                                    ],
                                    Text(
                                      t(signup ? title : 'Reset password'),
                                      style: theme.textTheme.titleMedium,
                                    ),
                                    const SizedBox(height: 16),
                                  ],
                                  child,
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

// A keyboard may stay open while rotation changes the form's column count.
class _AuthViewport extends StatefulWidget {
  const _AuthViewport({required this.child});
  final Widget child;
  @override
  State<_AuthViewport> createState() => _AuthViewportState();
}

class _AuthViewportState extends State<_AuthViewport> {
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Also observe rotation when the keyboard inset stays unchanged.
    MediaQuery.sizeOf(context);
    if (MediaQuery.viewInsetsOf(context).bottom == 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ModalRoute.isCurrentOf(context) != true) return;
      final focus = FocusManager.instance.primaryFocus?.context;
      if (focus == null ||
          !focus.mounted ||
          focus.findAncestorStateOfType<_AuthViewportState>() != this) {
        return;
      }
      focus.visitAncestorElements((element) {
        if (element.widget is! TextField) return true;
        Scrollable.ensureVisible(element, alignment: .4);
        return false;
      });
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _AuthPanel extends StatelessWidget {
  const _AuthPanel({
    required this.wide,
    required this.banner,
    required this.inset,
    required this.formWidth,
    required this.tagline,
    required this.child,
  });
  final bool wide, banner;
  final double inset, formWidth;
  final String tagline;
  final Widget child;
  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(22);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: [
          BoxShadow(
            color: colors.shadow.withValues(alpha: .07),
            blurRadius: 32,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Material(
        color: colors.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: colors.outlineVariant),
        ),
        child: LayoutBuilder(
          builder: (context, panel) {
            final brandWidth = wide
                ? panel.maxWidth - formWidth - 2 * inset
                : 0.0;
            return Stack(
              children: [
                if (wide)
                  Positioned(
                    left: 0,
                    top: 0,
                    bottom: 0,
                    width: brandWidth,
                    child: _BrandPanel(tagline: tagline),
                  ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (banner) _BrandPanel(tagline: tagline, horizontal: true),
                    Padding(
                      padding: EdgeInsets.fromLTRB(
                        brandWidth + inset,
                        inset,
                        inset,
                        inset,
                      ),
                      child: ConstrainedBox(
                        constraints: BoxConstraints(minHeight: wide ? 344 : 0),
                        child: child,
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel({required this.tagline, this.horizontal = false});
  final bool horizontal;
  final String tagline;
  Widget _logo(double diameter) => Container(
    width: diameter,
    height: diameter,
    alignment: Alignment.center,
    decoration: const BoxDecoration(
      shape: BoxShape.circle,
      color: Color(0xfff3fff9),
    ),
    child: MkAuthMark(size: diameter * .60),
  );
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xff075e50), Color(0xff063c38)],
      ),
    ),
    child: Stack(
      alignment: Alignment.center,
      children: [
        for (final diameter in [320.0, 410.0, 510.0])
          Positioned(
            width: diameter,
            height: diameter,
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white.withValues(alpha: .08)),
              ),
            ),
          ),
        if (horizontal)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 15),
            child: Row(
              children: [
                _logo(60),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          mkAppName,
                          style: MkAuthStyle.brand.copyWith(
                            fontSize: 23,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        tagline,
                        style: const TextStyle(
                          fontSize: 12,
                          height: 1.4,
                          color: Color(0xffc2ebe0),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          )
        else
          Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(child: FittedBox(child: _logo(176))),
                const SizedBox(height: 24),
                FittedBox(
                  child: Text(
                    mkAppName,
                    style: MkAuthStyle.brand.copyWith(color: Colors.white),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  tagline,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.5,
                    color: Color(0xffc2ebe0),
                  ),
                ),
              ],
            ),
          ),
      ],
    ),
  );
}
