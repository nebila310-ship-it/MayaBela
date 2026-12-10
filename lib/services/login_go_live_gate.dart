import 'dart:async';

import 'package:mayabela/services/golive_service.dart';
import 'package:mayabela/services/persistence/cloud_app_store.dart';

/// Login waits only for MFA enrollments. Consents, backups, and sign-offs
/// continue after navigation so the dashboard is not blocked on six
/// sequential PostgREST reads.
class LoginGoLiveGate {
  LoginGoLiveGate._();

  static const mfaPullTimeout = Duration(seconds: 4);

  static Future<void> loadMfaBeforeChallenge({
    Future<void> Function()? pullMfa,
    Duration? timeout,
  }) async {
    await GoliveService.instance.ensureLoaded();
    try {
      await (pullMfa ?? CloudAppStore.instance.pullGoLiveMfa)().timeout(
        timeout ?? mfaPullTimeout,
      );
    } catch (_) {}
  }

  static void scheduleRemainder({Future<void> Function()? pullRest}) {
    unawaited((pullRest ?? CloudAppStore.instance.pullGoLive)());
  }

  static bool requiresChallenge(String username, {String? schoolId}) {
    return GoliveService.instance.isEnabledFor(username, schoolId: schoolId);
  }
}
