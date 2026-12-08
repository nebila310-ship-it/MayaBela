import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:mayabela/database/supabase/session_cookie_bridge_stub.dart'
    if (dart.library.js_interop) 'package:mayabela/database/supabase/session_cookie_bridge_web.dart'
    as cookie;

/// Persists the school-login refresh token in an HttpOnly host cookie
/// (`/api/session`) instead of `localStorage`.
///
/// The access token still lives in GoTrue memory for Authorization headers.
/// That is required for a browser app that talks to Supabase from JavaScript;
/// INSA test 22 flags the JWT in web storage, which this class no longer writes.
class HttpOnlyCookieLocalStorage extends LocalStorage {
  HttpOnlyCookieLocalStorage({SessionCookiePort? port})
      : _port = port ?? const PlatformSessionCookiePort();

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
    final value = await accessToken();
    return value != null && value.isNotEmpty;
  }

  @override
  Future<String?> accessToken() async {
    if (_memory != null && _memory!.isNotEmpty) return _memory;
    if (_loaded) return _memory;
    _loaded = true;
    _memory = await _port.readSessionJson();
    return _memory;
  }

  @override
  Future<void> removePersistedSession() async {
    _memory = null;
    _loaded = true;
    await _port.clear();
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    _memory = persistSessionString;
    _loaded = true;
    final token = refreshTokenFromPersistedSession(persistSessionString);
    if (token == null) return;
    await _port.write(token);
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
