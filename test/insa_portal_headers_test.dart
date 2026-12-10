import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('portal _headers never emit a wildcard CORS origin', () {
    final text = File('web/_headers').readAsStringSync();
    expect(text, isNot(contains('Access-Control-Allow-Origin: *')));
    expect(
      text,
      contains('Access-Control-Allow-Origin: https://fnote-raey.majobridge.com'),
    );
    expect(
      text,
      contains('Set-Cookie: __Host-mb=1; Path=/; Secure; HttpOnly; SameSite=Strict'),
    );
  });

  test('portal worker strips wildcard CORS and hosts the session cookie', () {
    final text = File('web/_worker.js').readAsStringSync();
    expect(text, contains('headers.delete("Access-Control-Allow-Origin")'));
    expect(text, contains('__Host-mb-rt'));
    expect(text, contains('HttpOnly'));
    expect(text, contains('SameSite=Strict'));
    expect(text, contains('/api/session'));
    expect(text, isNot(contains('Access-Control-Allow-Origin: *')));
    expect(text, isNot(contains("= '*'")));
    expect(text, isNot(contains('= "*"')));
    expect(text, contains('apexToWwwRedirect'));
    expect(text, contains('www.majobridge.com'));
    expect(text, contains("!== \"majobridge.com\""));
    expect(text, isNot(contains('abort(), 4000')));
    expect(text, contains('abort(), 10000'));
  });

  test('apex majobridge.com redirects to www and leaves school hosts alone', () {
    final redirects = File('web/_redirects').readAsStringSync();
    expect(
      redirects,
      contains(
        'https://majobridge.com/*    https://www.majobridge.com/:splat    301',
      ),
    );
    expect(redirects, isNot(contains('fnote-raey.majobridge.com/*')));
  });

  test('web bootstrap keeps the school JWT out of localStorage', () {
    final text =
        File('lib/database/supabase/supabase_bootstrap.dart').readAsStringSync();
    expect(text, contains('HttpOnlyCookieLocalStorage'));
    expect(text, isNot(contains('EmptyLocalStorage')));
    expect(text, contains('unawaited(restoreWebCookieSession())'));
    expect(text, contains('Duration(seconds: kIsWeb ? 8 : 20)'));
  });
}
