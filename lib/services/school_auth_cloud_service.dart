import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:mayabela/database/supabase/supabase_bootstrap.dart';
import 'package:mayabela/models/cloud/app_data_maps.dart';
import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/persistence/school_registry_persistence_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

class SchoolAuthCloudResult {
  const SchoolAuthCloudResult({
    required this.ok,
    this.errorCode,
    this.errorMessage,
    this.profile,
    this.teacherSynced = false,
    this.applicationId,
    this.via,
  });

  final bool ok;
  final String? errorCode;
  final String? errorMessage;
  final RegisteredUser? profile;
  final bool teacherSynced;
  final String? applicationId;

  /// `mail` = Resend/SMTP 6-digit code. `auth` = Supabase Auth mailer.
  final String? via;
}

/// Server-side school login via Supabase Edge Functions + Auth session.
class SchoolAuthCloudService {
  SchoolAuthCloudService._();
  static final instance = SchoolAuthCloudService._();

  static Future<bool>? _ensureJwtInFlight;
  static int? _ensureJwtGeneration;

  bool get isAvailable => SupabaseBootstrap.isInitialized;

  static Future<bool> hasSchoolClaims() async {
    if (!SupabaseBootstrap.isInitialized) return false;
    final session = SupabaseBootstrap.client.auth.currentSession;
    if (session == null || session.accessToken.trim().isEmpty) return false;
    final meta = session.user.appMetadata;
    if (schoolClaimsArePresent(meta)) return true;
    // Some restore paths leave appMetadata empty while the JWT still carries
    // role/schoolId — read the access-token payload as a fallback.
    return schoolClaimsArePresent(_claimsFromAccessToken(session.accessToken));
  }

  /// School id for RLS upserts: session, login profile, then JWT claims.
  static String? resolvedSchoolId() {
    final fromAuth = AuthService.activeSchoolId?.trim();
    if (fromAuth != null && fromAuth.isNotEmpty) {
      return fromAuth.toUpperCase();
    }
    final fromUser = AuthService.currentUser?.schoolId?.trim();
    if (fromUser != null && fromUser.isNotEmpty) {
      return fromUser.toUpperCase();
    }
    return jwtSchoolId();
  }

  /// School id from the live JWT — must match `jwt_school_id()` on writes.
  static String? jwtSchoolId() {
    if (!SupabaseBootstrap.isInitialized) return null;
    try {
      final session = SupabaseBootstrap.client.auth.currentSession;
      if (session == null) return null;
      final fromToken = accessTokenSchoolId();
      if (fromToken != null && fromToken.isNotEmpty) return fromToken;
      // User object can lag a refreshed token; only used when the access
      // token has no school claim.
      final meta = session.user.appMetadata;
      final fromMeta = '${meta['schoolId'] ?? meta['school_id'] ?? ''}'.trim();
      if (fromMeta.isNotEmpty) return fromMeta.toUpperCase();
    } catch (_) {}
    return null;
  }

  /// School id PostgREST `jwt_school_id()` will see — access-token payload
  /// only. `session.user.appMetadata` can still show a school after the JWT
  /// itself lost the claim, which is what produced the 403 upsert storm.
  static String? accessTokenSchoolId() {
    if (!SupabaseBootstrap.isInitialized) return null;
    try {
      final token =
          SupabaseBootstrap.client.auth.currentSession?.accessToken.trim() ??
          '';
      if (token.isEmpty) return null;
      return schoolIdFromJwtPayload(_jwtPayload(token));
    } catch (_) {}
    return null;
  }

  /// Class names `jwt_teacher_class_names()` will see.
  ///
  /// The local teacher registry can list extra classes. Using those for a
  /// write still raises `write_denied`, because SQL only trusts the token.
  static List<String> accessTokenClassNames() {
    if (!SupabaseBootstrap.isInitialized) return const [];
    try {
      final token =
          SupabaseBootstrap.client.auth.currentSession?.accessToken.trim() ??
          '';
      if (token.isEmpty) return const [];
      return classNamesFromJwtPayload(_jwtPayload(token));
    } catch (_) {}
    return const [];
  }

  /// Mirrors `public.jwt_school_id()`: `app_metadata` only.
  ///
  /// A school id in `user_metadata` is client-writable. Trusting it made the
  /// app POST a row the SQL function then rejected with
  /// "new row violates row-level security policy".
  @visibleForTesting
  static String? schoolIdFromJwtPayload(Map<String, dynamic> payload) {
    String? from(Map<String, dynamic>? map) {
      if (map == null || map.isEmpty) return null;
      final v = '${map['schoolId'] ?? map['school_id'] ?? ''}'.trim();
      return v.isEmpty ? null : v.toUpperCase();
    }

    final app = payload['app_metadata'];
    return from(app is Map ? Map<String, dynamic>.from(app) : null);
  }

  /// `assignedClassNames` ∪ `linkedClassNames` from `app_metadata` only.
  @visibleForTesting
  static List<String> classNamesFromJwtPayload(Map<String, dynamic> payload) {
    final app = payload['app_metadata'];
    final meta = app is Map ? Map<String, dynamic>.from(app) : const {};
    final names = <String>{};
    void add(Object? raw) {
      if (raw is! List) return;
      for (final item in raw) {
        final name = '$item'.trim();
        if (name.isNotEmpty) names.add(name);
      }
    }

    add(meta['assignedClassNames']);
    add(meta['linkedClassNames']);
    return names.toList();
  }

  /// True when the access token has both a school id and an app role.
  ///
  /// RLS insert requires `jwt_school_id()` and `jwt_role() <> ''`. Posting
  /// without either of those claims is the other "new row violates row-level
  /// security policy" failure.
  static bool accessTokenCanPassRls() {
    if (!SupabaseBootstrap.isInitialized) return false;
    try {
      final token =
          SupabaseBootstrap.client.auth.currentSession?.accessToken.trim() ??
          '';
      if (token.isEmpty) return false;
      return schoolClaimsArePresent(_claimsFromAccessToken(token));
    } catch (_) {}
    return false;
  }

  /// Top-level JWT `role` (`authenticated` or `anon`), or null when signed out.
  static String? accessTokenJwtKind() {
    if (!SupabaseBootstrap.isInitialized) return null;
    try {
      final token =
          SupabaseBootstrap.client.auth.currentSession?.accessToken.trim() ??
          '';
      if (token.isEmpty) return null;
      return jwtKindFromPayload(_jwtPayload(token));
    } catch (_) {}
    return null;
  }

  /// Writes need a user session. The anon API key has `role: anon` and is
  /// what produces the batch "new row violates row-level security policy".
  static bool accessTokenMayWriteAppDocuments() {
    if (!SupabaseBootstrap.isInitialized) return false;
    try {
      final token =
          SupabaseBootstrap.client.auth.currentSession?.accessToken.trim() ??
          '';
      if (token.isEmpty) return false;
      return jwtMayWriteAppDocuments(_jwtPayload(token));
    } catch (_) {}
    return false;
  }

  @visibleForTesting
  static String? jwtKindFromPayload(Map<String, dynamic> payload) {
    final kind = '${payload['role'] ?? ''}'.trim().toLowerCase();
    return kind.isEmpty ? null : kind;
  }

  @visibleForTesting
  static bool jwtMayWriteAppDocuments(Map<String, dynamic> payload) {
    if (jwtKindFromPayload(payload) != 'authenticated') return false;
    final app = payload['app_metadata'];
    final meta = app is Map ? Map<String, dynamic>.from(app) : null;
    return schoolClaimsArePresent(meta);
  }

