import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:mayabela/database/supabase/session_cookie_bridge_stub.dart'
    if (dart.library.js_interop) 'package:mayabela/database/supabase/session_cookie_bridge_web.dart'
    as cookie;

/// Persists the school-login refresh token in an HttpOnly host cookie
/// (`/api/session`) instead of `localStorage`.
///
/// Startup must not wait on `/api/session`. A hung cookie restore was
/// failing [Supabase.initialize] and blocking live web login. Cookie
/// hydrate runs after init, with a short timeout.
class HttpOnlyCookieLocalStorage extends LocalStorage {
  HttpOnlyCookieLocalStorage({SessionCookiePort? port})
      : _port = port ?? const PlatformSessionCookiePort() {
    active = this;
  }

  /// Cookie I/O after login / restore. Keep above the worker Auth abort
  /// (10s) so Ethiopia→Ohio refresh can finish instead of dropping the session.
  /// Must not be used from [initialize] — that still must not block the form.
  static const ioTimeout = Duration(seconds: 12);

  static HttpOnlyCookieLocalStorage? active;

  final SessionCookiePort _port;

  String? _memory;
  bool _loaded = false;

  @visibleForTesting
  String? get debugMemory => _memory;

  @override
  Future<void> initialize() async {
    _port.purgeLegacyAuthTokens();
  }

  @override
  Future<bool> hasAccessToken() async {
    return _memory != null && _memory!.isNotEmpty;
  }

  @override
  Future<String?> accessToken() async {
    return _memory;
  }

  @override
  Future<void> removePersistedSession() async {
    _memory = null;
    _loaded = true;
    try {
      await _port.clear().timeout(ioTimeout);
    } catch (_) {}
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    _memory = persistSessionString;
    _loaded = true;
    final token = refreshTokenFromPersistedSession(persistSessionString);
    if (token == null) return;
    try {
      await _port.write(token).timeout(ioTimeout);
    } catch (_) {}
  }

  /// Load the HttpOnly cookie after Supabase is up. Never called from
  /// [initialize] / [hasAccessToken], so a slow worker cannot block login.
  Future<String?> hydrateFromCookie() async {
    if (_memory != null && _memory!.isNotEmpty) return _memory;
    if (_loaded) return _memory;
    _loaded = true;
    try {
      _memory = await _port.readSessionJson().timeout(ioTimeout);
    } catch (_) {
      _memory = null;
    }
    return _memory;
  }
}

/// Cookie / fetch operations used by [HttpOnlyCookieLocalStorage].
abstract class SessionCookiePort {
  const SessionCookiePort();

  Future<void> write(String refreshToken);
  Future<void> clear();
  Future<String?> readSessionJson();
  void purgeLegacyAuthTokens();
}

class PlatformSessionCookiePort extends SessionCookiePort {
  const PlatformSessionCookiePort();

  @override
  Future<void> write(String refreshToken) => cookie.writeRefreshToken(refreshToken);

  @override
  Future<void> clear() => cookie.clearRefreshToken();

  @override
  Future<String?> readSessionJson() => cookie.readSessionJson();

  @override
  void purgeLegacyAuthTokens() => cookie.purgeLegacyAuthTokens();
}

/// Reads `refresh_token` from the JSON GoTrue persists after login.
String? refreshTokenFromPersistedSession(String persistSessionString) {
  try {
    final decoded = jsonDecode(persistSessionString);
    if (decoded is! Map) return null;
    final token = '${decoded['refresh_token'] ?? ''}'.trim();
    if (token.isEmpty) return null;
    if (token.length > 2048) return null;
    return token;
  } catch (_) {
    return null;
  }
}

bool isLegacySupabaseAuthStorageKey(String key) {
  if (key == 'SUPABASE_PERSIST_SESSION_KEY') return true;
  if (key.contains('auth-token') &&
      (key.startsWith('sb-') || key.startsWith('flutter.sb-'))) {
    return true;
  }
  return false;
}
