import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/workspace/workspace_modules.dart';
import 'package:mkpos_mobile/features/shop/shop_section.dart';

import 'ui_fonts.dart';

void main() {
  useUiFonts();
  testWidgets('Toolbar stays 48dp, presses at 92% and uses high contrast ink', (
    t,
  ) async {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      final style = MkAppBarStyle.icon(theme.colorScheme);
      await t.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Center(
              child: IconButton(
                style: style,
                onPressed: () {},
                icon: const MkNavigationIcon(MkNavGlyph.menu),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      final button = find.byType(IconButton);
      final icon = find.byType(MkNavigationIcon);
      expect(t.getSize(button), const Size.square(48));
      expect(t.getSize(icon), const Size.square(25));
      expect(IconTheme.of(t.element(icon)).color, theme.colorScheme.onSurface);
      final gesture = await t.startGesture(t.getCenter(button));
      await t.pump(const Duration(milliseconds: 120));
      expect(t.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, .92);
      expect(t.getSize(button), const Size.square(48));
      await gesture.up();
      await t.pumpAndSettle();
    }
  });
  testWidgets('Press feedback keeps the button target and fires once', (
    t,
  ) async {
    var taps = 0;
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: Center(
            child: MkIconButton(
              label: 'Edit',
              icon: MkIcons.edit,
              onPressed: () => taps++,
            ),
          ),
        ),
      ),
    );
    final button = find.byType(IconButton);
    final original = t.getRect(button);
    expect(original.shortestSide, greaterThanOrEqualTo(48));
    final gesture = await t.startGesture(original.center);
    // Sample the press before a long press opens the button tooltip.
    await t.pump(const Duration(milliseconds: 130));
    await t.pump(const Duration(milliseconds: 170));
    expect(t.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, .94);
    expect(t.getRect(button), original);
    await gesture.up();
    await t.pumpAndSettle();
    expect(t.widget<AnimatedScale>(find.byType(AnimatedScale)).scale, 1);
    expect(taps, 1);
  });
  test('Module references and action icons use the local font', () {
    for (final name in {
      ...WorkspaceModules.all.map((m) => m.icon),
      ...WorkspaceModules.drawerLinks.map((m) => m.icon),
      ...ShopSection.values.map((m) => m.icon),
    }) {
      expect(MkIcons.named[name]?.fontFamily, 'MkPhosphor', reason: name);
    }
    expect(MkIcons.shades[MkIcons.product], isNotNull);
  });
  testWidgets('Icons render in both themes and respect reduced motion', (
    tester,
  ) async {
    final boundary = GlobalKey();
    for (final dark in [false, true]) {
      final theme = dark ? AppTheme.dark : AppTheme.light;
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: MediaQuery(
            data: const MediaQueryData(disableAnimations: true),
            child: Center(
              child: RepaintBoundary(
                key: boundary,
                child: Material(
                  child: SizedBox(
                    width: 420,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final selected in [false, true])
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                for (final item in MkNavGlyph.values.take(5))
                                  MkNavigationIcon(
                                    item,
                                    selected: selected,
                                    color: selected
                                        ? theme.colorScheme.primary
                                        : theme.colorScheme.onSurfaceVariant,
                                  ),
                              ],
                            ),
                          Wrap(
                            spacing: 12,
                            runSpacing: 8,
                            children: [
                              for (final item in MkNavGlyph.values.skip(5))
                                MkNavigationIcon(item),
                            ],
                          ),
                          const Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              MkIconTile(MkIcons.payment),
                              MkIconTile(MkIcons.star),
                              MkIconTile(MkIcons.customer),
                              MkIconTile(MkIcons.truck),
                              MkIconTile(MkIcons.shieldCheck),
                              MkIconTile(MkIcons.chat),
                            ],
                          ),
                          Wrap(
                            children: [
                              for (final icon in MkIcons.named.values)
                                SizedBox.square(
                                  dimension: 36,
                                  child: Center(child: MkIcon(icon, size: 22)),
                                ),
                            ],
                          ),
                          const MkEmptyState(
                            title: 'No products',
                            message: 'Add a product to start.',
                            icon: MkIcons.product,
                          ),
                          const MkDisclosureIcon(true),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester.widget<AnimatedRotation>(find.byType(AnimatedRotation)).duration,
        Duration.zero,
      );
      if (Platform.environment['MKPOS_UI_SCREENSHOTS'] == '1') {
        final box =
            boundary.currentContext!.findRenderObject()!
                as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final image = await box.toImage(pixelRatio: 2);
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          final file = File('artifacts/icons/${dark ? 'dark' : 'light'}.png');
          await file.parent.create(recursive: true);
          await file.writeAsBytes(data!.buffer.asUint8List());
          image.dispose();
        });
      }
    }
  });
}
