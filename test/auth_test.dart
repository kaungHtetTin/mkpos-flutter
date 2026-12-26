import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mkpos_mobile/app.dart';
import 'package:mkpos_mobile/core/config/app_config.dart';
import 'package:mkpos_mobile/core/network/api_client.dart';
import 'package:mkpos_mobile/core/storage/token_store.dart';
import 'package:mkpos_mobile/core/ui/mk_ui.dart';
import 'package:mkpos_mobile/features/auth/auth_controller.dart';
import 'package:mkpos_mobile/features/auth/auth_screen.dart';
import 'package:mkpos_mobile/features/auth/account_screen.dart';
import 'package:mkpos_mobile/features/workspace/workspace_shell.dart';

Map<String, dynamic> account({bool token = true}) => {
  'user': {
    'id': 7,
    'name': 'Test Owner',
    'email': 'owner@example.com',
    'role': 'owner',
  },
  'business': {'id': 9, 'name': 'Test Shop', 'currency': 'MMK'},
  'permissions': ['sell', 'products'],
  'action_permissions': {
    'products': ['read'],
  },
  'role_name': 'Owner',
  'subscription': {'status': 'trial'},
  if (token) 'access_token': 'fixture-token',
  if (token) 'token_type': 'Bearer',
};
http.Response jsonResponse(Object data, [int status = 200]) => http.Response(
  jsonEncode(data),
  status,
  headers: {'content-type': 'application/json'},
);
ApiClient mockApi(
  Future<http.Response> Function(http.Request) handler, {
  TokenStore? tokens,
}) {
  final api = ApiClient(
    config: AppConfig(),
    tokens: tokens ?? MemoryTokenStore(),
    client: MockClient(
      (request) => request.url.path.endsWith('/app-config')
          ? Future.value(
              jsonResponse({
                'permissions': ['sell', 'products'],
                'language': 'en',
              }),
            )
          : request.url.path.endsWith('/business-setup')
          ? Future.value(
              jsonResponse({
                'basics': {
                  'name': 'Demo',
                  'timezone': 'Asia/Yangon',
                  'currency': 'Ks',
                },
                'payment_methods': ['Cash'],
                'progress': null,
              }),
            )
          : request.url.path.endsWith('/settings')
          ? Future.value(jsonResponse({}))
          : request.url.path.endsWith('/categories')
          ? Future.value(jsonResponse([]))
          : request.url.path.endsWith('/products')
          ? Future.value(jsonResponse({'items': [], 'total': 0}))
          : handler(request),
    ),
    platform: 'android',
  );
  addTearDown(api.close);
  return api;
}

Future<AuthController> controller(ApiClient api) async {
  final auth = AuthController(api);
  addTearDown(auth.dispose);
  await auth.restore();
  return auth;
}

Future<void> tapButton(WidgetTester tester, String label) async {
  final matches = find.widgetWithText(MkButton, label);
  if (matches.evaluate().isEmpty && label == 'Back to login') {
    await tester.tap(find.byTooltip('Back to login'));
    await tester.pumpAndSettle();
    return;
  }
  final button = matches.last;
  await tester.ensureVisible(button);
  await tester.tap(button);
  await tester.pumpAndSettle();
}

