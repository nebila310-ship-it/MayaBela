import 'dart:js_interop';

import 'package:web/web.dart';

const _sessionPath = '/api/session';

Future<Response> _fetch(String method, {String? body}) {
  final headers = Headers();
  headers.set('Accept', 'application/json');
  if (body != null) {
    headers.set('Content-Type', 'application/json');
  }
  return window
      .fetch(
        _sessionPath.toJS,
        RequestInit(
          method: method,
          credentials: 'include',
          headers: headers,
          body: body?.toJS,
        ),
      )
      .toDart;
}

const _ioTimeout = Duration(milliseconds: 2500);

Future<void> writeRefreshToken(String token) async {
  try {
    await _fetch('POST', body: '{"refresh_token":"${_escapeJson(token)}"}')
        .timeout(_ioTimeout);
  } catch (_) {}
}

Future<void> clearRefreshToken() async {
  try {
    await _fetch('DELETE').timeout(_ioTimeout);
  } catch (_) {}
}

Future<String?> readSessionJson() async {
  try {
    final res = await _fetch('GET').timeout(_ioTimeout);
    if (!res.ok) return null;
    final text = (await res.text().toDart).toDart;
    if (text.trim().isEmpty) return null;
    return text;
  } catch (_) {
    return null;
  }
}

void purgeLegacyAuthTokens() {
  try {
    final storage = window.localStorage;
    final remove = <String>[];
    for (var i = 0; i < storage.length; i++) {
      final key = storage.key(i);
      if (key == null || key.isEmpty) continue;
      if (_isLegacyAuthTokenKey(key)) remove.add(key);
    }
    for (final key in remove) {
      storage.removeItem(key);
    }
  } catch (_) {}
}

bool _isLegacyAuthTokenKey(String key) {
  if (key == 'SUPABASE_PERSIST_SESSION_KEY') return true;
  if (key.contains('auth-token') &&
      (key.startsWith('sb-') || key.startsWith('flutter.sb-'))) {
    return true;
  }
  return false;
}

String _escapeJson(String value) => value
    .replaceAll(r'\', r'\\')
    .replaceAll('"', r'\"')
    .replaceAll('\n', r'\n')
    .replaceAll('\r', r'\r');
