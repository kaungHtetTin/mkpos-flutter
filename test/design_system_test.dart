import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/core/config/app_config.dart';
import 'package:mkpos_mobile/features/foundation/foundation_screen.dart';
import 'package:mkpos_mobile/features/design_system/components_screen.dart';

Widget host(Widget child, {ThemeData? theme, double scale = 1}) => MaterialApp(
  theme: theme ?? AppTheme.light,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: TextScaler.linear(scale), disableAnimations: true),
    child: child!,
  ),
  home: Material(child: child),
);

double contrast(Color a, Color b) {
  final x = a.computeLuminance(), y = b.computeLuminance();
  return x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05);
}

void main() {
  testWidgets('Long account amounts move below the label before wrapping', (
    t,
  ) async {
    const amount = '1,234,567,890 Ks';
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      await t.pumpWidget(
        host(
          const Center(
            child: SizedBox(width: 260, child: MkKeyValue('Balance', amount)),
          ),
          theme: theme,
        ),
      );
      expect(
        t.getTopLeft(find.text(amount)).dy,
        greaterThan(t.getBottomLeft(find.text('Balance')).dy),
      );
      expect(
        t.getTopLeft(find.text(amount)).dx,
        t.getTopLeft(find.text('Balance')).dx,
      );
      expect(t.takeException(), isNull);
    }
  });
  testWidgets('Form fields use the available width up to the shared limits', (
    t,
  ) async {
    for (final width in [280, 360, 540, 768, 1024, 1366]) {
      await t.pumpWidget(
        host(
          SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final field in [
                  const MkTextField(label: 'Name'),
                  const MkTextField(
                    label: 'Amount',
                    keyboardType: TextInputType.number,
                  ),
                  const MkTextField(label: 'Notes', maxLines: 3),
                  MkSelect<String>(
                    label: 'Type',
                    value: 'a',
                    options: const {'a': 'A'},
                    onChanged: (_) {},
                  ),
                ])
                  Align(
                    alignment: Alignment.centerLeft,
                    child: SizedBox(width: width.toDouble(), child: field),
                  ),
              ],
            ),
          ),
        ),
      );
      final fields = find.byType(InputDecorator);
      expect(fields, findsNWidgets(4));
      for (final (i, limit) in [480, 360, 640, 480].indexed) {
        expect(t.getSize(fields.at(i)).width, width.clamp(0, limit).toDouble());
      }
    }
  });
  test('payment and fulfilment badges share tones before translation', () {
    for (final label in ['Paid', 'Settled', 'completed']) {
      expect(mkStatusTone(label), MkTone.success);
    }
    for (final label in [
      'Part paid',
      'Partially paid',
      'partial_payment',
      'Pending',
    ]) {
      expect(mkStatusTone(label), MkTone.warning);
    }
    for (final label in ['Unpaid', 'Due', 'Failed', 'Out of stock']) {
      expect(mkStatusTone(label), MkTone.danger);
    }
    expect(mkStatusTone('Cancelled'), MkTone.neutral);
    expect(mkStatusTone('Processing'), MkTone.info);
    expect(mkStatusTone('Credit'), MkTone.info);
    expect(mkStatusTone('AI'), MkTone.automated);
  });

  testWidgets('comparison respects direction and hides undefined percentages', (
    tester,
  ) async {
    for (final expense in [false, true]) {
      await tester.pumpWidget(
        host(
          MkMetricDelta(
            current: 125,
            previous: 100,
            change: '25 Ks',
            expense: expense,
          ),
        ),
      );
      expect(find.text('25 Ks · 25.0%'), findsOneWidget);
      expect(
        tester.widget<MkBadge>(find.byType(MkBadge)).tone,
        expense ? MkTone.danger : MkTone.success,
      );
    }
    for (final value in [0.0, -12.0]) {
      await tester.pumpWidget(
        host(MkMetricDelta(current: 1, previous: value, change: 'delta')),
      );
      expect(find.text('delta'), findsOneWidget);
      expect(find.textContaining('%'), findsNothing);
    }
  });

  testWidgets(
    'trend requires at least two finite observations and supports flat sales',
    (tester) async {
      for (final values in [
        <double>[],
        [1.0],
        [double.nan, 2.0],
        [0.0, 0.0],
        [5.0, 2.0, 8.0],
      ]) {
        await tester.pumpWidget(host(Center(child: MkSparkline(values))));
        final chart = find.descendant(
          of: find.byType(MkSparkline),
          matching: find.byType(CustomPaint),
        );
        expect(
          chart,
          values.length >= 2 && values.every((v) => v.isFinite)
              ? findsOneWidget
              : findsNothing,
        );
        expect(tester.takeException(), isNull);
      }
    },
  );

  testWidgets(
    'reduced motion and changing amounts keep only the current value',
    (tester) async {
      await tester.pumpWidget(host(const MkAmount('10 Ks')));
      expect(
        find.descendant(
          of: find.byType(MkAmount),
          matching: find.byType(AnimatedSwitcher),
        ),
        findsNothing,
      );
      for (final value in ['10 Ks', '11 Ks']) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.dark,
            home: Material(child: MkAmount(value)),
          ),
        );
      }
      expect(find.text('10 Ks'), findsNothing);
      expect(find.text('11 Ks'), findsOneWidget);
      await tester.pumpAndSettle();
    },
  );

  test('workspace surfaces use the approved Products palette and sizes', () {
    final light = AppTheme.light;
    expect(light.scaffoldBackgroundColor, const Color(0xfff7f9fa));
    expect(light.colorScheme.primary, const Color(0xff086b50));
    expect(light.colorScheme.primaryContainer, const Color(0xffe8f5ef));
    for (final theme in [light, AppTheme.dark]) {
      final shape = theme.cardTheme.shape! as RoundedRectangleBorder;
      expect(shape.side.color, theme.colorScheme.outlineVariant);
      expect(shape.side.width, .65);
      expect(
        theme.cardTheme.elevation,
        theme.brightness == Brightness.dark ? 0 : .5,
      );
      final input =
          theme.inputDecorationTheme.focusedBorder! as OutlineInputBorder;
      expect(input.borderRadius, BorderRadius.circular(10));
      expect(input.borderSide.width, 1.5);
      expect(theme.floatingActionButtonTheme.sizeConstraints?.minWidth, 48);
    }
    for (final color in [MkSurfaceStyle.hero, MkSurfaceStyle.darkHero]) {
      expect(contrast(MkSurfaceStyle.onHero, color), greaterThanOrEqualTo(4.5));
    }
  });

  test('compact themes share record, badge and spacing measurements', () {
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      final text = theme.textTheme;
      final tokens = theme.extension<MkTokens>()!;
      expect(theme.appBarTheme.titleTextStyle?.fontSize, 18);
      expect(text.titleSmall?.fontSize, 14);
      expect(text.titleSmall?.fontWeight, FontWeight.w600);
      expect(text.bodyMedium?.fontSize, 13);
      expect(text.bodySmall?.fontSize, 12);
      expect(text.labelSmall?.fontSize, 11);
      expect(text.labelSmall?.fontWeight, FontWeight.w600);
      expect(tokens.panelPadding, 12);
      expect(tokens.itemGap, 8);
      expect(MkSpace.cardPadding, EdgeInsets.all(tokens.panelPadding));
      expect(MkSpace.listGap, tokens.itemGap);
      expect(MkSpace.fieldGap, 8);
      expect(MkSpace.labelGap, 4);
      expect(MkSpace.sectionGap, 16);
    }
  });

  testWidgets(
    'compact sheet keeps title and close visible while choices scroll',
    (tester) async {
      int? chosen;
      await tester.pumpWidget(
        host(
          Builder(
            builder: (context) => MkButton(
              label: 'Choose',
              onPressed: () async {
                chosen = await showMkSheet<int>(
                  context,
                  title: 'Category',
                  layout: MkSheetLayout.menu,
                  child: Column(
                    children: [
                      for (var i = 0; i < 30; i++)
                        MkSheetAction<int>(
                          value: i,
                          label: 'Item $i',
                          icon: MkIcons.squaresFour,
                          selected: i == 1,
                          enabled: i != 0,
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      );
      await tester.tap(find.text('Choose'));
      await tester.pumpAndSettle();
      final title = find.text('Category');
      final origin = tester.getTopLeft(title);
      expect(find.byIcon(MkIcons.check), findsOneWidget);
      await tester.tap(find.text('Item 0'));
      await tester.pumpAndSettle();
      expect(title, findsOneWidget);
      await tester.ensureVisible(find.text('Item 29'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(title), origin);
      expect(find.byTooltip('Close panel').hitTestable(), findsOneWidget);
      await tester.tap(find.text('Item 29'));
      await tester.pumpAndSettle();
      expect(chosen, 29);
      expect(find.text('Choose'), findsOneWidget);
    },
  );

  testWidgets('picker fits above keyboard and Back returns to source', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 720);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => MkButton(
            label: 'Open picker',
            onPressed: () => showMkSheet<void>(
              context,
              title: 'Choose supplier',
              layout: MkSheetLayout.picker,
              child: ListView(children: const [Text('Sample supplier')]),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open picker'));
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(
      tester.getBottomLeft(find.byType(ListView)).dy,
      lessThanOrEqualTo(420),
    );
    expect(find.text('Sample supplier').hitTestable(), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Choose supplier'), findsNothing);
    expect(find.text('Open picker'), findsOneWidget);
  });

  test('semantic colors stay readable in both themes and custom branding', () {
    for (final brightness in Brightness.values) {
      for (final brand in [
        AppTheme.primary,
        const Color(0xffffff00),
        const Color(0xff182eaa),
      ]) {
        final theme = AppTheme.build(brightness: brightness, brand: brand);
        final scheme = theme.colorScheme;
        expect(
          contrast(scheme.onSurface, scheme.surface),
          greaterThanOrEqualTo(7),
        );
        expect(
          contrast(scheme.primary, scheme.surface),
          greaterThanOrEqualTo(4.5),
        );
        final tokens = theme.extension<MkTokens>()!;
        for (final pair in [
          tokens.success,
          tokens.warning,
          tokens.info,
          tokens.automated,
        ]) {
          expect(
            contrast(pair.foreground, pair.background),
            greaterThanOrEqualTo(4.5),
          );
        }
        expect(tokens.chartColors, hasLength(6));
        for (final color in tokens.chartColors) {
          expect(contrast(color, scheme.surface), greaterThanOrEqualTo(3));
        }
      }
    }
  });

  testWidgets('workspace cards and stacks use compact spacing by default', (
    t,
  ) async {
    for (final (theme, compact) in [
      (AppTheme.light, true),
      (AppTheme.dark, true),
      (AppTheme.build(density: MkDensity.comfortable), false),
    ]) {
      await t.pumpWidget(
        host(
          const MkPageBody(
            child: MkPanel(
              child: MkStack(children: [Text('First'), Text('Second')]),
            ),
          ),
          theme: theme,
        ),
      );
      await t.pumpAndSettle();
      final card = t.getRect(find.byType(Card));
      final first = t.getRect(find.text('First'));
      expect(card.left, 14);
      expect(first.left - card.left, compact ? 12 : 24);
      expect(first.top - card.top, compact ? 12 : 24);
      expect(
        t.getTopLeft(find.text('Second')).dy - first.bottom,
        compact ? 8 : 16,
      );
    }
    for (final theme in [AppTheme.light, AppTheme.dark]) {
      expect(theme.extension<MkTokens>()!.itemGap, 8);
      expect(theme.textTheme.titleMedium!.fontSize, 15);
      expect(theme.textTheme.bodyMedium!.fontSize, 13);
      expect(theme.textTheme.bodySmall!.fontSize, 12);
    }
  });
  testWidgets('compact density preserves actionable touch targets', (
    tester,
  ) async {
    await tester.pumpWidget(
      host(
        Column(
          children: [
            MkButton(label: 'Save', onPressed: () {}),
            MkRecordTile(title: 'Record', onTap: () {}),
          ],
        ),
        theme: AppTheme.build(density: MkDensity.compact),
      ),
    );
    expect(
      tester.getSize(find.byType(FilledButton)).height,
      greaterThanOrEqualTo(48),
    );
    final tile = find.descendant(
      of: find.byType(MkRecordTile),
      matching: find.byType(InkWell),
    );
    expect(tester.getSize(tile).height, greaterThanOrEqualTo(48));
  });

  testWidgets('busy action cannot submit and spinner honors reduced motion', (
    tester,
  ) async {
    var calls = 0;
    await tester.pumpWidget(
      host(MkButton(label: 'Save', busy: true, onPressed: () => calls++)),
    );
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
    expect(
      tester
          .widget<CircularProgressIndicator>(
            find.byType(CircularProgressIndicator),
          )
          .value,
      isNotNull,
    );
    expect(calls, 0);
  });

  testWidgets('clear search emits once and preserves input focus', (
    tester,
  ) async {
    final controller = TextEditingController(text: 'tea');
    addTearDown(controller.dispose);
    final changes = <String>[];
    await tester.pumpWidget(
      host(MkSearchField(controller: controller, onChanged: changes.add)),
    );
    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();
    expect(controller.text, isEmpty);
    expect(changes, ['']);
    expect(
      tester.widget<TextField>(find.byType(TextField)).focusNode!.hasFocus,
      isTrue,
    );
  });

  testWidgets(
    'external filter resets update select without remounting its field',
    (tester) async {
      String? value = 'all';
      final changes = <String?>[];
      late StateSetter update;
      await tester.pumpWidget(
        host(
          StatefulBuilder(
            builder: (context, setState) {
              update = setState;
              return MkSelect<String>(
                label: 'Category',
                value: value,
                options: const {'all': 'All', 'retail': 'Retail'},
                onChanged: (selected) {
                  changes.add(selected);
                  update(() => value = selected);
                },
              );
            },
          ),
        ),
      );
      final original = tester.state(
        find.byType(DropdownButtonFormField<String>),
      );
      update(() => value = 'retail');
      await tester.pump();
      expect(
        tester.state(find.byType(DropdownButtonFormField<String>)),
        same(original),
      );
      expect((original as FormFieldState<String>).value, 'retail');
      expect(changes, isEmpty);
    },
  );

  for (final width in [320.0, 768.0, 1366.0]) {
    for (final brightness in Brightness.values) {
      testWidgets(
        'gallery fits width $width / ${brightness.name} at large text',
        (tester) async {
          tester.view.physicalSize = Size(width, 1000);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          await tester.pumpWidget(
            host(ComponentsScreen(initialBrightness: brightness), scale: 2),
          );
          await tester.pump();
          expect(tester.takeException(), isNull);
          expect(find.text('Shared UI library'), findsOneWidget);
        },
      );
    }
  }

  testWidgets('sheet and confirmation cancel restore their source route', (
    tester,
  ) async {
    bool? result;
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => MkPageScaffold(
            title: 'Source',
            body: Column(
              children: [
                MkButton(
                  label: 'Open choices',
                  onPressed: () => showMkSheet<void>(
                    context,
                    title: 'Choices',
                    child: const Text('Read-only choice'),
                  ),
                ),
                MkButton(
                  label: 'Remove',
                  onPressed: () async {
                    result = await showMkConfirmation(
                      context,
                      title: 'Remove record?',
                      message: 'Linked history remains.',
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open choices'));
    await tester.pumpAndSettle();
    expect(find.text('Choices'), findsOneWidget);
    await tester.tap(find.byTooltip('Close panel'));
    await tester.pumpAndSettle();
    expect(find.text('Source'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(result, isFalse);
    expect(find.text('Source'), findsOneWidget);
    await tester.tap(find.text('Remove'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm'));
    await tester.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('preview controls update local state and close their surfaces', (
    tester,
  ) async {
    await tester.pumpWidget(host(const ComponentsScreen()));
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Dark preview'));
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Dark preview'),
          )
          .value,
      isTrue,
    );
    expect(
      MkTokens.of(tester.element(find.text('Buttons and feedback')))
          .panelPadding,
      MkSpace.md,
    );
    await tap(find.text('Compact spacing'));
    expect(
      MkTokens.of(tester.element(find.text('Buttons and feedback')))
          .panelPadding,
      MkSpace.xl,
    );
    await tap(find.text('Primary action'));
    expect(find.text('Primary action selected in preview.'), findsOneWidget);
    await tap(find.byTooltip('Dismiss message'));
    expect(find.text('Primary action selected in preview.'), findsNothing);
    await tap(find.text('Secondary'));
    expect(find.text('Secondary action selected in preview.'), findsOneWidget);
    await tap(find.text('Text action'));
    expect(find.text('Text action selected in preview.'), findsOneWidget);
    final search = find.descendant(
      of: find.byType(MkSearchField),
      matching: find.byType(TextField),
    );
    await tester.ensureVisible(search);
    await tester.enterText(search, 'coffee');
    await tester.pumpAndSettle();
    expect(find.text('Search preview: coffee'), findsOneWidget);
    await tap(find.byTooltip('Clear search'));
    expect(find.text('Search preview: coffee'), findsNothing);
    await tap(find.text('Filters'));
    expect(find.text('Filter choices'), findsOneWidget);
    await tap(find.byTooltip('Close panel'));
    await tap(
      find.descendant(
        of: find.byType(MkSelect<String>),
        matching: find.byType(DropdownButton<String>),
      ),
    );
    await tap(find.text('Retail').last);
    expect(
      tester
          .state<FormFieldState<String>>(
            find.byType(DropdownButtonFormField<String>),
          )
          .value,
      'retail',
    );
    await tap(find.text('Include inactive records'));
    expect(
      tester.widget<CheckboxListTile>(find.byType(CheckboxListTile)).value,
      isTrue,
    );
    await tap(find.text('Active').first);
    expect(
      tester
          .widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Active'))
          .value,
      isFalse,
    );
    await tap(find.text('In stock'));
    expect(tester.widget<FilterChip>(find.byType(FilterChip)).selected, isTrue);
    await tap(find.text('Sample customer'));
    expect(find.text('Sample detail'), findsOneWidget);
    await tap(find.byTooltip('Close panel'));
    await tap(find.text('Load more'));
    expect(find.text('You’re all caught up'), findsOneWidget);
    await tap(find.text('Remove sample'));
    await tap(find.text('Cancel'));
    expect(find.text('Sample removal cancelled.'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(SnackBar),
        matching: find.byType(IconButton),
      ),
    );
    await tester.pumpAndSettle();
    await tap(find.text('Remove sample'));
    await tap(find.text('Remove'));
    expect(find.text('Sample removal confirmed in preview.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('shared refresh dispatches app and page callbacks once', (
    tester,
  ) async {
    var app = 0, page = 0;
    final pending = Completer<void>();
    await tester.pumpWidget(
      host(
        MkPageBody(
          refreshApp: () async {
            app++;
            await pending.future;
          },
          onRefresh: () async {
            page++;
            await pending.future;
          },
          child: const Text('Page'),
        ),
      ),
    );
    final indicator = tester.state<RefreshIndicatorState>(
      find.byType(RefreshIndicator),
    );
    final done = indicator.show();
    await tester.pump(const Duration(seconds: 1));
    indicator.show();
    await tester.pump(const Duration(seconds: 1));
    expect(app, 1);
    expect(page, 1);
    pending.complete();
    await tester.pumpAndSettle();
    await done;
  });

  testWidgets('Components Back retains foundation status, element and scroll', (
    tester,
  ) async {
    var calls = 0;
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: AppTheme.light,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        routes: {'/components': (_) => const ComponentsScreen()},
        home: FoundationScreen(
          config: AppConfig(),
          checkConnection: () async {
            calls++;
          },
        ),
      ),
    );
    await tester.ensureVisible(find.text('Check connection'));
    await tester.tap(find.text('Check connection'));
    await tester.pumpAndSettle();
    final original = tester.element(find.byType(FoundationScreen));
    final scroll = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byType(MkPageBody),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    final offset = scroll.position.pixels;
    await tester.tap(find.byTooltip('Components'));
    await tester.pumpAndSettle();
    expect(find.text('Shared UI library'), findsOneWidget);
    navigator.currentState!.pop();
    await tester.pumpAndSettle();
    expect(tester.element(find.byType(FoundationScreen)), same(original));
    expect(scroll.position.pixels, offset);
    expect(calls, 1);
    expect(find.text('Connected. The live API is healthy.'), findsOneWidget);
  });
}