Finder input(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(TextFormField),
);
Future<void> mountApp(WidgetTester tester, ApiClient api) async {
  tester.view.physicalSize = const Size(1100, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(MkposApp(config: AppConfig(), api: api));
  await tester.pumpAndSettle();
}

class FailingStore extends MemoryTokenStore {
  @override
  Future<void> write(String token, {bool persist = true}) async =>
      throw StateError('storage unavailable');
}

class DelayedStore extends MemoryTokenStore {
  final started = Completer<void>(), release = Completer<void>();
  @override
  Future<void> write(String token, {bool persist = true}) async {
    started.complete();
    await release.future;
    await super.write(token, persist: persist);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('remember stores only token; unchecked replaces persistent session with memory', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final store = SecureTokenStore();
    await store.write('remembered');
    expect(await SecureTokenStore().read(), 'remembered');
    await store.write('temporary', persist: false);
    expect(await store.read(), 'temporary');
    expect(await SecureTokenStore().read(), isNull);
    await store.clear();
    expect(await store.read(), isNull);
  });
  test(
    'login sends exact native contract and retains safe session metadata',
    () async {
      final auth = await controller(
        mockApi((request) async {
          expect(request.url.path, '/public/api/auth/login');
          expect(request.method, 'POST');
          expect(request.headers['X-MKPOS-Auth'], 'token');
          expect(request.headers['X-MKPOS-Client'], 'android');
          expect(request.headers['Authorization'], isNull);
          expect(jsonDecode(request.body), {
            'email': 'owner@example.com',
            'password': ' secret ',
            'remember': true,
          });
          return jsonResponse(account());
        }),
      );
      expect(
        await auth.login(' Owner@Example.com ', ' secret ', remember: true),
        isTrue,
      );
      expect(auth.status, AuthStatus.signedIn);
      expect(auth.session!.businessName, 'Test Shop');
      expect(auth.session!.data['access_token'], isNull);
      expect(auth.session!.data['permissions'], ['sell', 'products']);
      expect(await auth.api.tokens.read(), 'fixture-token');
    },
  );
  test(
    'signup trims names and sends confirmed password, auto signs in',
    () async {
      final auth = await controller(
        mockApi((request) async {
          expect(request.url.path.endsWith('/auth/register'), isTrue);
          expect(jsonDecode(request.body), {
            'business_name': 'Shop',
            'owner_name': 'Owner',
            'email': 'owner@example.com',
            'password': 'password123',
            'password_confirmation': 'password123',
          });
          return jsonResponse(account(), 201);
        }),
      );
      expect(
        await auth.signup(
          businessName: ' Shop ',
          ownerName: ' Owner ',
          email: 'Owner@example.com',
          password: 'password123',
          confirmation: 'password123',
        ),
        isTrue,
      );
      expect(auth.status, AuthStatus.signedIn);
    },
  );
  test('server field errors and inactive account never authenticate', () async {
    var calls = 0;
    final auth = await controller(
      mockApi(
        (_) async => ++calls == 1
            ? jsonResponse({
                'message': 'Email is already taken.',
                'errors': {
                  'email': ['Email is already taken.'],
                },
              }, 422)
            : jsonResponse({
                'message': 'This business account is not active.',
              }, 403),
      ),
    );
    expect(
      await auth.login('owner@example.com', 'password', remember: false),
      isFalse,
    );
    expect(auth.fieldErrors['email'], 'Email is already taken.');
    auth.clearFieldError('email');
    expect(auth.fieldErrors, isEmpty);
    expect(
      await auth.login('owner@example.com', 'password', remember: false),
      isFalse,
    );
    expect(auth.error, 'This business account is not active.');
    expect(await auth.api.tokens.read(), isNull);
  });
  test('duplicate login and late responses cannot undo sign out', () async {
    final response = Completer<http.Response>();
    var calls = 0;
    final auth = await controller(
      mockApi((request) async {
        if (request.url.path.endsWith('/logout')) {
          return jsonResponse({'ok': true});
        }
        calls++;
        return response.future;
      }),
    );
    final first = auth.login('a@b.com', 'password', remember: true);
    expect(await auth.login('a@b.com', 'password', remember: true), isFalse);
    await Future<void>.delayed(Duration.zero);
    expect(calls, 1);
    await auth.signOut();
    response.complete(jsonResponse(account()));
    expect(await first, isFalse);
    expect(auth.status, AuthStatus.signedOut);
    expect(await auth.api.tokens.read(), isNull);
  });
  test('logout during slow secure write leaves no stored credential', () async {
    final store = DelayedStore();
    final auth = await controller(
      mockApi((_) async => jsonResponse(account()), tokens: store),
    );
    final pending = auth.login('a@b.com', 'password', remember: true);
    await store.started.future;
    final logout = auth.signOut();
    store.release.complete();
    await Future.wait([pending, logout]);
    expect(auth.status, AuthStatus.signedOut);
    expect(await store.read(), isNull);
  });
  test('storage failure gates account and revokes issued token', () async {
    var revoked = false;
    final auth = await controller(
      mockApi((request) async {
        if (request.url.path.endsWith('/logout')) {
          revoked = true;
          expect(request.headers['Authorization'], 'Bearer fixture-token');
          return jsonResponse({'ok': true});
        }
        return jsonResponse(account());
      }, tokens: FailingStore()),
    );
    expect(await auth.login('a@b.com', 'password', remember: true), isFalse);
    await Future<void>.delayed(Duration.zero);
    expect(auth.session, isNull);
    expect(auth.error, contains('secure session'));
    expect(revoked, isTrue);
  });
  test('missing token or malformed account fails safely', () async {
    var calls = 0;
    final auth = await controller(
      mockApi((request) async {
        if (request.url.path.endsWith('/logout')) {
          return jsonResponse({'ok': true});
        }
        return jsonResponse(
          ++calls == 1
              ? account(token: false)
              : {'access_token': 'fixture-token'},
        );
      }),
    );
    expect(await auth.login('a@b.com', 'password', remember: true), isFalse);
    expect(await auth.login('a@b.com', 'password', remember: true), isFalse);
    expect(auth.session, isNull);
    expect(await auth.api.tokens.read(), isNull);
  });
  test(
    'cold restore retains token on network failure and supports retry',
    () async {
      final store = MemoryTokenStore();
      await store.write('saved');
      var offline = true;
      final auth = await controller(
        mockApi((request) async {
          expect(request.headers['Authorization'], 'Bearer saved');
          if (offline) throw http.ClientException('offline');
          return jsonResponse(account(token: false));
        }, tokens: store),
      );
      expect(auth.status, AuthStatus.restoreFailed);
      expect(await store.read(), 'saved');
      offline = false;
      await auth.restore();
      expect(auth.status, AuthStatus.signedIn);
    },
  );
  test('401 expires session and clears secure credential', () async {
    final store = MemoryTokenStore();
    await store.write('expired');
    final auth = await controller(
      mockApi(
        (_) async => jsonResponse({'message': 'Unauthenticated.'}, 401),
        tokens: store,
      ),
    );
    expect(auth.status, AuthStatus.signedOut);
    expect(auth.notice, contains('expired'));
    expect(await store.read(), isNull);
  });
  test('stale unauthorized response does not clear a newer token', () async {
    final store = MemoryTokenStore();
    await store.write('old');
    final response = Completer<http.Response>();
    final api = mockApi((_) => response.future, tokens: store);
    final pending = api.request('/auth/me');
    await Future<void>.delayed(Duration.zero);
    await store.write('new');
    response.complete(jsonResponse({'message': 'Unauthenticated.'}, 401));
    await expectLater(pending, throwsA(isA<ApiException>()));
    expect(await store.read(), 'new');
  });
  test('offline logout clears local identity and reports remote revocation failure', () async {
    final store = MemoryTokenStore();
    await store.write('saved');
    final auth = await controller(
      mockApi((request) async {
        if (request.url.path.endsWith('/logout')) {
          throw http.ClientException('offline');
        }
        return jsonResponse(account(token: false));
      }, tokens: store),
    );
    await auth.signOut();
    expect(await store.read(), isNull);
    expect(auth.session, isNull);
    expect(auth.status, AuthStatus.signedOut);
    expect(auth.notice, contains('could not be confirmed'));
  });

  testWidgets(
    'login validation, password visibility, locale, draft and scroll survive Back',
    (tester) async {
      var calls = 0;
      final api = mockApi((_) async {
        calls++;
        return jsonResponse({});
      });
      await mountApp(tester, api);
      expect(find.byType(AppBar), findsOneWidget);
      await tapButton(tester, 'Login');
      expect(find.text('This field is required.'), findsNWidgets(2));
      expect(calls, 0);
      await tester.enterText(input('email'), 'owner@example.com');
      await tester.enterText(input('password'), 'draft password');
      await tester.ensureVisible(find.byTooltip('Show password: Password'));
      await tester.tap(find.byTooltip('Show password: Password'));
      await tester.pump();
      expect(
        tester.widget<TextFormField>(input('password')).controller!.text,
        'draft password',
      );
      expect(
        tester
            .widget<EditableText>(
              find.descendant(
                of: input('password'),
                matching: find.byType(EditableText),
              ),
            )
            .obscureText,
        isFalse,
      );
      final source = tester.element(find.byType(AuthScreen));
      final create = find.widgetWithText(MkButton, 'Create account');
      await tester.ensureVisible(create);
      final scroll = tester.state<ScrollableState>(
        find
            .descendant(
              of: find.byType(SingleChildScrollView),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      final offset = scroll.position.pixels;
      await tester.tap(create);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('business_name')), findsOneWidget);
      expect(find.byType(AppBar), findsOneWidget);
      await tapButton(tester, 'Back to login');
      expect(tester.element(find.byType(AuthScreen)), same(source));
      expect(scroll.position.pixels, offset);
      expect(
        tester.widget<TextFormField>(input('email')).controller!.text,
        'owner@example.com',
      );
      await tapButton(tester, 'Create account');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(tester.element(find.byType(AuthScreen)), same(source));
      expect(
        tester.widget<TextFormField>(input('password')).controller!.text,
        'draft password',
      );
      expect(calls, 0);
      await tester.tap(find.text('မြန်မာ'));
      await tester.pumpAndSettle();
      expect(find.text('ဝင်ရောက်မှုကို မှတ်ထားမည်'), findsOneWidget);
      await tester.tap(find.text('EN'));
      await tester.pumpAndSettle();
      await tapButton(tester, 'Forgot password?');
      await tapButton(tester, 'Back to login');
      expect(
        tester.widget<TextFormField>(input('email')).controller!.text,
        'owner@example.com',
      );
    },
  );
  testWidgets(
    'successful login clears auth stack, refreshes account and logs out',
    (tester) async {
      final requests = <http.Request>[];
      final api = mockApi((request) async {
        requests.add(request);
        return jsonResponse(account());
      });
      await mountApp(tester, api);
      await tester.enterText(input('email'), 'owner@example.com');
      await tester.enterText(input('password'), 'password123');
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      await tapButton(tester, 'Login');
      expect(find.byType(WorkspaceShell), findsOneWidget);
      expect(find.byType(WorkspaceShell), findsOneWidget);
      expect(jsonDecode(requests.first.body)['remember'], isTrue);
      expect(
        Navigator.of(tester.element(find.byType(WorkspaceShell))).canPop(),
        isFalse,
      );
      unawaited(
        tester
            .state<RefreshIndicatorState>(find.byType(RefreshIndicator).first)
            .show(),
      );
      await tester.pumpAndSettle();
      expect(requests.last.url.path.endsWith('/auth/me'), isTrue);
      await tester.tap(find.byTooltip('Open app menu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sign out'));
      await tester.pumpAndSettle();
      expect(find.byType(AuthScreen), findsOneWidget);
      expect(await api.tokens.read(), isNull);
      expect(
        tester.widget<TextFormField>(input('password')).controller!.text,
        isEmpty,
      );
    },
  );
  testWidgets(
    'signup mismatch is local, duplicate email preserves draft, retry auto logs in',
    (tester) async {
      var calls = 0;
      final api = mockApi(
        (_) async => ++calls == 1
            ? jsonResponse({
                'message': 'Please correct the form.',
                'errors': {
                  'email': ['Email is already taken.'],
                },
              }, 422)
            : jsonResponse(account(), 201),
      );
      await mountApp(tester, api);
      await tapButton(tester, 'Create account');
      await tester.enterText(input('business_name'), 'Shop');
      await tester.enterText(input('owner_name'), 'Owner');
      await tester.enterText(input('email'), 'owner@example.com');
      await tester.enterText(input('password'), 'password123');
      await tester.enterText(input('password_confirmation'), 'different');
      await tapButton(tester, 'Create account');
      expect(find.text('Passwords do not match.'), findsOneWidget);
      expect(calls, 0);
      await tester.enterText(input('password_confirmation'), 'password123');
      await tapButton(tester, 'Create account');
      expect(find.text('Email is already taken.'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(input('business_name')).controller!.text,
        'Shop',
      );
      await tester.enterText(input('email'), 'new@example.com');
      await tester.pump();
      expect(find.text('Email is already taken.'), findsNothing);
      await tapButton(tester, 'Create account');
      expect(find.byType(WorkspaceShell), findsOneWidget);
      expect(calls, 2);
    },
  );
  testWidgets(
    'reset email, code errors, resend cooldown, different email and success',
    (tester) async {
      var sends = 0, resets = 0;
      final api = mockApi((request) async {
        final body = jsonDecode(request.body);
        if (request.url.path.endsWith('/forgot-password')) {
          sends++;
          return jsonResponse({
            'message': 'If eligible, a code has been sent.',
            'resend_after': 60,
          });
        }
        resets++;
        expect(body['password_confirmation'], 'newpassword123');
        return resets == 1
            ? jsonResponse({
                'message': 'Code is incorrect.',
                'errors': {
                  'code': ['Code is incorrect.'],
                },
              }, 422)
            : jsonResponse({'ok': true});
      });
      await mountApp(tester, api);
      await tapButton(tester, 'Forgot password?');
      await tester.enterText(input('reset-email'), 'owner@example.com');
      await tapButton(tester, 'Send reset code');
      expect(sends, 1);
      expect(
        tester
            .widget<MkTextField>(find.byKey(const ValueKey('reset-email')))
            .readOnly,
        isTrue,
      );
      expect(
        tester
            .widget<MkButton>(
              find.widgetWithText(MkButton, 'Resend code (60s)'),
            )
            .onPressed,
        isNull,
      );
      await tapButton(tester, 'Use a different email');
      expect(input('reset-code'), findsNothing);
      await tester.enterText(input('reset-email'), 'owner@example.com');
      await tapButton(tester, 'Send reset code');
      await tester.enterText(input('reset-code'), '123456');
      final passwords = find.byType(MkPasswordField);
      await tester.enterText(
        find.descendant(
          of: passwords.first,
          matching: find.byType(TextFormField),
        ),
        'newpassword123',
      );
      await tester.enterText(
        find.descendant(
          of: passwords.last,
          matching: find.byType(TextFormField),
        ),
        'newpassword123',
      );
      await tapButton(tester, 'Reset password');
      expect(find.text('Code is incorrect.'), findsNWidgets(2));
      await tester.enterText(input('reset-code'), '654321');
      await tapButton(tester, 'Reset password');
      expect(
        find.text('Password updated. Sign in with your new password.'),
        findsOneWidget,
      );
      expect(find.byType(MkPasswordField), findsNothing);
      await tapButton(tester, 'Back to login');
      expect(find.byType(AuthScreen), findsOneWidget);
    },
  );
  testWidgets(
    'keyboard submit disables form while pending and preserves values on failure',
    (tester) async {
      final pending = Completer<http.Response>();
      var calls = 0;
      final api = mockApi((_) {
        calls++;
        return pending.future;
      });
      await mountApp(tester, api);
      await tester.enterText(input('email'), 'owner@example.com');
      await tester.enterText(input('password'), 'password123');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump();
      expect(calls, 1);
      expect(
        tester.widget<MkTextField>(find.byKey(const ValueKey('email'))).enabled,
        isFalse,
      );
      expect(
        tester
            .widget<MkButton>(find.widgetWithText(MkButton, 'Signing in...'))
            .busy,
        isTrue,
      );
      pending.complete(
        jsonResponse({'message': 'The email or password is incorrect.'}, 422),
      );
      await tester.pumpAndSettle();
      expect(find.text('The email or password is incorrect.'), findsOneWidget);
      expect(
        tester.widget<TextFormField>(input('password')).controller!.text,
        'password123',
      );
    },
  );
  testWidgets('startup failure retains session and Retry restores account', (
    tester,
  ) async {
    final store = MemoryTokenStore();
    await store.write('saved');
    var offline = true;
    final api = mockApi((_) async {
      if (offline) {
        throw http.ClientException('offline');
      }
      return jsonResponse(account(token: false));
    }, tokens: store);
    await mountApp(tester, api);
    expect(find.byType(SessionScreen), findsOneWidget);
    expect(await store.read(), 'saved');
    offline = false;
    await tapButton(tester, 'Retry');
    expect(find.byType(WorkspaceShell), findsOneWidget);
  });
  for (final width in [320.0, 768.0, 1366.0]) {
    for (final dark in [false, true]) {
      testWidgets(
        'auth fits $width / ${dark ? 'dark' : 'light'} / Myanmar at 2x text',
        (tester) async {
          tester.view.physicalSize = Size(width, 900);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final auth = await controller(mockApi((_) async => jsonResponse({})));
          auth.toggleLanguage();
          for (final signup in [false, true]) {
            await tester.pumpWidget(
              MaterialApp(
                theme: dark ? AppTheme.dark : AppTheme.light,
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(context).copyWith(
                    textScaler: const TextScaler.linear(2),
                    disableAnimations: true,
                  ),
                  child: child!,
                ),
                home: AuthScreen(
                  key: ValueKey(signup),
                  auth: auth,
                  signup: signup,
                ),
              ),
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
  }
}