  @visibleForTesting
  static bool schoolClaimsArePresent(Map<String, dynamic>? meta) {
    if (meta == null || meta.isEmpty) return false;
    final role = '${meta['role'] ?? ''}'.trim().toLowerCase();
    if (role.isEmpty || role == 'authenticated' || role == 'anon') {
      return false;
    }
    final schoolId = '${meta['schoolId'] ?? meta['school_id'] ?? ''}'.trim();
    return schoolId.isNotEmpty;
  }

  @visibleForTesting
  static bool accessTokenIsFresh(
    int? expiresAtUnixSeconds, {
    DateTime? now,
    Duration minTtl = const Duration(seconds: 90),
  }) {
    if (expiresAtUnixSeconds == null) return true;
    final nowSec = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
    return expiresAtUnixSeconds - nowSec >= minTtl.inSeconds;
  }

  /// Drop a previous cookie/JWT only when one is already in memory. A local
  /// signOut with no session is a 0–2s no-op that still sat on the Login tap.
  @visibleForTesting
  static bool shouldClearLocalAuthBeforeSchoolLogin(bool hasExistingSession) {
    return hasExistingSession;
  }

  /// GoTrue session JSON from school-login tokens so [GoTrueClient.recoverSession]
  /// can attach them without Auth `/user` (getUser).
  ///
  /// Null when the access token is missing, stale, not an authenticated user,
  /// or has no school claims — callers then fall back to [GoTrueClient.setSession].
  @visibleForTesting
  static String? sessionJsonFromLoginTokens({
    required String accessToken,
    required String refreshToken,
    DateTime? now,
  }) {
    if (accessToken.trim().isEmpty || refreshToken.trim().isEmpty) {
      return null;
    }
    final payload = _jwtPayload(accessToken);
    if (payload.isEmpty) return null;
    if (jwtKindFromPayload(payload) != 'authenticated') return null;
    final sub = '${payload['sub'] ?? ''}'.trim();
    if (sub.isEmpty) return null;
    final exp = payload['exp'];
    if (exp is! int) return null;
    if (!accessTokenIsFresh(exp, now: now)) return null;
    final app = payload['app_metadata'];
    final appMeta = app is Map ? Map<String, dynamic>.from(app) : null;
    if (!schoolClaimsArePresent(appMeta)) return null;

    final userMetaRaw = payload['user_metadata'];
    final userMeta = userMetaRaw is Map
        ? Map<String, dynamic>.from(userMetaRaw)
        : <String, dynamic>{};
    final iat = payload['iat'];
    final nowSec = (now ?? DateTime.now()).millisecondsSinceEpoch ~/ 1000;
    final issuedAt = iat is int ? iat : nowSec;
    final email = '${payload['email'] ?? userMeta['email'] ?? ''}'.trim();
    final phone = '${payload['phone'] ?? userMeta['phone'] ?? ''}'.trim();
    final aud = '${payload['aud'] ?? 'authenticated'}'.trim();
    if (aud.isEmpty) return null;

    return jsonEncode({
      'access_token': accessToken,
      'refresh_token': refreshToken,
      'token_type': 'bearer',
      'expires_in': exp - issuedAt,
      'expires_at': exp,
      'user': {
        'id': sub,
        'aud': aud,
        'role': 'authenticated',
        'email': email.isEmpty ? null : email,
        'phone': phone.isEmpty ? null : phone,
        'app_metadata': appMeta,
        'user_metadata': userMeta,
        'created_at': DateTime.fromMillisecondsSinceEpoch(
          issuedAt * 1000,
          isUtc: true,
        ).toIso8601String(),
        'is_anonymous': false,
      },
    });
  }

  static Map<String, dynamic> schoolClaimsFromAccessToken(String accessToken) =>
      _claimsFromAccessToken(accessToken);

  static Map<String, dynamic> _jwtPayload(String accessToken) {
    try {
      final parts = accessToken.split('.');
      if (parts.length < 2) return const {};
      var payload = parts[1];
      final rem = payload.length % 4;
      if (rem > 0) payload = payload.padRight(payload.length + (4 - rem), '=');
      final normalized = payload.replaceAll('-', '+').replaceAll('_', '/');
      final decoded = jsonDecode(utf8.decode(base64.decode(normalized)));
      if (decoded is! Map) return const {};
      return Map<String, dynamic>.from(decoded);
    } catch (_) {
      return const {};
    }
  }

  static Map<String, dynamic> _claimsFromAccessToken(String accessToken) {
    final map = _jwtPayload(accessToken);
    if (map.isEmpty) return const {};
    final appMeta = map['app_metadata'];
    if (appMeta is Map) {
      return Map<String, dynamic>.from(appMeta);
    }
    // Some tokens flatten custom claims at the root.
    return map;
  }

  /// Confirm school role claims before cloud writes.
  ///
  /// Do not refresh a still-valid token: [refreshSession] on every Send can
  /// drop app_metadata claims (or sign the user out on a raced refresh) while
  /// the teacher can still read parent messages. Only refresh when the access
  /// token is expired or about to expire.
  Future<bool> ensureValidSchoolJwt({bool forceRefresh = false}) async {
    if (!isAvailable) return false;
    if (AuthService.currentUser == null) return false;
    final generation = AuthService.sessionGeneration;
    final inFlight = _ensureJwtInFlight;
    if (inFlight != null && _ensureJwtGeneration == generation) {
      return inFlight;
    }
    final run = _ensureValidSchoolJwtUnlocked(
      forceRefresh: forceRefresh,
      generation: generation,
    );
    _ensureJwtInFlight = run;
    _ensureJwtGeneration = generation;
    try {
      return await run;
    } finally {
      if (identical(_ensureJwtInFlight, run)) {
        _ensureJwtInFlight = null;
        _ensureJwtGeneration = null;
      }
    }
  }

