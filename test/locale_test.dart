import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mkpos_mobile/core/l10n/language_store.dart';
import 'package:mkpos_mobile/core/l10n/mk_locale.dart';
import 'package:mkpos_mobile/features/auth/auth_controller.dart';

import 'workspace_navigation_test.dart' as h;
import 'shop_menu_test.dart' show capture;
import 'ui_fonts.dart';
import 'inventory_test.dart' show InventoryFixture;
import 'assistant_test.dart' as ai;

class _Store implements LanguageStore {
  String? code;
  @override
  Future<String?> read() async => code;
  @override
  Future<void> write(String value) async {
    code = value;
  }
}

void main() {
  useUiFonts();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test(
    'Language preference survives a new session and ignores unsupported codes',
    () async {
      final store = _Store();
      final auth = AuthController(h.Harness().api, languageStore: store);
      auth.setLanguage('my');
      auth.setLanguage('xx');
      await Future<void>.delayed(Duration.zero);
      expect(store.code, 'my');
      auth.dispose();
      final restored = AuthController(h.Harness().api, languageStore: store);
      await restored.restore();
      expect(restored.myanmar, isTrue);
      restored.toggleLanguage();
      await Future<void>.delayed(Duration.zero);
      expect(store.code, 'en');
      restored.dispose();
    },
  );
  testWidgets('Switching language keeps the product search and route', (
    t,
  ) async {
    final app = h.Harness();
    await app.launch(t, initialPath: '/products');
    await t.enterText(find.byType(EditableText).first, 'Save');
    await t.pumpAndSettle();
    await h.openDrawer(t);
    await t.tap(find.text('မြန်မာ'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(h.route(t), '/products');
    expect(find.byTooltip(myanmarText('MKPOS AI assistant')), findsOneWidget);
    expect(find.text('Save'), findsOneWidget);
    expect(find.text(myanmarText('Products')), findsWidgets);
  });
  testWidgets(
    'Product names and SKU are literal in the list and action sheet',
    (t) async {
      final fixture = InventoryFixture(count: 1);
      fixture.harness.metadata['language'] = 'my';
      fixture.rows.first.addAll({'name': 'Save', 'sku': 'Cancel'});
      await fixture.harness.launch(t, initialPath: '/products', width: 360);
      expect(find.text('Save'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      await t.tap(find.byTooltip(myanmarText('Actions for Save')));
      await t.pumpAndSettle();
      expect(find.text('Save'), findsWidgets);
      expect(find.text(myanmarText('Edit product')), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(h.route(t), '/products');
      expect(find.text('Save'), findsOneWidget);
    },
  );
  test('Native and mobile messages preserve arguments and unknown strings', () {
    expect(myanmarText('7 products'), contains('7'));
    expect(myanmarText('7 products'), isNot(contains('products')));
    expect(myanmarText('Actions for Tea'), contains('Tea'));
    expect(myanmarText('24 Dec 2026'), contains('ဒီဇင်ဘာ'));
    expect(myanmarText('Unlisted product'), 'Unlisted product');
    expect(myanmarText('Enter a title.'), isNot('Enter a title.'));
  });
  testWidgets(
    'Myanmar custom range picker and filter reset keep the expense route',
    (t) async {
      final app = h.Harness(language: 'my');
      await app.launch(t, initialPath: '/expenses', width: 360);
      await t.tap(find.byTooltip(myanmarText('Filter expenses')));
      await t.pumpAndSettle();
      expect(find.text(myanmarText('Apply')), findsOneWidget);
      await t.tap(find.text(myanmarText('Custom range')));
      await t.pumpAndSettle();
      expect(find.byType(DateRangePickerDialog), findsOneWidget);
      final picker = t.element(find.byType(DateRangePickerDialog));
      expect(Localizations.localeOf(picker).languageCode, 'my');
      await capture(t, 'locale-date-picker');
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      await t.tap(find.text(myanmarText('Reset')));
      await t.pumpAndSettle();
      expect(find.text(myanmarText('Apply')), findsNothing);
      expect(h.route(t), '/expenses');
    },
  );
  for (final route in [
    'products',
    'sell',
    'purchases',
    'sales',
    'customers',
    'suppliers',
    'expenses',
    'transactions',
    'reports',
    'reports/product-sales',
    'access',
    'billing',
    'settings',
    'shop',
    'shop/orders',
    'shop/storefront',
    'shop/sales-ai',
    'sell/offline-sales',
    'assistant',
    'products/new',
    'purchases/new',
    'customers/new',
    'suppliers/new',
    'expenses/new',
    'settings/language',
    'settings/printer',
    'settings/prices',
    'settings/prices/new',
    'settings/receipt',
    'settings/barcode',
    'settings/security',
    'settings/data',
    'settings/payments',
    'settings/timezone',
    'settings/about',
    'access/roles/new',
    'access/staff/new',
    'sell/customer/new',
    'shop/delivery',
    'shop/customers',
    'shop/promotions',
    'shop/catalog',
    'shop/reviews',
  ]) {
    testWidgets('Myanmar localization on /$route', (t) async {
      final app = route == 'assistant'
          ? ai.Fixture(language: 'my').app
          : h.Harness(
              language: 'my',
              sellHandler: route == 'access/roles/new'
                  ? (request) async => h.response({
                      'items': [],
                      'modules': [
                        {'id': 'products', 'label': 'Products'},
                        {'id': 'sales', 'label': 'Sales'},
                      ],
                    })
                  : null,
            );
      await app.launch(t, initialPath: '/$route', width: 360);
      final context = t.element(find.byType(Scaffold).first);
      expect(Localizations.localeOf(context).languageCode, 'my');
      expect(
        MaterialLocalizations.of(context).cancelButtonLabel,
        isNot('Cancel'),
      );
      expect(h.route(t), '/$route');
      if (route == 'access/roles/new') {
        expect(find.text(myanmarText('Create')), findsWidgets);
        expect(
          find.byKey(const ValueKey('permission-products.create')),
          findsOneWidget,
        );
      }
      final untranslated = t
          .widgetList<Text>(find.byType(Text))
          .map((e) => e.data)
          .whereType<String>()
          .where(
            (s) =>
                RegExp('[A-Za-z]{3}').hasMatch(s) &&
                !RegExp('[\u1000-\u109f]').hasMatch(s),
          )
          .toSet();
      // Only fixture data, declared technical identifiers, and the language's own name stay in Latin script.
      expect(
        untranslated.difference({
          'Evergreen Market',
          'MKPOS Plus',
          'SKU',
          '0 MMK',
          'Retail',
          'Wholesale',
          'Credit',
          'English',
        }),
        isEmpty,
      );
      await capture(t, 'locale-${route.replaceAll('/', '-')}');
    });
  }
}
