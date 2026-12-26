import 'package:image/image.dart' as img;
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/workspace/subscription_banner.dart';
import 'package:file_picker/file_picker.dart';

import 'dart:typed_data';

import 'ui_fonts.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'workspace_navigation_test.dart' as h;
import 'purchase_test.dart' show tap, button;

final class _Proof extends PlatformFile {
  final Uint8List data = img.encodePng(img.Image(width: 8, height: 8));
  @override
  String get name => 'receipt.png';
  @override
  Uri get uri => Uri.file('/tmp/receipt.png');
  @override
  Never get xFile => throw UnimplementedError();
  @override
  int lengthSync() => data.length;
  @override
  Future<int?> length() async => data.length;
  @override
  Future<Uint8List> readAsBytes() async => data;
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(data);
}

class _CsvPicker extends FilePickerPlatform {
  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => _Proof();
  String output = '';
  Uri? destination;
  int calls = 0;
  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    expect(fileName, endsWith('.csv'));
    expect(mimeType, 'text/csv');
    output = utf8.decode(bytes);
    calls++;
    return destination;
  }
}

void main() {
  useUiFonts();
  Future<void> capture(WidgetTester t, String name) async {
    if (Platform.environment['MKPOS_UI_SCREENSHOTS'] != '1') return;
    final boundary = t.renderObject<RenderRepaintBoundary>(
      find.byKey(const ValueKey('ui-audit-root')),
    );
    await t.runAsync(() async {
      final image = await boundary.toImage();
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('../artifacts/flutter-device-setup/ui-review/admin-$name.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
      image.dispose();
    });
  }

  const plan = {
    'id': 5,
    'name': 'Standard - 1 Month',
    'description': 'All core features',
    'duration_days': 30,
    'price': 30000,
    'currency': 'MMK',
    'features': ['Sales reports'],
  };
  const method = {
    'id': 2,
    'bank': 'AYA Bank',
    'account_no': '0123456789',
    'account_name': 'MKPOS Co., Ltd.',
  };
  const pending = {
    'subscription_plan_id': 5,
    'plan_name': 'Standard - 1 Month',
    'payment_bank': 'AYA Bank',
    'payment_account_no': '0123456789',
    'payment_account_name': 'MKPOS Co., Ltd.',
    'payment_screenshot_uploaded': true,
    'price': 30000,
    'message': 'Transfer reference: PAY123\nProof attached',
    'created_at': '2026-01-12',
  };
  const account = {
    'id': 9,
    'name': 'Mia Clark',
    'is_active': true,
    'email': 'mia@example.com',
    'access_role_id': 3,
    'access_role': {'name': 'Cashier'},
  };
  const role = {
    'id': 3,
    'name': 'Cashier',
    'permissions': ['sales.create', 'products.lookup'],
    'staff_count': 1,
  };
  final writes = <Map>[];
  late _CsvPicker picker;
  h.Harness fixture({
    bool waiting = false,
    bool expired = false,
    bool legacy = false,
    bool rejectActions = false,
    bool wrongGrants = false,
  }) {
    final currentRole = {
      ...role,
      if (legacy) 'permissions': ['sell'],
    };
    writes.clear();
    final old = FilePickerPlatform.instance;
    picker = _CsvPicker();
    FilePickerPlatform.instance = picker;
    addTearDown(() => FilePickerPlatform.instance = old);
    Map status() => {
      'is_valid': !expired,
      'subscription': {
        'plan_name': 'Standard',
        'ends_at': '2026-12-31',
        'subscription_plan_id': 5,
      },
      'days_remaining': 12,
      if (waiting) 'pending_request': pending,
    };
    return h.Harness(
      valid: !expired,
      sellHandler: (r) async {
        final p = r.url.path;
        if (p.endsWith('/subscription/requests')) {
          writes.add({
            'method': r.method,
            'body': latin1.decode(r.bodyBytes),
            'type': r.headers['content-type'],
          });
          waiting = true;
          return h.response({'request_id': 43, 'subscription': status()}, 201);
        }
        if (r.method != 'GET') {
          writes.add({
            'path': p,
            'method': r.method,
            ...jsonDecode(r.body) as Map,
          });
          if (rejectActions) {
            return h.response({
              'message': 'The selected permissions.0 is invalid.',
              'errors': {
                'permissions.0': ['Invalid permission.'],
              },
            }, 422);
          }
          return h.response({
            'ok': true,
            'id': 3,
            if (writes.last.containsKey('permissions'))
              'permissions': wrongGrants
                  ? ['products']
                  : writes.last['permissions'],
          });
        }
        if (p.endsWith('/subscription')) {
          return h.response(status());
        }
        if (p.endsWith('/subscription/plans')) {
          return h.response({
            'items': [plan],
          });
        }
        if (p.endsWith('/subscription/payment-methods')) {
          return h.response({
            'items': [method],
          });
        }
        if (p.endsWith('/subscription/billing-history')) {
          return h.response({
            'items': [
              {
                'id': 7,
                'type': 'renewal',
                'amount': 30000,
                'currency': 'MMK',
                'duration_days': 30,
                'paid_at': '2026-11-30',
                'plan_name': plan['name'],
              },
            ],
            'total': 1,
          });
        }
        if (p.endsWith('/roles/3')) {
          return h.response(currentRole);
        }
        if (p.endsWith('/staff/9')) {
          return h.response(account);
        }
        if (p.endsWith('/roles')) {
          return h.response({
            'items': [currentRole],
            'total': 1,
            'modules': [
              {'id': 'sell', 'label': 'Sell'},
              {'id': 'products', 'label': 'Products'},
              {'id': 'purchases', 'label': 'Purchases'},
            ],
            if (!legacy)
              'permission_catalog': [
                for (final resource in const {
                  'products': [
                    'Products',
                    'view',
                    'create',
                    'update',
                    'delete',
                    'adjust_stock',
                    'import',
                    'lookup',
                  ],
                  'sales': [
                    'Sales',
                    'view',
                    'create',
                    'update',
                    'delete',
                    'receipt',
                  ],
                  'customers': [
                    'Customers',
                    'view',
                    'create',
                    'update',
                    'delete',
                    'lookup',
                  ],
                  'price_types': [
                    'Price types',
                    'view',
                    'create',
                    'update',
                    'delete',
                  ],
                  'reports': ['Reports', 'view', 'export'],
                }.entries)
                  for (final action in resource.value.skip(1))
                    {
                      'resource': resource.key,
                      'resource_label': resource.value.first,
                      'id': '${resource.key}.$action',
                      'label': '${resource.value.first} - $action',
                      'action_label':
                          const {
                            'update': 'Edit',
                            'lookup': 'Selection lookup',
                            'adjust_stock': 'Adjust stock',
                            'receipt': 'Print receipt',
                          }[action] ??
                          '${action[0].toUpperCase()}${action.substring(1)}',
                    },
              ],
          });
        }
        if (p.endsWith('/staff')) {
          return h.response({
            'items': [account],
            'total': 1,
          });
        }
        return h.response({'items': [], 'total': 0});
      },
    );
  }

  Finder permission(String id) => find.byKey(ValueKey('permission-$id'));
  testWidgets(
    'Module-only response shows separate desktop actions and posts only View',
    (t) async {
      await fixture(legacy: true).launch(t, width: 360);
      await h.drawerTo(t, 'access');
      await tap(t, find.byTooltip('New role'));
      for (final action in ['view', 'create', 'update', 'delete']) {
        expect(permission('products.$action'), findsOneWidget);
        expect(permission('purchases.$action'), findsOneWidget);
      }
      expect(permission('products'), findsNothing);
      await t.enterText(find.byKey(const ValueKey('access-name')), 'Reader');
      await tap(t, permission('products.view'));
      await capture(t, 'role-legacy');
      await button(t, 'Create role');
      expect(writes.single['permissions'], ['products.view']);
      expect(h.route(t), '/access');
    },
  );

  testWidgets(
    'Edit expands Sell and keeps the precise grants on a legacy rejection',
    (t) async {
      await fixture(legacy: true, rejectActions: true).launch(t);
      await h.drawerTo(t, 'access');
      await tap(t, find.byTooltip('Actions for role Cashier'));
      await tap(t, find.text('Edit'));
      bool? checked(String id) => t.widget<Checkbox>(permission(id)).value;
      expect(checked('sales.create'), isTrue);
      expect(checked('products.lookup'), isTrue);
      expect(checked('products.view'), isFalse);
      await tap(t, permission('products.update'));
      await button(t, 'Save changes');
      expect(
        writes.single['permissions'],
        unorderedEquals([
          'products.lookup',
          'customers.lookup',
          'sales.create',
          'sales.receipt',
          'customers.create',
          'price_types.view',
          'products.view',
          'products.update',
        ]),
      );
      expect(
        find.textContaining('server rejected individual permissions'),
        findsOneWidget,
      );
      expect(checked('products.update'), isTrue);
      expect(checked('products.delete'), isFalse);
      await button(t, 'Cancel');
      expect(h.route(t), '/access');
    },
  );

  testWidgets('A broader server response never confirms a scoped save', (
    t,
  ) async {
    await fixture(wrongGrants: true).launch(t);
    await h.drawerTo(t, 'access');
    await tap(t, find.byTooltip('New role'));
    await t.enterText(find.byKey(const ValueKey('access-name')), 'Reader');
    await tap(t, permission('products.view'));
    await button(t, 'Create role');
    expect(find.textContaining('Save unconfirmed'), findsOneWidget);
    expect(writes.single['permissions'], ['products.view']);
  });

  testWidgets(
    'Desktop role scope, mixed checks, selection dependencies and exact grants',
    (t) async {
      await fixture().launch(t, width: 360);
      await h.drawerTo(t, 'access');
      await tap(t, find.byTooltip('New role'));
      expect(permission('purchases.view'), findsNothing);
      bool? checked(String id) => t.widget<Checkbox>(permission(id)).value;
      bool canSave() =>
          t
              .widget<MkButton>(find.widgetWithText(MkButton, 'Create role'))
              .onPressed !=
          null;
      final name = find.byKey(const ValueKey('access-name'));
      expect(canSave(), isFalse);
      await t.enterText(name, 'A' * 105);
      await t.pumpAndSettle();
      expect(t.widget<MkTextField>(name).controller!.text.length, 100);
      expect(canSave(), isFalse);
      await t.enterText(name, 'Store lead');
      await tap(t, permission('products.update'));
      expect(checked('products.view'), isTrue);
      expect(checked('products.all'), isNull);
      await capture(t, 'role-mixed');
      expect(canSave(), isTrue);
      await tap(t, permission('products.all'));
      expect(checked('products.all'), isTrue);
      expect(checked('products.adjust_stock'), isTrue);
      expect(checked('sales.all'), isFalse);
      await tap(t, permission('products.all'));
      expect(canSave(), isFalse);
      await tap(t, find.text('Manager'));
      expect(checked('sales.all'), isTrue);
      expect(checked('reports.export'), isTrue);
      await tap(t, permission('sales.view'));
      expect(checked('sales.create'), isTrue);
      expect(checked('sales.receipt'), isTrue);
      expect(checked('sales.delete'), isFalse);
      await tap(t, find.text('Cashier'));
      expect(checked('products.all'), isNull);
      expect(checked('customers.view'), isFalse);
      await tap(t, permission('reports.export'));
      expect(checked('reports.view'), isTrue);
      await button(t, 'Create role');
      expect(writes.single['name'], 'Store lead');
      expect(
        writes.single['permissions'],
        unorderedEquals([
          'products.lookup',
          'customers.lookup',
          'sales.create',
          'sales.receipt',
          'customers.create',
          'price_types.view',
          'reports.view',
          'reports.export',
        ]),
      );
    },
  );
  testWidgets('Permission changes at large text are discarded on Back', (
    t,
  ) async {
    final app = fixture();
    await app.launch(t, width: 320, scale: 2);
    await h.drawerTo(t, 'access');
    await tap(t, find.byTooltip('New role'));
    final requests = app.businessRequests.length;
    await tap(t, permission('products.delete'));
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(h.route(t), '/access');
    expect(app.businessRequests, hasLength(requests));
    expect(writes, isEmpty);
  });
  testWidgets('Owner manages role actions, presets, export and staff drafts', (
    t,
  ) async {
    await fixture().launch(t, width: 360);
    await h.drawerTo(t, 'access');
    await capture(t, 'roles');
    final you = t.getCenter(find.widgetWithText(MkBadge, 'You'));
    final protected = t.getCenter(find.widgetWithText(MkBadge, 'Protected'));
    expect(
      you.dy,
      greaterThan(t.getBottomLeft(find.text('Full access to all features')).dy),
    );
    expect(protected.dy, you.dy);
    expect(protected.dx, greaterThan(you.dx));
    await tap(t, find.byTooltip('Export staff CSV'));
    expect(picker.output, contains('mia@example.com'));
    await tap(t, find.byTooltip('New role'));
    await capture(t, 'role');
    await button(t, 'Create role');
    expect(writes, isEmpty);
    await tap(t, find.text('Cashier'));
    await button(t, 'Create role');
    expect(writes.single['permissions'], contains('sales.receipt'));
    expect(writes.single['permissions'], isNot(contains('products.update')));
    expect(h.route(t), '/access');
    await tap(t, find.text('Staff'));
    await capture(t, 'staff');
    final ownerStatus = t.getCenter(find.text('Active').first);
    expect(
      ownerStatus.dy,
      greaterThan(t.getBottomLeft(find.text('test@example.com')).dy),
    );
    var previous = ownerStatus;
    for (final label in ['You', 'Owner', 'Protected']) {
      final center = t.getCenter(find.widgetWithText(MkBadge, label));
      expect(center.dy, ownerStatus.dy);
      expect(center.dx, greaterThan(previous.dx));
      previous = center;
    }
    final staffStatus = t.getCenter(find.text('Active').last);
    expect(
      staffStatus.dy,
      greaterThan(t.getBottomLeft(find.text('mia@example.com')).dy),
    );
    expect(t.getCenter(find.text('Cashier')).dy, staffStatus.dy);
    await tap(t, find.byTooltip('New staff'));
    await capture(t, 'new-staff');
    await button(t, 'Create staff');
    expect(writes, hasLength(1));
    await tap(t, find.byTooltip('Back'));
    expect(find.text('Mia Clark'), findsOneWidget);
    await tap(t, find.byTooltip('Actions for staff Mia Clark'));
    await tap(t, find.text('Edit'));
    await t.enterText(find.byKey(const ValueKey('access-name')), 'Mia draft');
    await button(t, 'Set a new password');
    await capture(t, 'password');
    await button(t, 'Cancel');
    expect(find.text('Mia draft'), findsOneWidget);
    await button(t, 'Save changes');
    expect(writes.last['name'], 'Mia draft');
    expect(writes.last.containsKey('password'), isFalse);
    expect(find.text('Mia Clark'), findsOneWidget);
  });
  testWidgets(
    'Role changes require view and assigned roles cannot be removed',
    (t) async {
      await fixture().launch(t);
      await h.drawerTo(t, 'access');
      await tap(t, find.byTooltip('Actions for role Cashier'));
      await tap(t, find.text('Delete'));
      expect(writes, isEmpty);
      await tap(t, find.byTooltip('Actions for role Cashier'));
      await tap(t, find.text('Edit'));
      await tap(t, permission('products.update'));
      await button(t, 'Save changes');
      expect(
        writes.single['permissions'],
        containsAll(['products.view', 'products.update']),
      );
    },
  );
  testWidgets(
    'Compact reminder opens Billing and Back retains Access without a new read',
    (t) async {
      final app = fixture();
      app.account['subscription'] = {
        'is_valid': true,
        'access_type': 'paid',
        'days_remaining': 7,
      };
      await app.launch(t, width: 360);
      final banner = find.byKey(const ValueKey('subscription-banner'));
      expect(banner, findsNothing);
      await h.drawerTo(t, 'access');
      expect(find.text('Plan · 7 days left'), findsOneWidget);
      expect(t.getSize(banner).height, lessThanOrEqualTo(40));
      await capture(t, 'renewal');
      final source = t.element(find.text('Cashier').first);
      int reads() => app.businessRequests
          .where((r) => r.url.path.endsWith('/roles'))
          .length;
      final before = reads();
      for (final device in [true, false]) {
        await tap(t, find.text('Plan details'));
        expect(h.route(t), '/billing');
        expect(banner, findsNothing);
        if (device) {
          await t.binding.handlePopRoute();
          await t.pumpAndSettle();
        } else {
          await tap(t, find.byTooltip('Back to workspace'));
        }
        expect(h.route(t), '/access');
        expect(t.element(find.text('Cashier').first), same(source));
        expect(reads(), before);
      }
      expect(writes, isEmpty);
    },
  );
  testWidgets('Trial reminder fits a narrow Myanmar workspace', (t) async {
    final app = fixture();
    app.metadata['language'] = 'my';
    app.account['subscription'] = {
      'is_valid': true,
      'access_type': 'trial',
      'days_remaining': 3,
    };
    await app.launch(
      t,
      width: 320,
      initialPath: '/access',
      scale: 1.3,
      dark: true,
    );
    expect(find.byKey(const ValueKey('subscription-banner')), findsOneWidget);
    await capture(t, 'trial');
    expect(t.takeException(), isNull);
  });
  testWidgets('Subscription thresholds, urgency and staff read-only notice', (
    t,
  ) async {
    final banner = find.byKey(const ValueKey('subscription-banner'));
    for (final (type, days, expected) in [
      ('trial', 15, null),
      ('trial', 14, MkTone.warning),
      ('trial', 3, MkTone.danger),
      ('paid', 8, null),
      ('paid', 7, MkTone.warning),
      ('paid', 4, MkTone.warning),
      ('paid', 1, MkTone.danger),
      ('paid', 0, MkTone.danger),
    ]) {
      await t.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SubscriptionBanner(
              myanmar: false,
              subscription: {
                'access_type': type,
                'is_valid': days > 0,
                'days_remaining': days,
                if (days == 0) 'reason': 'expired',
              },
            ),
          ),
        ),
      );
      if (expected == null) {
        expect(banner, findsNothing);
        continue;
      }
      final context = t.element(banner);
      expect(
        t.widget<Material>(banner).color,
        MkTokens.of(context).tone(context, expected).background,
      );
      expect(find.text('Plan details'), findsNothing);
      expect(find.text('View plans'), findsNothing);
      if (days == 0) {
        expect(find.text('Plan expired'), findsOneWidget);
      }
    }
  });
  testWidgets('Billing owner recovery, history, CSV, validation and Back', (
    t,
  ) async {
    await fixture(expired: true).launch(t, width: 360);
    await h.drawerTo(t, 'billing');
    await capture(t, 'billing');
    await tap(t, find.text('Latest payment'));
    expect(find.text('BILL-00007'), findsOneWidget);
    await tap(t, find.byTooltip('Close panel'));
    await tap(t, find.byTooltip('Export CSV'));
    expect(picker.output, contains('Renewal'));
    await button(t, 'Request payment');
    await capture(t, 'request');
    await button(t, 'Submit request');
    expect(find.text('Attach your payment screenshot.'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(h.route(t), '/billing');
    expect(writes, isEmpty);
  });
  testWidgets(
    'Pending plan shows existing proof and blocks duplicate submission',
    (t) async {
      await fixture(waiting: true).launch(t, width: 360);
      await h.drawerTo(t, 'billing');
      await button(t, 'View pending request');
      await capture(t, 'pending');
      expect(find.text('PAY123'), findsOneWidget);
      expect(find.text('Submit request'), findsNothing);
      await button(t, 'Done');
      expect(h.route(t), '/billing');
    },
  );
  testWidgets(
    'Owner payment proof sends one multipart request and enters pending state',
    (t) async {
      await fixture().launch(t);
      await h.drawerTo(t, 'billing');
      await button(t, 'Request payment');
      await t.enterText(find.byType(TextField).first, 'ABC123');
      await button(t, 'Upload image');
      await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 150)),
      );
      await t.pumpAndSettle();
      expect(find.text('receipt.png'), findsOneWidget);
      await button(t, 'Submit request');
      expect(writes.single['type'], contains('multipart/form-data'));
      expect(writes.single['body'], contains('name="payment_screenshot"'));
      expect(writes.single['body'], contains('Transfer reference: ABC123'));
      expect(find.text('Payment request submitted'), findsOneWidget);
      await button(t, 'Done');
      expect(find.text('Payment request pending'), findsOneWidget);
    },
  );
  testWidgets('Billing and staff layouts fit large text', (t) async {
    await fixture().launch(t, width: 320, height: 580, scale: 2);
    await h.drawerTo(t, 'billing');
    await button(t, 'Request payment');
    await button(t, 'Cancel');
    await h.drawerTo(t, 'access');
    await tap(t, find.text('Staff'));
    await tap(t, find.byTooltip('New staff'));
    await button(t, 'Cancel');
  });

  testWidgets('Create inactive staff, reset password and confirm deletion', (
    t,
  ) async {
    await fixture().launch(t, width: 360);
    await h.drawerTo(t, 'access');
    await tap(t, find.text('Staff'));
    await tap(t, find.byTooltip('New staff'));
    await t.enterText(find.byKey(const ValueKey('access-name')), 'Nora');
    await t.enterText(
      find.byKey(const ValueKey('access-email')),
      'NORA@example.com',
    );
    await button(t, 'Select a role');
    await tap(t, find.text('Cashier').last);
    await tap(t, find.byType(Switch));
    Future<void> passwords() async {
      final fields = find.descendant(
        of: find.byType(MkPasswordField),
        matching: find.byType(EditableText),
      );
      await t.enterText(fields.first, 'fixture-password');
      await t.enterText(fields.last, 'fixture-password');
    }

    await passwords();
    await button(t, 'Create staff');
    expect(writes.single['is_active'], false);
    expect(writes.single['access_role_id'], 3);
    expect(writes.single['email'], 'nora@example.com');
    await tap(t, find.byTooltip('Actions for staff Mia Clark'));
    await tap(t, find.text('Reset password'));
    await passwords();
    await button(t, 'Reset password');
    expect(writes.last['path'], endsWith('/staff/9/password'));
    await tap(t, find.byTooltip('Actions for staff Mia Clark'));
    await tap(t, find.text('Delete'));
    expect(writes, hasLength(2));
    await button(t, 'Delete staff account');
    expect(writes.last['method'], 'DELETE');
  });
  testWidgets(
    'Staff cannot fetch owner billing data even on a recovery route',
    (t) async {
      final app = h.Harness(role: 'staff', permissions: ['sell', 'billing']);
      await app.launch(t);
      await h.drawerTo(t, 'billing');
      expect(find.textContaining('Only the shop owner'), findsOneWidget);
      expect(
        app.businessRequests.where((r) => r.url.path.contains('/subscription')),
        isEmpty,
      );
      expect(find.byTooltip('Export CSV'), findsNothing);
    },
  );
}
