import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/golive_models.dart';
import 'package:mayabela/screens/admin_dashboard.dart';
import 'package:mayabela/screens/parent_dashboard.dart';
import 'package:mayabela/screens/student_dashboard.dart';
import 'package:mayabela/screens/teacher_dashboard.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/golive_service.dart';
import 'package:mayabela/services/login_go_live_gate.dart';
import 'package:mayabela/utils/auth_navigation.dart';
import 'package:mayabela/utils/critical_bootstrap_gate.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const mayu = 'MAYU-INTL';
  const other = 'MAL838';

  MfaEnrollment enrollment({
    required String schoolId,
    required String username,
    bool enabled = true,
  }) {
    return MfaEnrollment(
      id: 'MFA-$schoolId-$username',
      schoolId: schoolId,
      username: username,
      secret: 'JBSWY3DPEHPK3PXP',
      enabled: enabled,
      recoveryCodeHashes: const [],
      enrolledAt: DateTime.utc(2026, 12, 1),
    );
  }

  void signIn({
    required String username,
    required String roleKey,
    required String schoolId,
  }) {
    AuthService.currentUser = RegisteredUser(
      username: username,
      password: 'x',
      roleKey: roleKey,
      schoolId: schoolId,
    );
    AuthService.sessionSchoolId = schoolId;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    GoliveService.resetForTests();
    CriticalBootstrapGate.resetForTests();
    AuthService.currentUser = null;
    AuthService.sessionSchoolId = null;
  });

  tearDown(() {
    GoliveService.resetForTests();
    CriticalBootstrapGate.resetForTests();
    AuthService.currentUser = null;
    AuthService.sessionSchoolId = null;
  });

  test('web Login tap waits 2s, not 8s', () {
    expect(
      CriticalBootstrapGate.webLoginTapTimeout,
      const Duration(seconds: 2),
    );
    expect(
      CriticalBootstrapGate.nativeLoginTapTimeout,
      const Duration(seconds: 12),
    );
    expect(LoginGoLiveGate.mfaPullTimeout, const Duration(seconds: 4));
  });

  test(
    'hung critical bootstrap does not block the Login tap past timeout',
    () async {
      final started = Completer<void>();
      CriticalBootstrapGate.bind(() async {
        started.complete();
        await Completer<void>().future;
      });

      final sw = Stopwatch()..start();
      await CriticalBootstrapGate.ensureReadyForLoginTap(
        timeout: const Duration(milliseconds: 80),
      );
      sw.stop();

      expect(started.isCompleted, isTrue);
      expect(sw.elapsed, lessThan(const Duration(milliseconds: 500)));
    },
  );

  test('MFA pull timeout does not wait on the rest of Go Live', () async {
    var mfaCalls = 0;
    var restCalls = 0;
    final restStarted = Completer<void>();

    await LoginGoLiveGate.loadMfaBeforeChallenge(
      pullMfa: () async {
        mfaCalls++;
        await Future<void>.delayed(const Duration(milliseconds: 40));
      },
      timeout: const Duration(milliseconds: 80),
    );
    LoginGoLiveGate.scheduleRemainder(
      pullRest: () async {
        restCalls++;
        restStarted.complete();
        await Completer<void>().future;
      },
    );

    expect(mfaCalls, 1);
    await restStarted.future.timeout(const Duration(milliseconds: 200));
    expect(restCalls, 1);
  });

  test('MFA off: admin, teacher, parent, student skip the challenge', () {
    for (final role in [
      AuthService.roleAdmin,
      AuthService.roleTeacher,
      AuthService.roleParent,
      AuthService.roleStudent,
    ]) {
      signIn(username: '$role.user', roleKey: role, schoolId: mayu);
      expect(
        LoginGoLiveGate.requiresChallenge('$role.user'),
        isFalse,
        reason: '$role with no enrollment must skip MFA',
      );
    }
  });

  test(
    'MFA on: enrolled admin and teacher are challenged; others stay off',
    () {
      GoliveService.instance.applyPersistedData(
        enrollments: [
          enrollment(schoolId: mayu, username: 'admin.mayu'),
          enrollment(schoolId: mayu, username: 'teacher.mayu'),
        ],
        merge: true,
      );

      signIn(
        username: 'admin.mayu',
        roleKey: AuthService.roleAdmin,
        schoolId: mayu,
      );
      expect(LoginGoLiveGate.requiresChallenge('admin.mayu'), isTrue);

      signIn(
        username: 'teacher.mayu',
        roleKey: AuthService.roleTeacher,
        schoolId: mayu,
      );
      expect(LoginGoLiveGate.requiresChallenge('teacher.mayu'), isTrue);

      signIn(
        username: 'parent.mayu',
        roleKey: AuthService.roleParent,
        schoolId: mayu,
      );
      expect(LoginGoLiveGate.requiresChallenge('parent.mayu'), isFalse);

      signIn(
        username: 'student.mayu',
        roleKey: AuthService.roleStudent,
        schoolId: mayu,
      );
      expect(LoginGoLiveGate.requiresChallenge('student.mayu'), isFalse);
    },
  );

  test('MFA on: enrolled parent and student are also challenged', () {
    GoliveService.instance.applyPersistedData(
      enrollments: [
        enrollment(schoolId: mayu, username: 'parent.mayu'),
        enrollment(schoolId: mayu, username: 'student.mayu'),
      ],
      merge: true,
    );

    signIn(
      username: 'parent.mayu',
      roleKey: AuthService.roleParent,
      schoolId: mayu,
    );
    expect(LoginGoLiveGate.requiresChallenge('parent.mayu'), isTrue);

    signIn(
      username: 'student.mayu',
      roleKey: AuthService.roleStudent,
      schoolId: mayu,
    );
    expect(LoginGoLiveGate.requiresChallenge('student.mayu'), isTrue);
  });

  test('disabled enrollment does not challenge', () {
    GoliveService.instance.applyPersistedData(
      enrollments: [
        enrollment(schoolId: mayu, username: 'admin.mayu', enabled: false),
      ],
      merge: true,
    );
    signIn(
      username: 'admin.mayu',
      roleKey: AuthService.roleAdmin,
      schoolId: mayu,
    );
    expect(LoginGoLiveGate.requiresChallenge('admin.mayu'), isFalse);
  });

  test(
    'Mayu MFA enrollment does not challenge the same username at MAL838',
    () {
      GoliveService.instance.applyPersistedData(
        enrollments: [enrollment(schoolId: mayu, username: 'admin.shared')],
        merge: true,
      );

      signIn(
        username: 'admin.shared',
        roleKey: AuthService.roleAdmin,
        schoolId: mayu,
      );
      expect(LoginGoLiveGate.requiresChallenge('admin.shared'), isTrue);

      signIn(
        username: 'admin.shared',
        roleKey: AuthService.roleAdmin,
        schoolId: other,
      );
      expect(LoginGoLiveGate.requiresChallenge('admin.shared'), isFalse);
      expect(
        LoginGoLiveGate.requiresChallenge('admin.shared', schoolId: mayu),
        isTrue,
      );
      expect(
        LoginGoLiveGate.requiresChallenge('admin.shared', schoolId: other),
        isFalse,
      );
    },
  );

  test('role homes stay admin / teacher / parent / student', () {
    signIn(
      username: 'admin.mayu',
      roleKey: AuthService.roleAdmin,
      schoolId: mayu,
    );
    expect(
      AuthNavigation.dashboardForRole(AuthService.roleAdmin),
      isA<AdminDashboard>(),
    );

    signIn(
      username: 'teacher.mayu',
      roleKey: AuthService.roleTeacher,
      schoolId: mayu,
    );
    expect(
      AuthNavigation.dashboardForRole(AuthService.roleTeacher),
      isA<TeacherDashboard>(),
    );

    AuthService.currentUser = RegisteredUser(
      username: 'parent.mayu',
      password: 'x',
      roleKey: AuthService.roleParent,
      schoolId: mayu,
      linkedStudentIds: const ['STU-1'],
      linkedStudentId: 'STU-1',
    );
    AuthService.sessionSchoolId = mayu;
    expect(
      AuthNavigation.dashboardForRole(AuthService.roleParent),
      isA<ParentDashboard>(),
    );

    signIn(
      username: 'student.mayu',
      roleKey: AuthService.roleStudent,
      schoolId: mayu,
    );
    expect(
      AuthNavigation.dashboardForRole(AuthService.roleStudent),
      isA<StudentDashboard>(),
    );
  });

  test('login tap source awaits MFA only and unblocks the rest of Go Live', () {
    final src = File('lib/screens/login_screen.dart').readAsStringSync();
    expect(src, contains('ensureReadyForLoginTap'));
    expect(src, contains('LoginGoLiveGate.loadMfaBeforeChallenge'));
    expect(src, contains('LoginGoLiveGate.requiresChallenge'));
    expect(src, contains('LoginGoLiveGate.scheduleRemainder'));
    expect(src.contains('await CloudAppStore.instance.pullGoLive('), isFalse);
    expect(
      src.contains('CriticalBootstrapGate.ensureReady().timeout'),
      isFalse,
    );
  });
}
