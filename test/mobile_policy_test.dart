import 'package:mkpos_mobile/features/legal_link.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/features/workspace/workspace_modules.dart';
import 'package:mkpos_mobile/features/shop/shop_section.dart';

import 'purchase_test.dart' show tap, button;
import 'workspace_navigation_test.dart' as h;
import 'ui_fonts.dart';

void main() {
  useUiFonts();
  test('Only public MKPOS policy documents open inside the app', () {
    for (final page in LegalPage.values) {
      expect(isPolicyDocument(page.uri), isTrue);
    }
    expect(
      isPolicyDocument(LegalPage.privacy.uri.replace(fragment: 'part-2')),
      isTrue,
    );
    expect(
      isPolicyDocument(LegalPage.privacy.uri.replace(scheme: 'http')),
      isFalse,
    );
    expect(
      isPolicyDocument(LegalPage.privacy.uri.replace(host: 'example.org')),
      isFalse,
    );
    expect(
      isPolicyDocument(LegalPage.privacy.uri.resolve('../app/index.html')),
      isFalse,
    );
  });
  test(
    'Owner renewal route is available while AI payment routes stay disabled',
    () {
      expect(WorkspaceModules.fromPath('/billing/request/5')?.id, 'billing');
      expect(
        WorkspaceModules.fromPath(
          '/assistant/billing-requests/11111111-2222-3333-4444-555555555555',
        ),
        isNull,
      );
      expect(ShopSection.fromPath('/shop/sales-ai/topups/new'), isNull);
      expect(
        ShopSection.fromPath('/shop/sales-ai/topups/3'),
        ShopSection.salesAi,
      );
    },
  );
  testWidgets(
    'Privacy opens from the drawer and account deletion requires confirmation',
    (t) async {
      final app = h.Harness(
        sellHandler: (r) async {
          if (r.url.path.endsWith('/auth/deletion-request')) {
            return h.response({'id': 51});
          }
          if (r.url.path.endsWith('/categories')) {
            return h.response([]);
          }
          return h.response({'items': [], 'total': 0});
        },
      );
      await app.launch(t);
      await h.openDrawer(t);
      await tap(t, find.byKey(const ValueKey('drawer-privacy')));
      expect(find.text('Privacy Policy'), findsOneWidget);
      await tap(t, find.byTooltip('Account deletion'));
      await button(t, 'Delete account');
      expect(find.byKey(const ValueKey('delete-password')), findsOneWidget);
      await tap(t, find.byTooltip('Back'));
      expect(find.text('Account deletion'), findsOneWidget);
      await button(t, 'Request account deletion');
      await button(t, 'Cancel');
      expect(app.businessRequests.where((r) => r.method == 'POST'), isEmpty);
      await button(t, 'Request account deletion');
      await button(t, 'Send request');
      expect(
        app.businessRequests.where(
          (r) =>
              r.method == 'POST' &&
              r.url.path.endsWith('/auth/deletion-request'),
        ),
        hasLength(1),
      );
      expect(find.textContaining('Deletion request received'), findsWidgets);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.text('Privacy Policy'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byKey(const ValueKey('drawer-privacy')), findsOneWidget);
      expect(h.route(t), '/sell');
    },
  );
}
