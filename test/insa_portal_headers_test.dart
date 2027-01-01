import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('login omits billing fields and the public sign-in hides the version', () {
    final login = File('supabase/functions/school-login/index.ts').readAsStringSync();
    expect(login, contains('"ratePerStudentMonthEtb"'));
    expect(login, contains('"adminContactPhone"'));
    expect(login, contains('"adminInitialPassword"'));
    final screen = File('lib/screens/login_screen.dart').readAsStringSync();
    expect(screen, isNot(contains("key: const ValueKey('apk-app-version')")));
    expect(screen, isNot(contains("'App \$kMayaBelaVersion'")));
    expect(screen, contains("'v1.0.4'"));
    expect(screen, isNot(contains('v1.0.4-bus')));
  });

  test('sitemap is not stored and images are not any https host', () {
    final text = File('web/_headers').readAsStringSync();
    expect(text, contains('/sitemap.xml\n  Cache-Control: no-store'));
    expect(RegExp(r'img-src[^;]* https:(;| )').hasMatch(text), isFalse);
  });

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
    expect(text, contains('"Cache-Control": "private, no-store"'));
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

  test('JS and CanvasKit cache headers revalidate instead of no-store', () {
    final text = File('web/_headers').readAsStringSync();
    expect(
      text,
      contains('/flutter.js\n  Cache-Control: public, no-cache, must-revalidate'),
    );
    expect(
      text,
      contains(
        '/flutter_bootstrap.js\n  Cache-Control: public, no-cache, must-revalidate',
      ),
    );
    expect(
      text,
      contains('/main.dart.js\n  Cache-Control: public, no-cache, must-revalidate'),
    );
    expect(
      text,
      contains(
        '/canvaskit/*\n  Cache-Control: public, max-age=14400, must-revalidate',
      ),
    );
    expect(text, isNot(contains('/main.dart.js\n  Cache-Control: no-cache, no-store')));
    expect(
      text,
      isNot(contains('/flutter_bootstrap.js\n  Cache-Control: no-cache, no-store')),
    );
    // HTML still must not be stored so deploys are not stuck behind a shell.
    expect(
      text,
      contains('/index.html\n  Cache-Control: no-cache, no-store, must-revalidate'),
    );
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
