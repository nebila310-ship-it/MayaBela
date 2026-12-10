import 'package:flutter_test/flutter_test.dart';
import 'package:mayabela/database/supabase/http_only_cookie_local_storage.dart';

class _MemoryCookiePort extends SessionCookiePort {
  String? refreshToken;
  String? sessionJson;
  final List<String> writes = <String>[];
  int reads = 0;
  bool purged = false;
  int clears = 0;

  @override
  Future<void> write(String token) async {
    refreshToken = token;
    writes.add(token);
  }

  @override
  Future<void> clear() async {
    clears += 1;
    refreshToken = null;
    sessionJson = null;
  }

  @override
  Future<String?> readSessionJson() async {
    reads += 1;
    return sessionJson;
  }

  @override
  void purgeLegacyAuthTokens() {
    purged = true;
  }
}

void main() {
  test('persistSession stores the refresh token, not the JWT, on the cookie port',
      () async {
    final port = _MemoryCookiePort();
    final storage = HttpOnlyCookieLocalStorage(port: port);
    await storage.persistSession(
      '{"access_token":"eyJhbGciOiJ.test.sig","refresh_token":"rt-school-1","token_type":"bearer","user":{"id":"u1"}}',
    );

    expect(port.writes, ['rt-school-1']);
    expect(port.refreshToken, 'rt-school-1');
    expect(storage.debugMemory, contains('access_token'));
  });

  test('cookie I/O budget is long enough for East Africa to Ohio Auth', () {
    expect(
      HttpOnlyCookieLocalStorage.ioTimeout,
      greaterThanOrEqualTo(const Duration(seconds: 10)),
    );
  });

  test('startup does not wait on the session cookie API', () async {
    final port = _MemoryCookiePort()
      ..sessionJson =
          '{"access_token":"eyJhbGciOiJ.fromcookie.sig","refresh_token":"rt-2","token_type":"bearer","user":{"id":"u2"}}';
    final storage = HttpOnlyCookieLocalStorage(port: port);

    expect(await storage.hasAccessToken(), isFalse);
    expect(await storage.accessToken(), isNull);
    expect(port.reads, 0);
  });

  test('hydrateFromCookie loads the session after startup', () async {
    final port = _MemoryCookiePort()
      ..sessionJson =
          '{"access_token":"eyJhbGciOiJ.fromcookie.sig","refresh_token":"rt-2","token_type":"bearer","user":{"id":"u2"}}';
    final storage = HttpOnlyCookieLocalStorage(port: port);

    expect(await storage.hydrateFromCookie(), contains('fromcookie'));
    expect(await storage.hasAccessToken(), isTrue);
    expect(port.reads, 1);
  });

  test('removePersistedSession clears the cookie port', () async {
    final port = _MemoryCookiePort()..refreshToken = 'rt-3';
    final storage = HttpOnlyCookieLocalStorage(port: port);
    await storage.persistSession(
      '{"access_token":"aaa","refresh_token":"rt-3","token_type":"bearer","user":{"id":"u3"}}',
    );
    await storage.removePersistedSession();

    expect(port.clears, 1);
    expect(port.refreshToken, isNull);
    expect(await storage.hasAccessToken(), isFalse);
  });

  test('initialize purges leftover sb- auth-token keys', () async {
    final port = _MemoryCookiePort();
    final storage = HttpOnlyCookieLocalStorage(port: port);
    await storage.initialize();
    expect(port.purged, isTrue);
  });

  test('refreshTokenFromPersistedSession ignores junk and empty values', () {
    expect(refreshTokenFromPersistedSession('{'), isNull);
    expect(refreshTokenFromPersistedSession('[]'), isNull);
    expect(refreshTokenFromPersistedSession('{"refresh_token":""}'), isNull);
    expect(
      refreshTokenFromPersistedSession('{"refresh_token":"abc"}'),
      'abc',
    );
  });

  test('legacy auth storage keys match the Supabase web localStorage name', () {
    expect(
      isLegacySupabaseAuthStorageKey('sb-hwkiihonthueadbhcvfi-auth-token'),
      isTrue,
    );
    expect(
      isLegacySupabaseAuthStorageKey('flutter.sb-hwkiihonthueadbhcvfi-auth-token'),
      isTrue,
    );
    expect(isLegacySupabaseAuthStorageKey('flutter.session_username'), isFalse);
    expect(isLegacySupabaseAuthStorageKey('mayabela_last_school_id'), isFalse);
  });
}
