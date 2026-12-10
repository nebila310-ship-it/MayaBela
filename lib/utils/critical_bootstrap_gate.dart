import 'package:flutter/foundation.dart';

/// Dedupes critical startup work so login and [AppBootstrap] share one run.
class CriticalBootstrapGate {
  CriticalBootstrapGate._();

  static Future<void> Function()? _bootstrap;
  static Future<void>? _future;

  /// Leftover wait on the Login tap. AppBootstrap still uses a longer budget
  /// for session restore; the form is already on screen on web.
  static const webLoginTapTimeout = Duration(seconds: 2);
  static const nativeLoginTapTimeout = Duration(seconds: 12);

  static Duration get loginTapTimeout =>
      kIsWeb ? webLoginTapTimeout : nativeLoginTapTimeout;

  static void bind(Future<void> Function() bootstrap) {
    _bootstrap = bootstrap;
  }

  static Future<void> ensureReady() {
    final bootstrap = _bootstrap;
    if (bootstrap == null) return Future.value();
    return _future ??= bootstrap();
  }

  /// Starts critical bootstrap if needed, then gives up quickly on web so a
  /// fast Login tap is not stuck behind leftover local persistence.
  static Future<void> ensureReadyForLoginTap({Duration? timeout}) async {
    try {
      await ensureReady().timeout(timeout ?? loginTapTimeout);
    } catch (_) {}
  }

  @visibleForTesting
  static void resetForTests() {
    _bootstrap = null;
    _future = null;
  }
}
