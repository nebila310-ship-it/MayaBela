import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/school_auth_cloud_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/session_prefs_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/utils/auth_navigation.dart';
import 'package:mayabela/models/school_lifecycle.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'FN0597';
  const username = 'tenna.derib';

  void clearTeachers() {
    for (final teacher in List<AdminTeacherRecord>.from(
      TeacherRegistryService.instance.teachersForSchool(schoolId),
    )) {
      TeacherRegistryService.instance.removeTeacher(
        teacher.teacherId,
        schoolId: schoolId,
      );
    }
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = null;
    AuthService.sessionSchoolId = null;
    SchoolRegistryService.instance.applyPersistedSchools([
      SchoolRecord(
        id: schoolId,
        name: 'Fnote Raey Academy',
        status: SchoolLifecycleStatus.active,
      ),
    ]);
    clearTeachers();
  });

  tearDown(() {
    AuthService.currentUser = null;
    AuthService.sessionSchoolId = null;
    clearTeachers();
  });

  test('JWT overlay copies staffRoles when app_metadata has an empty list', () {
    final merged = SchoolAuthCloudService.overlaySchoolClaims(
      {
        'role': 'teacher',
        'schoolId': schoolId,
        'username': username,
        'staffRoles': <String>[],
        'linkedTeacherId': '',
      },
      {
        'role': 'teacher',
        'schoolId': schoolId,
        'username': username,
        'staffRoles': const ['full_access'],
        'linkedTeacherId': 'OWN-0001',
      },
    );
    expect(merged['staffRoles'], ['full_access']);
    expect(merged['linkedTeacherId'], 'OWN-0001');
  });

  test('refresh claims rebuild the administration staff session', () {
    final profile = SchoolAuthCloudService.sessionUserFromClaims(
      claims: {
        'role': 'teacher',
        'schoolId': schoolId,
        'username': username,
        'linkedTeacherId': 'OWN-0001',
        'staffRoles': const ['full_access'],
        'permissions': const ['view_all_school_data'],
      },
    );
    expect(profile.staffRoles, contains(StaffRoles.fullAccess));
    expect(profile.linkedTeacherId, 'OWN-0001');
    AuthService.mergePersistedUser(profile);
    AuthService.setSession(profile);
    expect(AuthService.isAdministrationStaff, isTrue);
    expect(AuthService.isClassroomTeacher, isFalse);
    expect(
      AuthNavigation.portalKindForCurrentUser(),
      AuthNavigation.portalStaff,
    );
  });

  test('OWN-0001 stays administration staff when JWT omitted staffRoles', () {
    AuthService.mergePersistedUser(
      RegisteredUser(
        username: username,
        password: '',
        roleKey: AuthService.roleTeacher,
        schoolId: schoolId,
        fullName: 'Tenna Derib Dessie',
        linkedTeacherId: 'OWN-0001',
      ),
    );
    AuthService.setSession(AuthService.findUser(username)!);
    expect(AuthService.isAdministrationStaff, isTrue);
    expect(
      AuthNavigation.portalKindForCurrentUser(),
      AuthNavigation.portalStaff,
    );
    expect(
      AuthService.currentUser?.staffRoles,
      contains(StaffRoles.fullAccess),
    );
  });

  test('classroom TCH- ids still open the teacher portal', () {
    AuthService.mergePersistedUser(
      RegisteredUser(
        username: 'sara.teacher',
        password: '',
        roleKey: AuthService.roleTeacher,
        schoolId: schoolId,
        linkedTeacherId: 'TCH-2001',
      ),
    );
    AuthService.setSession(AuthService.findUser('sara.teacher')!);
    expect(AuthService.isClassroomTeacher, isTrue);
    expect(AuthNavigation.portalKindForCurrentUser(), AuthService.roleTeacher);
  });

  test('refresh does not demote staff to Classroom while registry loads', () {
    expect(
      AuthNavigation.portalKindAfterUpdate(
        current: AuthNavigation.portalStaff,
        incoming: AuthService.roleTeacher,
      ),
      isNull,
    );
    expect(
      AuthNavigation.portalKindAfterUpdate(
        current: AuthService.roleTeacher,
        incoming: AuthNavigation.portalStaff,
      ),
      AuthNavigation.portalStaff,
    );
  });

  test('saved staff roles survive a JWT restore that forgot them', () async {
    SharedPreferences.setMockInitialValues({
      'session_username': username,
      'session_school_id': schoolId,
      'session_role_key': AuthService.roleTeacher,
      'session_staff_roles': [StaffRoles.fullAccess],
    });
    AuthService.mergePersistedUser(
      RegisteredUser(
        username: username,
        password: '',
        roleKey: AuthService.roleTeacher,
        schoolId: schoolId,
        linkedTeacherId: 'OWN-0001',
      ),
    );
    final restoredUser = AuthService.findUser(username)!;
    restoredUser.staffRoles = [];
    AuthService.setSession(restoredUser);
    expect(AuthService.currentUser?.staffRoles, isEmpty);

    await SessionPrefsService.instance.applySavedStaffRolesIfMissing();
    expect(
      AuthService.currentUser?.staffRoles,
      contains(StaffRoles.fullAccess),
    );

    await SessionPrefsService.instance.saveActiveSession(
      replaceStaffRoles: false,
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('session_staff_roles'), [StaffRoles.fullAccess]);
  });

  test(
    'local restore reapplies staff roles onto an existing teacher user',
    () async {
      SharedPreferences.setMockInitialValues({
        'session_username': username,
        'session_school_id': schoolId,
        'session_role_key': AuthService.roleTeacher,
        'session_staff_roles': [StaffRoles.fullAccess],
      });
      AuthService.mergePersistedUser(
        RegisteredUser(
          username: username,
          password: '',
          roleKey: AuthService.roleTeacher,
          schoolId: schoolId,
        ),
      );
      final restored = await SessionPrefsService.instance
          .restoreSavedLocalSession();
      expect(restored, isTrue);
      expect(
        AuthService.currentUser?.staffRoles,
        contains(StaffRoles.fullAccess),
      );
      expect(
        AuthNavigation.portalKindForCurrentUser(),
        AuthNavigation.portalStaff,
      );
    },
  );

  test('registry pull restores staff desk after a teacher-shaped refresh', () {
    TeacherRegistryService.instance.applyPersistedTeachers([
      AdminTeacherRecord(
        teacherId: 'OWN-0001',
        fullName: 'Tenna Derib Dessie',
        assignedClass: '',
        schoolId: schoolId,
        loginUsername: username,
        staffRoles: const [StaffRoles.fullAccess],
      ),
    ]);
    AuthService.mergePersistedUser(
      RegisteredUser(
        username: username,
        password: '',
        roleKey: AuthService.roleTeacher,
        schoolId: schoolId,
        linkedTeacherId: 'OWN-0001',
      ),
    );
    AuthService.setSession(AuthService.findUser(username)!);
    AuthService.applySchoolContext(schoolId);
    AuthService.alignTeacherSessionWithRegistry();
    expect(
      AuthService.currentUser?.staffRoles,
      contains(StaffRoles.fullAccess),
    );
    expect(AuthService.isAdministrationStaff, isTrue);
  });
}