  Future<bool> _ensureValidSchoolJwtUnlocked({
    required bool forceRefresh,
    required int generation,
  }) async {
    bool live() => AuthService.isLiveGeneration(generation);
    if (!live()) return false;
    try {
      await SupabaseBootstrap.tryInitialize(deferAnonymousAuth: true);
      if (!live()) return false;

      if (!forceRefresh && await _currentSessionIsUsable()) {
        return live();
      }
      if (!live()) return false;

      final session = SupabaseBootstrap.client.auth.currentSession;
      final tokenExpiring =
          session != null && !accessTokenIsFresh(session.expiresAt);
      if (session != null && tokenExpiring) {
        if (!live()) return false;
        try {
          await SupabaseBootstrap.client.auth.refreshSession().timeout(
            const Duration(seconds: 8),
          );
        } catch (e) {
          if (kDebugMode) {
            debugPrint('SchoolAuthCloudService.refreshSession skipped: $e');
          }
          // Keep the existing token if it still carries school claims.
          if (!live()) return false;
          if (await hasSchoolClaims()) return live();
        }
        if (!live()) return false;
        if (await hasSchoolClaims()) return live();
      }

      if (!live()) return false;
      if (!forceRefresh && await hasSchoolClaims()) return live();

      // Session exists but school claims missing/stale — re-stamp metadata and
      // pull a fresh JWT (school-refresh-claims now returns new tokens).
      if (!live()) return false;
      if (SupabaseBootstrap.client.auth.currentSession != null) {
        final refreshed = await refreshAccessClaims(
          username: AuthService.currentUser?.username,
          schoolId: resolvedSchoolId(),
        );
        if (!live()) return false;
        if (refreshed.ok && await hasSchoolClaims()) return live();
      }

      // Last resort: school password still in memory from this browser session.
      if (!live()) return false;
      if (await _trySilentReLogin()) return live();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SchoolAuthCloudService.ensureValidSchoolJwt: $e');
      }
    }
    if (!live()) return false;
    return await hasSchoolClaims();
  }

  Future<bool> _currentSessionIsUsable() async {
    if (!await hasSchoolClaims()) return false;
    final session = SupabaseBootstrap.client.auth.currentSession;
    if (session == null) return false;
    return accessTokenIsFresh(session.expiresAt);
  }

  Future<bool> _trySilentReLogin() async {
    final user = AuthService.currentUser;
    if (user == null) return false;
    final pass = user.password.trim();
    if (pass.isEmpty || pass == AuthService.passwordRedactedMarker) {
      return false;
    }
    final result = await login(
      roleKey: user.roleKey,
      username: user.username,
      password: pass,
      schoolId: user.schoolId ?? AuthService.activeSchoolId,
    );
    return result.ok && await hasSchoolClaims();
  }

  /// Re-authenticate the current Admin/staff user, then confirm school JWT.
  Future<bool> reauthenticateWithPassword(String password) async {
    final user = AuthService.currentUser;
    if (user == null || password.trim().isEmpty) return false;
    final result = await login(
      roleKey: user.roleKey,
      username: user.username,
      password: password.trim(),
      schoolId: user.schoolId ?? AuthService.activeSchoolId,
    );
    return result.ok && await hasSchoolClaims();
  }

  Future<Map<String, dynamic>?> _invoke(
    String name,
    Map<String, dynamic> body,
  ) async {
    Future<Map<String, dynamic>?> once() async {
      final res = await SupabaseBootstrap.client.functions.invoke(
        name,
        body: body,
      );
      final data = res.data;
      if (data is Map) {
        return Map<String, dynamic>.from(data);
      }
      return null;
    }

    try {
      return await once();
    } on FunctionException {
      rethrow;
    } catch (_) {
      if (kIsWeb) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 600));
      return await once();
    }
  }

  Map<String, dynamic>? _detailsMap(Object? details) {
    if (details is Map) {
      return Map<String, dynamic>.from(details);
    }
    if (details is String) {
      final t = details.trim();
      if (t.startsWith('{')) {
        try {
          // ignore: avoid_dynamic_calls
          final decoded = t; // parsed below via regex fallbacks
          final codeMatch = RegExp(
            r'"code"\s*:\s*"([^"]+)"',
          ).firstMatch(decoded);
          final errMatch = RegExp(
            r'"error"\s*:\s*"([^"]+)"',
          ).firstMatch(decoded);
          if (codeMatch != null || errMatch != null) {
            return {
              if (codeMatch != null) 'code': codeMatch.group(1),
              if (errMatch != null) 'error': errMatch.group(1),
            };
          }
        } catch (_) {}
      }
    }
    return null;
  }

  String _mapFunctionsError(FunctionException e) {
    final mapped = _detailsMap(e.details);
    final code = mapped?['code']?.toString().trim();
    if (code != null && code.isNotEmpty && code != 'error') {
      return code;
    }
    final details = '${e.details}'.toLowerCase();
    if (details.contains('rate')) return 'rate_limited';
    if (details.contains('mail_not_configured') ||
        details.contains('mail_send')) {
      return 'mail_not_configured';
    }
    if (details.contains('school_blocked')) return 'school_inactive';
    if (details.contains('admin authentication') ||
        details.contains('admin sign-in')) {
      return 'denied';
    }
    if (details.contains('school')) return 'school_mismatch';
    if (details.contains('password')) return 'password_too_short';
    if (details.contains('role')) return 'role_mismatch';
    if (e.status == 401 || e.status == 403) return 'denied';
    if (e.status == 404) return 'cloud_required';
    return 'invalid';
  }

  String? _functionsErrorMessage(FunctionException e) {
    final mapped = _detailsMap(e.details);
    final err = mapped?['error']?.toString().trim();
    if (err != null && err.isNotEmpty) return err;
    final raw = '${e.details}'.trim();
    if (raw.isNotEmpty && raw.length < 240) return raw;
    return null;
  }

  Future<void> _attachSchoolLoginSession({
    required String refreshToken,
    String? accessToken,
  }) async {
    final recovered = (accessToken != null && accessToken.isNotEmpty)
        ? sessionJsonFromLoginTokens(
            accessToken: accessToken,
            refreshToken: refreshToken,
          )
        : null;
    if (recovered != null) {
      try {
        await SupabaseBootstrap.client.auth.recoverSession(recovered);
        return;
      } catch (_) {}
    }
    try {
      await SupabaseBootstrap.client.auth.setSession(
        refreshToken,
        accessToken: accessToken,
      );
    } catch (_) {
      try {
        await SupabaseBootstrap.client.auth.setSession(refreshToken);
      } catch (_) {}
    }
  }

  Future<SchoolAuthCloudResult> login({
    required String roleKey,
    required String username,
    required String password,
    String? schoolId,
    String? totp,
    String? loginDesk,
  }) async {
    if (!isAvailable) {
      return const SchoolAuthCloudResult(
        ok: false,
        errorCode: 'cloud_required',
      );
    }

    try {
      await SupabaseBootstrap.tryInitialize(deferAnonymousAuth: true);
      // Drop a previous cookie session so school-login uses the anon key,
      // not a stale JWT from another account on this browser.
      final existingSession = SupabaseBootstrap.client.auth.currentSession;
      if (shouldClearLocalAuthBeforeSchoolLogin(existingSession != null)) {
        try {
          await SupabaseBootstrap.client.auth
              .signOut(scope: SignOutScope.local)
              .timeout(const Duration(seconds: 2));
        } catch (_) {}
      }

      final data = await _invoke('school-login', {
        'username': username.trim(),
        'password': password,
        'roleKey': roleKey,
        if (schoolId != null && schoolId.trim().isNotEmpty)
          'schoolId': schoolId.trim().toUpperCase(),
        if (totp != null && totp.trim().isNotEmpty) 'totp': totp.trim(),
        if (loginDesk != null && loginDesk.trim().isNotEmpty)
          'loginDesk': loginDesk.trim().toLowerCase(),
      });

      if (data == null || data['error'] != null) {
        return SchoolAuthCloudResult(
          ok: false,
          errorCode: (data?['code'] as String?) ?? 'invalid',
          errorMessage: data?['error']?.toString(),
        );
      }

      final refreshToken = data['refresh_token'] as String?;
      final accessToken = data['access_token'] as String?;
      final profileMap = Map<String, dynamic>.from(data['profile'] as Map);
      if (refreshToken == null || refreshToken.isEmpty) {
        return const SchoolAuthCloudResult(
          ok: false,
          errorCode: 'invalid',
          errorMessage: 'Cloud login returned no session token.',
        );
      }

      // Prefer recoverSession from the school-login JWT so login does not wait
      // on Auth getUser(). Fall back to setSession if the token cannot be
      // attached locally. Do not turn a 200 school-login into "Invalid
      // credentials" — continue with the returned profile either way.
      await _attachSchoolLoginSession(
        refreshToken: refreshToken,
        accessToken: accessToken,
      );

      var claimsOk = await hasSchoolClaims();
      if (!claimsOk && (accessToken ?? '').isNotEmpty) {
        claimsOk = schoolClaimsArePresent(_claimsFromAccessToken(accessToken!));
      }
      if (!claimsOk) {
        try {
          await refreshAccessClaims(username: username.trim());
        } catch (_) {}
      }

      final profile = _userFromProfile(profileMap);
      AuthService.mergePersistedUser(profile);
      // The server is authoritative for staff roles: an empty list means the
      // roles were revoked, so it must overwrite any locally cached grants.
      final merged = AuthService.findUser(profile.username);
      if (merged != null) {
        merged.staffRoles = List<String>.from(profile.staffRoles);
        merged.staffPermissions = List<String>.from(profile.staffPermissions);
      }
      AuthService.setSession(merged ?? profile);
      // Heal session if auth doc lost roles but local/cloud teacher registry
      // still has administration staffRoles.
      final sessionUser = AuthService.currentUser;
      if (sessionUser != null &&
          sessionUser.roleKey == AuthService.roleTeacher &&
          sessionUser.staffRoles.isEmpty) {
        final record = TeacherRegistryService.instance.resolveForAuthUser(
          linkedTeacherId: sessionUser.linkedTeacherId,
          username: sessionUser.username,
          phone: sessionUser.phone,
          schoolId: sessionUser.schoolId,
        );
        if (record != null && record.staffRoles.isNotEmpty) {
          sessionUser.staffRoles = List<String>.from(record.staffRoles);
        }
      }
      _applyAccessScopeFromProfile(profileMap);
      _hydrateSchoolFromLogin(data['school'], profile.schoolId);
      final resolvedSchoolId = (schoolId != null && schoolId.trim().isNotEmpty)
          ? schoolId.trim().toUpperCase()
          : profile.schoolId?.trim().toUpperCase();
      if (resolvedSchoolId != null && resolvedSchoolId.isNotEmpty) {
        AuthService.applySchoolContext(resolvedSchoolId);
      }

      return SchoolAuthCloudResult(ok: true, profile: profile);
    } on FunctionException catch (e) {
      if (kDebugMode) {
        debugPrint('SchoolAuthCloudService.login: ${e.status} ${e.details}');
      }
      return SchoolAuthCloudResult(
        ok: false,
        errorCode: _mapFunctionsError(e),
        errorMessage: _functionsErrorMessage(e),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SchoolAuthCloudService.login failed: $e');
      }
      final text = e.toString().toLowerCase();
      if (text.contains('not-found') ||
          text.contains('not found') ||
          text.contains('unavailable') ||
          text.contains('failed host lookup') ||
          text.contains('network')) {
        return SchoolAuthCloudResult(
          ok: false,
          errorCode: 'cloud_required',
          errorMessage: e.toString(),
        );
      }
      return SchoolAuthCloudResult(
        ok: false,
        errorCode: 'invalid',
        errorMessage: e.toString(),
      );
    }
  }

  Future<SchoolAuthCloudResult> changePassword({
    required String newPassword,
    String? currentPassword,
    String? username,
  }) async {
    if (!isAvailable) {
      return const SchoolAuthCloudResult(
        ok: false,
        errorCode: 'cloud_required',
      );
    }
    try {
      final data = await _invoke('school-change-password', {
        'newPassword': newPassword,
        'currentPassword': ?currentPassword,
        'username': ?username,
      });
      if (data == null || data['error'] != null) {
        return SchoolAuthCloudResult(
          ok: false,
          errorCode: (data?['code'] as String?) ?? 'invalid',
        );
      }
      return const SchoolAuthCloudResult(ok: true);
    } on FunctionException catch (e) {
      return SchoolAuthCloudResult(ok: false, errorCode: _mapFunctionsError(e));
    } catch (_) {
      return const SchoolAuthCloudResult(ok: false, errorCode: 'invalid');
    }
  }

  /// Student portal forgot-password: queue a request for school admin (no JWT).
  Future<SchoolAuthCloudResult> requestStudentPasswordReset({
    required String schoolId,
    required String identifier,
    String? studentId,
    String? studentName,
    String? username,
    String? dateOfBirth,
  }) async {
    if (!isAvailable) {
      return const SchoolAuthCloudResult(
        ok: false,
        errorCode: 'cloud_required',
      );
    }
    try {
      await SupabaseBootstrap.tryInitialize(deferAnonymousAuth: true);
      final data = await _invoke('school-request-student-password-reset', {
        'schoolId': schoolId.trim().toUpperCase(),
        'identifier': identifier.trim(),
        if (studentId != null && studentId.trim().isNotEmpty)
          'studentId': studentId.trim().toUpperCase(),
        if (studentName != null && studentName.trim().isNotEmpty)
          'studentName': studentName.trim(),
        if (username != null && username.trim().isNotEmpty)
          'username': username.trim().toLowerCase(),
        if (dateOfBirth != null && dateOfBirth.trim().isNotEmpty)
          'dateOfBirth': dateOfBirth.trim(),
      });
      if (data == null || data['error'] != null) {
        return SchoolAuthCloudResult(
          ok: false,
          errorCode: (data?['code'] as String?) ?? 'invalid',
          errorMessage: data?['error']?.toString(),
        );
      }
      return SchoolAuthCloudResult(
        ok: true,
        applicationId: data['id']?.toString(),
      );
    } on FunctionException catch (e) {
      return SchoolAuthCloudResult(
        ok: false,
        errorCode: _mapFunctionsError(e),
        errorMessage: _functionsErrorMessage(e),
      );
    } catch (_) {
      return const SchoolAuthCloudResult(ok: false, errorCode: 'invalid');
    }
  }

  Future<SchoolAuthCloudResult> inviteParentEmail({
    required String schoolId,
    required String email,
    required String studentId,
    required String studentName,
    String? schoolName,
    required DateTime dateOfBirth,
    required String message,
    String? html,
  }) async {
    if (!isAvailable) {
      return const SchoolAuthCloudResult(
        ok: false,
        errorCode: 'cloud_required',
      );
    }
    try {
      await SupabaseBootstrap.tryInitialize(deferAnonymousAuth: true);
      final data = await _invoke('school-invite-parent', {
        'schoolId': schoolId.trim().toUpperCase(),
        'email': email.trim(),
        'studentId': studentId.trim().toUpperCase(),
        'studentName': studentName.trim(),
        if ((schoolName ?? '').trim().isNotEmpty)
          'schoolName': schoolName!.trim(),
        'dateOfBirth':
            '${dateOfBirth.year.toString().padLeft(4, '0')}-'
            '${dateOfBirth.month.toString().padLeft(2, '0')}-'
            '${dateOfBirth.day.toString().padLeft(2, '0')}',
        'message': message,
        if ((html ?? '').trim().isNotEmpty) 'html': html!.trim(),
      });
      if (data == null || data['error'] != null) {
        return SchoolAuthCloudResult(
          ok: false,
          errorCode: (data?['code'] as String?) ?? 'invalid',
          errorMessage: data?['error']?.toString(),
        );
      }
      return const SchoolAuthCloudResult(ok: true);
    } on FunctionException catch (e) {
      return SchoolAuthCloudResult(
        ok: false,
        errorCode: _mapFunctionsError(e),
        errorMessage: _functionsErrorMessage(e),
      );
    } catch (_) {
      return const SchoolAuthCloudResult(ok: false, errorCode: 'invalid');
    }
  }

  Future<SchoolAuthCloudResult> requestPasswordReset({
    required String schoolId,
    required String email,
    String? roleKey,
  }) async {
    if (!isAvailable) {
      return const SchoolAuthCloudResult(
        ok: false,
        errorCode: 'cloud_required',
      );
    }
    try {
      await SupabaseBootstrap.tryInitialize(deferAnonymousAuth: true);
      final data = await _invoke('school-request-password-reset', {
        'schoolId': schoolId.trim().toUpperCase(),
        'email': email.trim(),
        if (roleKey != null && roleKey.trim().isNotEmpty) 'roleKey': roleKey,
      });
      if (data == null || data['error'] != null) {
        return SchoolAuthCloudResult(
          ok: false,
          errorCode: (data?['code'] as String?) ?? 'invalid',
          errorMessage: data?['error']?.toString(),
        );
      }
      return SchoolAuthCloudResult(ok: true, via: data['via']?.toString());
    } on FunctionException catch (e) {
      return SchoolAuthCloudResult(
        ok: false,
        errorCode: _mapFunctionsError(e),
        errorMessage: _functionsErrorMessage(e),
      );
    } catch (_) {
      return const SchoolAuthCloudResult(ok: false, errorCode: 'invalid');
    }
  }

  Future<SchoolAuthCloudResult> confirmPasswordReset({
    required String schoolId,
    required String email,
    required String code,
    required String newPassword,
    String? roleKey,
  }) async {
    if (!isAvailable) {
      return const SchoolAuthCloudResult(
        ok: false,
        errorCode: 'cloud_required',
      );
    }
    try {
      await SupabaseBootstrap.tryInitialize(deferAnonymousAuth: true);
      final data = await _invoke('school-confirm-password-reset', {
        'schoolId': schoolId.trim().toUpperCase(),
        'email': email.trim(),
        'code': code.trim(),
        'newPassword': newPassword,
        if (roleKey != null && roleKey.trim().isNotEmpty) 'roleKey': roleKey,
      });
      if (data == null || data['error'] != null) {
        return SchoolAuthCloudResult(
          ok: false,
          errorCode: (data?['code'] as String?) ?? 'invalid',
          errorMessage: data?['error']?.toString(),
        );
      }
      return const SchoolAuthCloudResult(ok: true);
    } on FunctionException catch (e) {
      return SchoolAuthCloudResult(
        ok: false,
        errorCode: _mapFunctionsError(e),
        errorMessage: _functionsErrorMessage(e),
      );
    } catch (_) {
      return const SchoolAuthCloudResult(ok: false, errorCode: 'invalid');
    }
  }

  Future<SchoolAuthCloudResult> registerParent({
    required RegisteredUser user,
    required String password,
    List<ParentChildRegistration> children = const [],
  }) async {
    if (!isAvailable) {
      return const SchoolAuthCloudResult(
        ok: false,
        errorCode: 'cloud_required',
      );
    }
    try {
      final data = await _invoke('school-register-parent', {
        'username': user.username,
        'password': password,
        'schoolId': user.schoolId,
        'email': user.email,
        'phone': user.phone,
        'fullName': user.fullName,
        'children': children
            .map(
              (child) => {
                'studentId': child.studentId,
                'dateOfBirth':
                    '${child.dateOfBirth.year.toString().padLeft(4, '0')}-'
                    '${child.dateOfBirth.month.toString().padLeft(2, '0')}-'
                    '${child.dateOfBirth.day.toString().padLeft(2, '0')}',
                'relationship': child.relationship.name,
                'hasMedicalCondition': child.hasMedicalCondition,
                if (child.medicalConditionDetails != null)
                  'medicalConditionDetails': child.medicalConditionDetails,
                if (child.otherMedicalInfo != null)
                  'otherMedicalInfo': child.otherMedicalInfo,
              },
            )
            .toList(),
      });
      if (data == null || data['error'] != null) {
        return SchoolAuthCloudResult(
          ok: false,
          errorCode: (data?['code'] as String?) ?? 'invalid',
        );
      }
      return const SchoolAuthCloudResult(ok: true);
    } on FunctionException catch (e) {
      return SchoolAuthCloudResult(ok: false, errorCode: _mapFunctionsError(e));
    } catch (_) {
      return const SchoolAuthCloudResult(ok: false, errorCode: 'invalid');
    }
  }

  /// Public (no school JWT) admission application. Rate-limited on the server.
  Future<SchoolAuthCloudResult> submitApplication({
    required String schoolId,
    required String fullName,
    String gradeApplying = '',
    String guardianName = '',
    String guardianPhone = '',
    String guardianEmail = '',
    String previousSchool = '',
    DateTime? dateOfBirth,
    String lastGradeCompleted = '',
    double? previousAverage,
    String? gender,
    String nationality = '',
    String homeLanguage = '',
    String homeAddress = '',
    String city = '',
    String studentNationalId = '',
    String parentNationalId = '',
    String parentRelationship = '',
    String secondGuardianName = '',
    String secondGuardianPhone = '',
    String specialNeedsNotes = '',
    String siblingAtSchool = '',
    List<String> extraPrograms = const [],
    String programNotes = '',
    bool vaccinationUpToDate = false,
    List<Map<String, dynamic>> documents = const [],
  }) async {
    if (!isAvailable) {
      return const SchoolAuthCloudResult(
        ok: false,
        errorCode: 'cloud_required',
        errorMessage: 'Cloud is not available on this device.',
      );
    }
    try {
      await SupabaseBootstrap.tryInitialize(deferAnonymousAuth: true);
      final data = await _invoke('school-submit-application', {
        'schoolId': schoolId.trim().toUpperCase(),
        'fullName': fullName.trim(),
        'gradeApplying': gradeApplying.trim(),
        'guardianName': guardianName.trim(),
        'guardianPhone': guardianPhone.trim(),
        'guardianEmail': guardianEmail.trim(),
        'previousSchool': previousSchool.trim(),
        'lastGradeCompleted': lastGradeCompleted.trim(),
        if (previousAverage != null) 'previousAverage': previousAverage,
        if (gender != null && gender.trim().isNotEmpty) 'gender': gender.trim(),
        'nationality': nationality.trim(),
        'homeLanguage': homeLanguage.trim(),
        'homeAddress': homeAddress.trim(),
        'city': city.trim(),
        'studentNationalId': studentNationalId.trim(),
        'parentNationalId': parentNationalId.trim(),
        'parentRelationship': parentRelationship.trim(),
        'secondGuardianName': secondGuardianName.trim(),
        'secondGuardianPhone': secondGuardianPhone.trim(),
        'specialNeedsNotes': specialNeedsNotes.trim(),
        'siblingAtSchool': siblingAtSchool.trim(),
        'extraPrograms': extraPrograms,
        'programNotes': programNotes.trim(),
        'vaccinationUpToDate': vaccinationUpToDate,
        if (documents.isNotEmpty) 'documents': documents,
        if (dateOfBirth != null)
          'dateOfBirth':
              '${dateOfBirth.year.toString().padLeft(4, '0')}-'
              '${dateOfBirth.month.toString().padLeft(2, '0')}-'
              '${dateOfBirth.day.toString().padLeft(2, '0')}',
      });
      if (data == null || data['error'] != null) {
        return SchoolAuthCloudResult(
          ok: false,
          errorCode: (data?['code'] as String?) ?? 'invalid',
          errorMessage: data?['error']?.toString(),
        );
      }
      return SchoolAuthCloudResult(
        ok: true,
        applicationId: data['id']?.toString(),
      );
    } on FunctionException catch (e) {
      return SchoolAuthCloudResult(
        ok: false,
        errorCode: _mapFunctionsError(e),
        errorMessage: _functionsErrorMessage(e),
      );
    } catch (e) {
      return SchoolAuthCloudResult(
        ok: false,
        errorCode: 'invalid',
        errorMessage: e.toString(),
      );
    }
  }

  /// Permanently removes a school login so the phone/username can be reused.
  Future<SchoolAuthCloudResult> deleteAccount({
    required String username,
    required String schoolId,
  }) async {
    if (!isAvailable) {
      return const SchoolAuthCloudResult(
        ok: false,
        errorCode: 'cloud_required',
      );
    }
    try {
      await SupabaseBootstrap.tryInitialize(deferAnonymousAuth: true);
      try {
        await SupabaseBootstrap.client.auth.refreshSession();
      } catch (_) {}

      final data = await _invoke('school-delete-account', {
        'username': username.trim().toLowerCase(),
        'schoolId': schoolId.trim().toUpperCase(),
      });
      if (data == null || data['error'] != null) {
        return SchoolAuthCloudResult(
          ok: false,
          errorCode: (data?['code'] as String?) ?? 'invalid',
          errorMessage: data?['error']?.toString(),
        );
      }
      return const SchoolAuthCloudResult(ok: true);
    } on FunctionException catch (e) {
      if (kDebugMode) {
        debugPrint(
          'SchoolAuthCloudService.deleteAccount: ${e.status} ${e.details}',
        );
      }
      return SchoolAuthCloudResult(
        ok: false,
        errorCode: _mapFunctionsError(e),
        errorMessage: _functionsErrorMessage(e),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SchoolAuthCloudService.deleteAccount failed: $e');
      }
      return SchoolAuthCloudResult(
        ok: false,
        errorCode: 'invalid',
        errorMessage: e.toString(),
      );
    }
  }

  /// Service-role registry upsert (bypasses client RLS mismatches).
  Future<SchoolAuthCloudResult> upsertRegistryRecord({
    required String collection,
    required Map<String, dynamic> record,
    String? schoolId,
    String? docId,
  }) async {
    return upsertRegistryBatch(
      collection: collection,
      schoolId: schoolId,
      records: [record],
      docId: docId,
    );
  }

  /// Batch service-role registry upsert (one or many rows).
  Future<SchoolAuthCloudResult> upsertRegistryBatch({
    required String collection,
    required List<Map<String, dynamic>> records,
    String? schoolId,
    String? docId,
  }) async {
    if (!isAvailable) {
      return const SchoolAuthCloudResult(
        ok: false,
        errorCode: 'cloud_required',
      );
    }
    if (records.isEmpty) {
      return const SchoolAuthCloudResult(ok: true);
    }
    final sid =
        (schoolId ??
                records.first['schoolId']?.toString() ??
                AuthService.activeSchoolId ??
                '')
            .trim()
            .toUpperCase();
    if (sid.isEmpty) {
      return const SchoolAuthCloudResult(
        ok: false,
        errorCode: 'invalid',
        errorMessage: 'schoolId is required',
      );
    }
    try {
      await SupabaseBootstrap.tryInitialize(deferAnonymousAuth: true);
      // Do not refresh a still-valid token: that can drop school claims and
      // make every registry upsert wait in the outbox.
      await ensureValidSchoolJwt();

      final payload = records
          .map(
            (r) => Map<String, dynamic>.from(r)
              ..remove('_docId')
              ..remove('initialPassword'),
          )
          .toList();
      final data = await _invoke('school-upsert-registry', {
        'collection': collection,
        'schoolId': sid,
        'records': payload,
        if (docId != null && docId.trim().isNotEmpty) 'docId': docId.trim(),
      });
      if (data == null || data['error'] != null) {
        return SchoolAuthCloudResult(
          ok: false,
          errorCode: (data?['code'] as String?) ?? 'invalid',
          errorMessage: data?['error']?.toString(),
        );
      }
      return const SchoolAuthCloudResult(ok: true);
    } on FunctionException catch (e) {
      if (kDebugMode) {
        debugPrint(
          'SchoolAuthCloudService.upsertRegistryBatch: ${e.status} ${e.details}',
        );
      }
      return SchoolAuthCloudResult(
        ok: false,
        errorCode: _mapFunctionsError(e),
        errorMessage: _functionsErrorMessage(e),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SchoolAuthCloudService.upsertRegistryBatch failed: $e');
      }
      return SchoolAuthCloudResult(
        ok: false,
        errorCode: 'invalid',
        errorMessage: e.toString(),
      );
    }
  }

  /// Publishes one class timetable with a service-role write after the
  /// homeroom / leadership check. Direct PostgREST upserts are `write_denied`
  /// when JWT class spelling does not match the roster name.
  Future<SchoolAuthCloudResult> upsertClassTimetable({
    required String docId,
    required Map<String, dynamic> record,
  }) async {
    if (!isAvailable) {
      return const SchoolAuthCloudResult(
        ok: false,
        errorCode: 'cloud_required',
      );
    }
    final sid =
        (record['schoolId']?.toString() ??
                AuthService.activeSchoolId ??
                resolvedSchoolId() ??
                '')
            .trim()
            .toUpperCase();
    if (sid.isEmpty || docId.trim().isEmpty) {
      return const SchoolAuthCloudResult(ok: false, errorCode: 'invalid');
    }
    try {
      await SupabaseBootstrap.tryInitialize(deferAnonymousAuth: true);
      await ensureValidSchoolJwt();
      final payload = Map<String, dynamic>.from(record);
      payload['schoolId'] = sid;
      payload.remove('_docId');
      final data = await _invoke('school-upsert-class-timetable', {
        'schoolId': sid,
        'docId': docId.trim(),
        'record': payload,
      });
      if (data == null || data['error'] != null || data['ok'] != true) {
        return SchoolAuthCloudResult(
          ok: false,
          errorCode: (data?['code'] as String?) ?? 'invalid',
          errorMessage: data?['error']?.toString(),
        );
      }
      return const SchoolAuthCloudResult(ok: true);
    } on FunctionException catch (e) {
      return SchoolAuthCloudResult(
        ok: false,
        errorCode: _mapFunctionsError(e),
        errorMessage: _functionsErrorMessage(e),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SchoolAuthCloudService.upsertClassTimetable: $e');
      }
      return SchoolAuthCloudResult(
        ok: false,
        errorCode: 'invalid',
        errorMessage: e.toString(),
      );
    }
  }

  /// Saves a new sign-in password for an existing school account.
  /// Returns the password only after the server accepts it.
  Future<({String? password, String? error})> issueTemporaryPassword({
    required RegisteredUser user,
  }) async {
    final password = AuthService.generateTempPassword();
    user.mustChangePassword = true;
    final result = await upsertAccount(
      user: user,
      password: password,
      replacePassword: true,
    );
    if (!result.ok) {
      return (
        password: null,
        error: result.errorMessage?.trim().isNotEmpty == true
            ? result.errorMessage
            : 'Could not save the new password. Stay signed in as Admin and try again.',
      );
    }
    return (password: password, error: null);
  }

  Future<SchoolAuthCloudResult> upsertAccount({
    required RegisteredUser user,
    String? password,
    bool replacePassword = false,
    List<String>? staffRoles,
    List<String>? staffPermissions,
    Map<String, dynamic>? teacherRecord,
  }) async {
    if (!isAvailable) {
      return const SchoolAuthCloudResult(
        ok: false,
        errorCode: 'cloud_required',
      );
    }
    return _upsertAccountOnce(
      user: user,
      password: password,
      replacePassword: replacePassword,
      staffRoles: staffRoles,
      staffPermissions: staffPermissions,
      teacherRecord: teacherRecord,
      allowAuthRetry: true,
    );
  }

  Future<SchoolAuthCloudResult> _upsertAccountOnce({
    required RegisteredUser user,
    String? password,
    bool replacePassword = false,
    List<String>? staffRoles,
    List<String>? staffPermissions,
    Map<String, dynamic>? teacherRecord,
    required bool allowAuthRetry,
  }) async {
    try {
      await SupabaseBootstrap.tryInitialize(deferAnonymousAuth: true);
      if (!await ensureValidSchoolJwt()) {
        return const SchoolAuthCloudResult(
          ok: false,
          errorCode: 'denied',
          errorMessage:
              'Cloud session expired. Enter your Admin password to continue, then try again.',
        );
      }

      final teacherPayload = teacherRecord == null
          ? null
          : (Map<String, dynamic>.from(teacherRecord)
              ..remove('initialPassword')
              ..remove('_docId'));
      // Only send staffRoles when the caller explicitly passes them. Profile
      // syncs must not wipe administration roles with an empty list.
      final body = {
        'username': user.username,
        'roleKey': user.roleKey,
        'schoolId': (user.schoolId ?? AuthService.activeSchoolId ?? '')
            .trim()
            .toUpperCase(),
        if (user.email != null && user.email!.trim().isNotEmpty)
          'email': user.email!.trim(),
        if (user.phone != null && user.phone!.trim().isNotEmpty)
          'phone': user.phone,
        if (user.fullName != null && user.fullName!.trim().isNotEmpty)
          'fullName': user.fullName,
        // Omit empty lists so the server keeps stored parent/child links.
        if (user.linkedStudentIds.isNotEmpty)
          'linkedStudentIds': user.linkedStudentIds,
        if (user.linkedTeacherId != null &&
            user.linkedTeacherId!.trim().isNotEmpty)
          'linkedTeacherId': user.linkedTeacherId,
        if (user.linkedAdminId != null &&
            user.linkedAdminId!.trim().isNotEmpty)
          'linkedAdminId': user.linkedAdminId,
        if (user.linkedDriverId != null &&
            user.linkedDriverId!.trim().isNotEmpty)
          'linkedDriverId': user.linkedDriverId,
        if (user.linkedStudentId != null &&
            user.linkedStudentId!.trim().isNotEmpty)
          'linkedStudentId': user.linkedStudentId,
        'mustChangePassword': user.mustChangePassword,
        if (password != null && password.isNotEmpty) 'password': password,
        if (replacePassword) 'replacePassword': true,
        if (staffRoles != null) 'staffRoles': staffRoles,
        if (staffPermissions != null) 'staffPermissions': staffPermissions,
        if (teacherPayload != null) 'teacherRecord': teacherPayload,
      };

      final data = await _invoke('school-upsert-account', body);
      if (data == null || data['error'] != null) {
        final err = data?['error']?.toString() ?? '';
        if (allowAuthRetry && _looksLikeJwtFailure(err)) {
          if (await ensureValidSchoolJwt()) {
            return _upsertAccountOnce(
              user: user,
              password: password,
              replacePassword: replacePassword,
              staffRoles: staffRoles,
              staffPermissions: staffPermissions,
              teacherRecord: teacherRecord,
              allowAuthRetry: false,
            );
          }
        }
        return SchoolAuthCloudResult(
          ok: false,
          errorCode: (data?['code'] as String?) ?? 'invalid',
          errorMessage: data?['error']?.toString(),
        );
      }
      return SchoolAuthCloudResult(
        ok: true,
        teacherSynced: data['teacherSynced'] == true,
      );
    } on FunctionException catch (e) {
      if (kDebugMode) {
        debugPrint(
          'SchoolAuthCloudService.upsertAccount: ${e.status} ${e.details}',
        );
      }
      final msg = _functionsErrorMessage(e) ?? '';
      // 403 here is "this role cannot write that account", not an expired
      // token. Refreshing on it drops school claims and the next insert
      // fails row-level security.
      if (allowAuthRetry &&
          e.status != 403 &&
          (e.status == 401 || _looksLikeJwtFailure(msg))) {
        if (await ensureValidSchoolJwt()) {
          return _upsertAccountOnce(
            user: user,
            password: password,
            replacePassword: replacePassword,
            staffRoles: staffRoles,
            staffPermissions: staffPermissions,
            teacherRecord: teacherRecord,
            allowAuthRetry: false,
          );
        }
      }
      return SchoolAuthCloudResult(
        ok: false,
        errorCode: _mapFunctionsError(e),
        errorMessage: _functionsErrorMessage(e),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SchoolAuthCloudService.upsertAccount failed: $e');
      }
      return SchoolAuthCloudResult(
        ok: false,
        errorCode: 'invalid',
        errorMessage: e.toString(),
      );
    }
  }

  bool _looksLikeJwtFailure(String message) {
    final t = message.toLowerCase();
    return t.contains('jwt') ||
        t.contains('sign in') ||
        t.contains('authentication') ||
        t.contains('expired') ||
        t.contains('missing sub') ||
        t.contains('cloud session');
  }

  Future<void> signOutCloud() async {
    await SupabaseBootstrap.signOutCloud();
  }

  /// Fill empty app_metadata fields from the access-token payload.
  ///
  /// Session restore used to copy JWT claims only when role/school/username
  /// were missing. `staffRoles: []` in app_metadata then hid the real roles
  /// still sitting on the JWT, and refresh sent administration staff to
  /// Classroom.
  @visibleForTesting
  static Map<String, dynamic> overlaySchoolClaims(
    Map<String, dynamic> appMetadata,
    Map<String, dynamic> jwtClaims,
  ) {
    final claims = Map<String, dynamic>.from(appMetadata);
    jwtClaims.forEach((key, value) {
      if (value == null) return;
      final existing = claims[key];
      if (existing == null || '$existing'.trim().isEmpty) {
        claims[key] = value;
        return;
      }
      if (existing is List && existing.isEmpty) {
        claims[key] = value;
      }
    });
    return claims;
  }

  @visibleForTesting
  static List<String> stringListFrom(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .map((e) => e.toString())
        .where((e) => e.trim().isNotEmpty)
        .toList();
  }

  /// Rebuild the signed-in user from school JWT claims, including staffRoles.
  @visibleForTesting
  static RegisteredUser sessionUserFromClaims({
    required Map<String, dynamic> claims,
    RegisteredUser? existing,
  }) {
    final role = '${claims['role'] ?? ''}'.trim();
    final schoolId = '${claims['schoolId'] ?? claims['school_id'] ?? ''}'
        .trim();
    final username = '${claims['username'] ?? ''}'.trim();
    final staffRoles = StaffRoles.staffRolesFrom(claims['staffRoles']);
    final permissions = stringListFrom(claims['permissions']).isNotEmpty
        ? stringListFrom(claims['permissions'])
        : stringListFrom(claims['staffPermissions']);
    String? claimString(String key) {
      final value = '${claims[key] ?? ''}'.trim();
      return value.isEmpty ? null : value;
    }

    final claimLinkedIds = stringListFrom(claims['linkedStudentIds']);
    return RegisteredUser(
      username: username,
      password: '',
      roleKey: role,
      schoolId: schoolId.isEmpty ? null : schoolId,
      linkedStudentId:
          claimString('linkedStudentId') ?? existing?.linkedStudentId,
      linkedTeacherId:
          claimString('linkedTeacherId') ?? existing?.linkedTeacherId,
      linkedDriverId: claimString('linkedDriverId') ?? existing?.linkedDriverId,
      email: existing?.email,
      phone: existing?.phone,
      fullName: existing?.fullName,
      linkedStudentIds: claimLinkedIds.isNotEmpty
          ? claimLinkedIds
          : (existing?.linkedStudentIds ?? const []),
      linkedAdminId: existing?.linkedAdminId,
      mustChangePassword: existing?.mustChangePassword ?? false,
      staffRoles: staffRoles.isNotEmpty
          ? staffRoles
          : (existing?.staffRoles ?? const []),
      staffPermissions: permissions.isNotEmpty
          ? permissions
          : (existing?.staffPermissions ?? const []),
    );
  }

  /// Restore AuthService session from Supabase Auth app_metadata.
  Future<bool> restoreFromFirebaseAuth() async {
    if (!isAvailable) return false;
    final user = SupabaseBootstrap.client.auth.currentUser;
    if (user == null) return false;

    try {
      var claims = Map<String, dynamic>.from(user.appMetadata);
      final session = SupabaseBootstrap.client.auth.currentSession;
      if (session != null) {
        claims = overlaySchoolClaims(
          claims,
          _claimsFromAccessToken(session.accessToken),
        );
      }
      final role = '${claims['role'] ?? ''}'.trim();
      final schoolId = '${claims['schoolId'] ?? claims['school_id'] ?? ''}'
          .trim();
      final username = '${claims['username'] ?? ''}'.trim();
      if (role.isEmpty || schoolId.isEmpty || username.isEmpty) return false;

      final existing = AuthService.findUser(username);
      final profile = sessionUserFromClaims(claims: claims, existing: existing);
      final claimLinkedIds = stringListFrom(claims['linkedStudentIds']);
      AuthService.mergePersistedUser(profile);
      AuthService.applyCloudAccessScope(
        linkedClassNames: stringListFrom(claims['linkedClassNames']),
        linkedStudentNames: stringListFrom(claims['linkedStudentNames']),
        assignedClassNames: stringListFrom(claims['assignedClassNames']),
        linkedStudentIds: claimLinkedIds,
      );
      if (SchoolRegistryService.instance.lookup(schoolId) == null) {
        _hydrateSchoolFromLogin({
          'id': schoolId,
          'name': (claims['schoolName'] as String?)?.trim().isNotEmpty == true
              ? claims['schoolName']
              : schoolId,
          'status': 'active',
        }, schoolId);
      }
      return AuthService.restoreSession(username, schoolId: schoolId);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SchoolAuthCloudService.restoreFromFirebaseAuth: $e');
      }
      return false;
    }
  }

  /// A still-valid school token must not be replaced. `school-refresh-claims`
  /// signs in again and rotates the session. Doing that on every teacher
  /// pull minted a second and third token during login, and the presence
  /// heartbeat then posted against a session the row policy rejected.
  @visibleForTesting
  static bool shouldSkipClaimRefresh({
    required bool force,
    required bool refreshingSelf,
    required bool tokenMayWrite,
  }) {
    return !force && refreshingSelf && tokenMayWrite;
  }

  Future<SchoolAuthCloudResult> refreshAccessClaims({
    String? username,
    String? schoolId,
    bool force = false,
  }) async {
    if (!isAvailable) {
      return const SchoolAuthCloudResult(
        ok: false,
        errorCode: 'cloud_required',
      );
    }
    final target = username?.trim().toLowerCase() ?? '';
    final self = AuthService.currentUser?.username.trim().toLowerCase() ?? '';
    final refreshingSelf =
        target.isEmpty || (self.isNotEmpty && target == self);
    if (shouldSkipClaimRefresh(
      force: force,
      refreshingSelf: refreshingSelf,
      tokenMayWrite: accessTokenMayWriteAppDocuments(),
    )) {
      return const SchoolAuthCloudResult(ok: true);
    }
    try {
      final sid = (schoolId ?? resolvedSchoolId() ?? '').trim().toUpperCase();
      final data = await _invoke('school-refresh-claims', {
        if (username != null && username.trim().isNotEmpty)
          'username': username.trim(),
        if (sid.isNotEmpty) 'schoolId': sid,
      });
      if (data == null || data['error'] != null) {
        return SchoolAuthCloudResult(
          ok: false,
          errorCode: (data?['code'] as String?) ?? 'invalid',
        );
      }
      final refresh = data['refresh_token'] as String?;
      final access = data['access_token'] as String?;
      if (refresh != null && refresh.isNotEmpty) {
        await _attachSchoolLoginSession(
          refreshToken: refresh,
          accessToken: access,
        );
      } else {
        // Metadata was updated server-side without a new refresh_token — pull
        // the updated app_metadata into the current JWT.
        try {
          await SupabaseBootstrap.client.auth.refreshSession();
        } catch (_) {}
      }
      if (!await hasSchoolClaims()) {
        try {
          await SupabaseBootstrap.client.auth.refreshSession();
        } catch (_) {}
      }
      final profileMap = data['profile'] is Map
          ? Map<String, dynamic>.from(data['profile'] as Map)
          : <String, dynamic>{};
      if (profileMap.isNotEmpty) {
        _applyAccessScopeFromProfile(profileMap);
        final profile = _userFromProfile(profileMap);
        AuthService.mergePersistedUser(profile);
      }
      return SchoolAuthCloudResult(
        ok: true,
        profile: profileMap.isEmpty ? null : _userFromProfile(profileMap),
      );
    } on FunctionException catch (e) {
      return SchoolAuthCloudResult(ok: false, errorCode: _mapFunctionsError(e));
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SchoolAuthCloudService.refreshAccessClaims: $e');
      }
      return const SchoolAuthCloudResult(ok: false, errorCode: 'invalid');
    }
  }

  void _applyAccessScopeFromProfile(Map<String, dynamic> profileMap) {
    AuthService.applyCloudAccessScope(
      linkedClassNames: _stringList(profileMap['linkedClassNames']),
      linkedStudentNames: _stringList(profileMap['linkedStudentNames']),
      assignedClassNames: _stringList(profileMap['assignedClassNames']),
      linkedStudentIds: _stringList(profileMap['linkedStudentIds']),
    );
  }

  void _hydrateSchoolFromLogin(dynamic raw, String? fallbackSchoolId) {
    try {
      Map<String, dynamic>? map;
      if (raw is Map) {
        map = Map<String, dynamic>.from(raw);
      } else if (fallbackSchoolId != null &&
          fallbackSchoolId.trim().isNotEmpty) {
        map = {
          'id': fallbackSchoolId.trim().toUpperCase(),
          'name': fallbackSchoolId.trim().toUpperCase(),
          'status': 'active',
        };
      }
      if (map == null) return;
      final id =
          (map['id'] as String?)?.trim().toUpperCase() ??
          fallbackSchoolId?.trim().toUpperCase();
      if (id == null || id.isEmpty) return;
      map['id'] = id;
      final school = AppDataMaps.schoolFromMap(map);
      SchoolRegistryService.instance.upsertSchool(school);
      // Persist so the next open of this browser still knows the school.
      // ignore: discarded_futures
      SchoolRegistryPersistenceService.instance.saveFromService(
        pushCloud: false,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('SchoolAuthCloudService._hydrateSchoolFromLogin: $e');
      }
    }
  }

  List<String> _stringList(dynamic raw) => stringListFrom(raw);

  RegisteredUser _userFromProfile(Map<String, dynamic> map) {
    return RegisteredUser(
      username: map['username'] as String,
      password: '',
      roleKey: map['roleKey'] as String,
      email: map['email'] as String?,
      phone: map['phone'] as String?,
      schoolId: map['schoolId'] as String?,
      fullName: map['fullName'] as String?,
      linkedStudentIds:
          (map['linkedStudentIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      linkedTeacherId: map['linkedTeacherId'] as String?,
      linkedAdminId: map['linkedAdminId'] as String?,
      linkedDriverId: map['linkedDriverId'] as String?,
      linkedStudentId: map['linkedStudentId'] as String?,
      mustChangePassword: map['mustChangePassword'] as bool? ?? false,
      staffRoles:
          (map['staffRoles'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      staffPermissions:
          (map['staffPermissions'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          (map['permissions'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
    );
  }
}
