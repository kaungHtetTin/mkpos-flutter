import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'shop_menu_test.dart' show capture;
import 'ui_fonts.dart';
import 'workspace_navigation_test.dart' as h;

void main() {
  useUiFonts();
  testWidgets('Pinned drawer keeps the account and sign out on separate rows', (
    tester,
  ) async {
    final app = h.Harness();
    app.account['user']['name'] = 'Kaung Htet Tin';
    await app.launch(
      tester,
      width: 1024,
      height: 768,
      initialPath: '/customers',
    );
    final name = find.text('Kaung Htet Tin');
    final logout = find.text('Sign out');
    expect(find.text('KH'), findsOneWidget);
    expect(
      tester.getBottomLeft(name).dy,
      lessThan(tester.getTopLeft(logout).dy),
    );
    expect(tester.widget<Text>(logout).maxLines, 1);
    await capture(tester, 'drawer-pinned');
  });
  testWidgets('Drawer preserves the whole shop logo on a narrow phone', (
    tester,
  ) async {
    final app = h.Harness();
    app.metadata['business'] = {
      'logo_data_url': 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAIAAAABCAIAAAB7QOjdAAAAC0lEQVR4nGNgAAMAAAcAAbKGrPQAAAAASUVORK5CYII=',
    };
    await app.launch(tester, width: 320);
    await h.openDrawer(tester);
    final logo = find.descendant(
      of: find.byType(Drawer),
      matching: find.byWidgetPredicate(
        (w) => w is Image && w.image is MemoryImage,
      ),
    );
    expect(tester.widget<Image>(logo).fit, BoxFit.contain);
    expect(find.text('Sign out').hitTestable(), findsOneWidget);
  });
  for (final dark in [false, true]) {
    testWidgets('Drawer brand and business remain readable in dark=$dark', (
      tester,
    ) async {
      final app = h.Harness(language: dark ? 'my' : 'en');
      await app.launch(tester, width: 360, dark: dark);
      await h.openDrawer(tester);
      final title = find.text('MKPOS Plus', findRichText: true);
      final shop = find.descendant(
        of: find.byType(Drawer),
        matching: find.text('Evergreen Market'),
      );
      expect(title, findsOneWidget);
      expect(shop, findsOneWidget);
      expect(
        tester.getBottomLeft(title).dy,
        lessThanOrEqualTo(tester.getTopLeft(shop).dy),
      );
      await capture(tester, dark ? 'drawer-plus-dark' : 'drawer-plus');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(h.route(tester), '/sell');
    });
  }
}
