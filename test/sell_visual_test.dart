import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'dart:io';
import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/sell/sell_widgets.dart';
import 'package:mkpos_mobile/features/sell/sell_checkout_screen.dart';
import 'package:mkpos_mobile/features/sell/sell_customer_screen.dart';

import 'sell_test.dart' as fixtures;

import 'package:mkpos_mobile/features/sell/sell_overlays.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  setUpAll(() async {
    await (FontLoader(
      'MaterialIcons',
    )..addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'))).load();
    for (final name in ['NotoSansMyanmar', 'Inter', 'MkPhosphor']) {
      await (FontLoader(
        name,
      )..addFont(rootBundle.load('assets/fonts/$name.ttf'))).load();
    }
  });
  for (final sample in [
    (360.0, 1.0, false, false),
    (393.0, 1.0, false, true),
    (320.0, 2.0, true, true),
    (768.0, 2.0, true, true),
    (840.0, 2.0, true, true),
    (1366.0, 1.0, false, false),
  ]) {
    testWidgets(
      'Sell visual geometry ${sample.$1} scale ${sample.$2} Myanmar ${sample.$4}',
      (tester) async {
        final f = fixtures.SellFixture();
        f.harness.metadata['language'] = sample.$4 ? 'my' : 'en';
        final c = await f.launch(
          tester,
          width: sample.$1,
          scale: sample.$2,
          dark: sample.$3,
        );
        Future<void> capture(String name) async {
          expect(tester.takeException(), isNull);
          if (Platform.environment['MKPOS_UI_SCREENSHOTS'] != '1') return;
          final boundary = tester.renderObject<RenderRepaintBoundary>(
            find.byKey(const ValueKey('ui-audit-root')),
          );
          await tester.runAsync(() async {
            final image = await boundary.toImage();
            final bytes = await image.toByteData(
              format: ui.ImageByteFormat.png,
            );
            final file = File(
              '../artifacts/flutter-device-setup/ui-review/${sample.$1.toInt()}-$name.png',
            );
            await file.parent.create(recursive: true);
            await file.writeAsBytes(bytes!.buffer.asUint8List());
            image.dispose();
          });
        }

        c.settings['payment_methods'] =
            'Cash,Wallet Pay,Banking Pay,KPay,Wave Pay';
        c.add(fixtures.product(1));
        await tester.pumpAndSettle();
        final bar = find.byType(SellSummaryBar);
        expect(find.textContaining('{line}'), findsNothing);
        final action = find.descendant(
          of: bar,
          matching: find.byType(FilledButton),
        );
        expect(
          tester.getRect(bar).right - tester.getRect(action).right,
          closeTo(17, .1),
        );
        final referenceButtonHeight = tester
            .getSize(
              find.descendant(of: action, matching: find.byType(Material)).last,
            )
            .height;
        await capture('products');
        if (sample.$1 >= 360 && sample.$2 == 1) {
          final toggle = find.byKey(const ValueKey('sell-view'));
          await tester.tap(toggle);
          await tester.pumpAndSettle();
          expect(c.workspace.preferences.grid, isTrue);
          expect(
            tester.getTopLeft(find.byKey(const ValueKey('sell-product-1'))).dy,
            tester.getTopLeft(find.byKey(const ValueKey('sell-product-2'))).dy,
          );
          await capture('grid');
          await tester.tap(find.byTooltip('Add Product 2'));
          await tester.pumpAndSettle();
          expect(c.cart, hasLength(2));
          await tester.tap(
            find.descendant(
              of: find.byKey(const ValueKey('sell-product-2')),
              matching: find.byTooltip(
                tester.element(bar).tr('Decrease quantity'),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(c.cart, hasLength(1));
          await tester.tap(toggle);
          await tester.pumpAndSettle();
          expect(c.workspace.preferences.grid, isFalse);
        }
        if (sample.$1 == 360 || sample.$1 == 393) {
          final first = find.byKey(const ValueKey('sell-product-1'));
          final second = find.byKey(const ValueKey('sell-product-2'));
          final initial = tester.getRect(second);
          expect(tester.getSize(first).height, initial.height);
          await tester.tap(find.byTooltip('Add Product 2'));
          await tester.pumpAndSettle();
          expect(tester.getRect(second), initial);
          expect(find.byKey(const ValueKey('sell-quantity-2')), findsOneWidget);
          await tester.tap(
            find.descendant(
              of: second,
              matching: find.byTooltip(
                tester.element(bar).tr('Decrease quantity'),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.getRect(second), initial);
          expect(find.byTooltip('Add Product 2'), findsOneWidget);
          expect(c.cart.length, 1);
        }
        unawaited(showSellFilters(tester.element(bar), c));
        await tester.pumpAndSettle();
        await capture('filters');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(
          find.byTooltip(tester.element(bar).tr('View cart')).first,
        );
        await tester.pumpAndSettle();
        await capture('cart');
        final router = GoRouter.of(tester.element(bar));
        router.push('/sell/checkout');
        await tester.pumpAndSettle();
        unawaited(
          showSellCustomerPicker(
            tester.element(find.byType(SellCheckoutScreen)),
            c,
          ),
        );
        await tester.pumpAndSettle();
        await capture('customer-picker');
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        final toggle = find.byKey(const ValueKey('checkout-discount-toggle'));
        await tester.ensureVisible(toggle);
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        final discount = find.byKey(const ValueKey('sale-discount'));
        expect(tester.getSize(discount).width, greaterThanOrEqualTo(150));
        expect(tester.getSize(discount).height, greaterThanOrEqualTo(48));
        await tester.ensureVisible(discount);
        await tester.pumpAndSettle();
        await capture('discount');
        // The value is deliberately long to check readable input width/scrolling.
        await tester.enterText(discount, '123456789');
        await tester.pumpAndSettle();
        await capture('discount-long');
        c.payment(discount: '0');
        await tester.ensureVisible(toggle);
        await tester.pumpAndSettle();
        await tester.tap(toggle);
        await tester.pumpAndSettle();
        final paid = find.byKey(const ValueKey('sale-paid'));
        await tester.ensureVisible(paid);
        await tester.pumpAndSettle();
        await capture('payment');
        if (sample.$1 >= 600) {
          expect(
            find.byKey(const ValueKey('checkout-order-column')),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('checkout-payment-column')),
            findsOneWidget,
          );
        } else {
          expect(
            find.byKey(const ValueKey('checkout-order-column')),
            findsNothing,
          );
        }
        router.push('/sell/customer/new');
        await tester.pumpAndSettle();
        expect(find.byType(SellCustomerScreen), findsOneWidget);
        await capture('new-customer');
        final pinnedActions = tester.getRect(find.byType(MkFormActions));
        await tester.ensureVisible(find.byType(MkTextField).last);
        await tester.pumpAndSettle();
        expect(tester.getRect(find.byType(MkFormActions)), pinnedActions);
        await capture('new-customer-lower');
        final formActions = find.descendant(
          of: find.byType(SellCustomerScreen),
          matching: find.byType(MkButton),
        );
        expect(formActions, findsNWidgets(2));
        if (sample.$2 == 1) {
          for (final option in [formActions.first, formActions.last]) {
            final surface = find
                .descendant(of: option, matching: find.byType(Material))
                .last;
            expect(tester.getSize(surface).height, referenceButtonHeight);
          }
        }

        expect(
          tester.getSize(formActions.first),
          tester.getSize(formActions.last),
        );
        router.pop();
        await tester.pumpAndSettle();
        expect(find.byType(SellCheckoutScreen), findsOneWidget);
        expect(f.posts, isEmpty);
        c.payment(paid: '1500');
        await c.submit();
        await tester.pumpAndSettle();
        expect(find.byType(MkFormActions), findsOneWidget);
        final completionActions = find.descendant(
          of: find.byType(MkFormActions),
          matching: find.byType(MkButton),
        );
        expect(completionActions, findsNWidgets(2));
        expect(
          tester.getRect(completionActions.first).right,
          lessThan(tester.getRect(completionActions.last).left),
        );
        // Actions belong to the pinned footer, outside the receipt scroll area.
        expect(
          find.ancestor(
            of: find.byType(MkFormActions),
            matching: find.byType(MkPageBody),
          ),
          findsNothing,
        );
        await capture('completion');
      },
    );
  }
}
