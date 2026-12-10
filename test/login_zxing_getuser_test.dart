import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:mayabela/services/school_auth_cloud_service.dart';

void main() {
  String unsignedJwt(Map<String, dynamic> payload) {
    String encode(Map<String, dynamic> map) =>
        base64Url.encode(utf8.encode(jsonEncode(map))).replaceAll('=', '');
    return '${encode({'alg': 'none'})}.${encode(payload)}.sig';
  }

  Map<String, dynamic> schoolPayload({
    required String sub,
    required String schoolId,
    required String appRole,
    String jwtRole = 'authenticated',
    int? iat,
    int? exp,
  }) {
    final now = 1_700_000_000;
    return {
      'sub': sub,
      'aud': 'authenticated',
      'role': jwtRole,
      'email': '$appRole@$schoolId.example',
      'iat': iat ?? now,
      'exp': exp ?? now + 3600,
      'app_metadata': {'role': appRole, 'schoolId': schoolId},
      'user_metadata': {'username': '$appRole.user'},
    };
  }

  test(
    'login HTML does not download zxing; scanner still loads it on demand',
    () {
      final html = File('web/index.html').readAsStringSync();
      expect(html, isNot(contains('src="zxing.min.js"')));
      expect(html, isNot(contains('id="mobile-scanner-barcode-reader"')));

      final loader = File(
        'lib/widgets/web_camera_preview_web.dart',
      ).readAsStringSync();
      expect(loader, contains("const _zxingScriptUrl = 'zxing.min.js'"));
      expect(loader, contains('script#\$_zxingScriptId'));
      expect(loader, contains('prepareWebQrScanner'));

      final scanner = File(
        'lib/widgets/safe_mobile_scanner.dart',
      ).readAsStringSync();
      expect(scanner, contains('prepareWebQrScanner()'));
    },
  );

  test(
    'login attaches school-login tokens without getUser when JWT is fresh',
    () {
      final src = File(
        'lib/services/school_auth_cloud_service.dart',
      ).readAsStringSync();
      expect(src, contains('sessionJsonFromLoginTokens'));
      expect(src, contains('recoverSession(recovered)'));
      expect(src, contains('shouldClearLocalAuthBeforeSchoolLogin'));
      expect(src, contains('_attachSchoolLoginSession'));
      expect(
        src.indexOf('recoverSession(recovered)'),
        lessThan(src.indexOf('auth.setSession(')),
      );
    },
  );

  test('local signOut runs only when a session is already in memory', () {
    expect(
      SchoolAuthCloudService.shouldClearLocalAuthBeforeSchoolLogin(false),
      isFalse,
    );
    expect(
      SchoolAuthCloudService.shouldClearLocalAuthBeforeSchoolLogin(true),
      isTrue,
    );
  });

  test(
    'fresh school JWT becomes a recoverSession payload with school claims',
    () {
      final nowSec = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
      final clock = DateTime.fromMillisecondsSinceEpoch(
        nowSec * 1000,
        isUtc: true,
      );
      final token = unsignedJwt(
        schoolPayload(
          sub: 'user-admin-1',
          schoolId: 'MAYU-INTL',
          appRole: 'admin',
          iat: nowSec,
          exp: nowSec + 3600,
        ),
      );
      final json = SchoolAuthCloudService.sessionJsonFromLoginTokens(
        accessToken: token,
        refreshToken: 'rt-admin-1',
        now: clock,
      );
      expect(json, isNotNull);
      final parsed = Session.fromJson(
        jsonDecode(json!) as Map<String, dynamic>,
      );
      expect(parsed, isNotNull);
      expect(parsed!.user.id, 'user-admin-1');
      expect(parsed.isExpired, isFalse);
      expect(parsed.refreshToken, 'rt-admin-1');
      expect(
        SchoolAuthCloudService.schoolClaimsArePresent(parsed.user.appMetadata),
        isTrue,
      );
      expect(parsed.user.appMetadata['schoolId'], 'MAYU-INTL');
      expect(parsed.user.appMetadata['role'], 'admin');
    },
  );

  test('teacher, parent, and student JWTs keep their own school claims', () {
    final nowSec = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final clock = DateTime.fromMillisecondsSinceEpoch(
      nowSec * 1000,
      isUtc: true,
    );
    for (final role in ['teacher', 'parent', 'student']) {
      final token = unsignedJwt(
        schoolPayload(
          sub: 'user-$role',
          schoolId: 'MAYU-INTL',
          appRole: role,
          iat: nowSec,
          exp: nowSec + 3600,
        ),
      );
      final json = SchoolAuthCloudService.sessionJsonFromLoginTokens(
        accessToken: token,
        refreshToken: 'rt-$role',
        now: clock,
      );
      final user = jsonDecode(json!)['user'] as Map<String, dynamic>;
      final meta = Map<String, dynamic>.from(user['app_metadata'] as Map);
      expect(meta['role'], role);
      expect(meta['schoolId'], 'MAYU-INTL');
    }
  });

  test('Mayu JWT session JSON does not carry MAL838 school claims', () {
    final nowSec = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
    final clock = DateTime.fromMillisecondsSinceEpoch(
      nowSec * 1000,
      isUtc: true,
    );
    final mayu = unsignedJwt(
      schoolPayload(
        sub: 'user-shared',
        schoolId: 'MAYU-INTL',
        appRole: 'admin',
        iat: nowSec,
        exp: nowSec + 3600,
      ),
    );
    final other = unsignedJwt(
      schoolPayload(
        sub: 'user-shared',
        schoolId: 'MAL838',
        appRole: 'admin',
        iat: nowSec,
        exp: nowSec + 3600,
      ),
    );
    final mayuJson =
        jsonDecode(
              SchoolAuthCloudService.sessionJsonFromLoginTokens(
                accessToken: mayu,
                refreshToken: 'rt-mayu',
                now: clock,
              )!,
            )
            as Map<String, dynamic>;
    final otherJson =
        jsonDecode(
              SchoolAuthCloudService.sessionJsonFromLoginTokens(
                accessToken: other,
                refreshToken: 'rt-mal',
                now: clock,
              )!,
            )
            as Map<String, dynamic>;
    expect((mayuJson['user'] as Map)['app_metadata']['schoolId'], 'MAYU-INTL');
    expect((otherJson['user'] as Map)['app_metadata']['schoolId'], 'MAL838');
  });

  test(
    'expired, anon, or claim-less tokens fall back to setSession/getUser',
    () {
      final nowSec = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
      final clock = DateTime.fromMillisecondsSinceEpoch(
        nowSec * 1000,
        isUtc: true,
      );

      expect(
        SchoolAuthCloudService.sessionJsonFromLoginTokens(
          accessToken: unsignedJwt(
            schoolPayload(
              sub: 'user-1',
              schoolId: 'MAYU-INTL',
              appRole: 'admin',
              iat: nowSec,
              exp: nowSec + 30,
            ),
          ),
          refreshToken: 'rt',
          now: clock,
        ),
        isNull,
      );

      expect(
        SchoolAuthCloudService.sessionJsonFromLoginTokens(
          accessToken: unsignedJwt(
            schoolPayload(
              sub: 'user-1',
              schoolId: 'MAYU-INTL',
              appRole: 'admin',
              iat: nowSec,
              exp: nowSec + 3600,
              jwtRole: 'anon',
            ),
          ),
          refreshToken: 'rt',
          now: clock,
        ),
        isNull,
      );

      expect(
        SchoolAuthCloudService.sessionJsonFromLoginTokens(
          accessToken: unsignedJwt({
            'sub': 'user-1',
            'aud': 'authenticated',
            'role': 'authenticated',
            'iat': nowSec,
            'exp': nowSec + 3600,
            'app_metadata': {'role': 'authenticated'},
          }),
          refreshToken: 'rt',
          now: clock,
        ),
        isNull,
      );

      expect(
        SchoolAuthCloudService.sessionJsonFromLoginTokens(
          accessToken: 'not-a-jwt',
          refreshToken: 'rt',
          now: clock,
        ),
        isNull,
      );
    },
  );
}
