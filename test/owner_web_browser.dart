@TestOn('browser')
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:mkpos_mobile/main_owner_web.dart';
import 'package:web/web.dart' as web;

void main() {
  const key = 'mkpos.accessToken';
  final local = web.window.localStorage;
  final session = web.window.sessionStorage;
  tearDown(() {
    local.removeItem(key);
    session.removeItem(key);
  });

  test('session-only login survives refresh and token rotation', () async {
    await OwnerWebTokens().write('first', persist: false);
    final refreshed = OwnerWebTokens();
    expect(await refreshed.read(), 'first');
    await refreshed.write('second');
    expect(local.getItem(key), isNull);
    expect(session.getItem(key), 'second');
    await refreshed.clear();
    expect(await OwnerWebTokens().read(), isNull);
  });

  test('existing owner login restores and signs out', () async {
    local.setItem(key, 'existing');
    final tokens = OwnerWebTokens();
    expect(await tokens.read(), 'existing');
    await tokens.clear();
    expect(local.getItem(key), isNull);
    await tokens.write('remembered');
    expect(local.getItem(key), 'remembered');
    expect(session.getItem(key), isNull);
  });
}
