import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/cloud/school_account_ids.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'DUAL-S1';
  const phone = '0911888123';
  const email = 'selam.dual@school.et';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = null;
  });

  tearDown(() async {
    AuthService.currentUser = null;
    await AuthService.revokeRegisteredAccount(phone, schoolId: schoolId);
    await AuthService.revokeRegisteredAccount(
      dualDeskStaffUsername(phone),
      schoolId: schoolId,
    );
    await AuthService.revokeRegisteredAccount(
      dualDeskClassroomUsername(phone),
      schoolId: schoolId,
    );
    for (final teacher in TeacherRegistryService.instance
        .teachersForSchool(schoolId, includeInactive: true)
        .toList()) {
      TeacherRegistryService.instance.removeTeacher(teacher.teacherId);
    }
  });

  AdminTeacherRecord addDesk({
    required String name,
    required bool asStaff,
    String? loginUsername,
  }) {
    return TeacherRegistryService.instance.addTeacher(
      schoolId: schoolId,
      fullName: name,
      email: email,
      phone: phone,
      assignedClass: asStaff ? '' : 'Grade 4A',
      roles: asStaff
          ? const []
          : const [TeacherStaffRole.subjectTeacher],
      loginUsername: loginUsername ??
          AuthService.loginUsernameForNewTeacherDesk(
            phone: phone,
            schoolId: schoolId,
            asStaff: asStaff,
          ),
      staffRoles: asStaff ? const [StaffRoles.humanResource] : const [],
    );
  }

  test('school account ids keep .staff / .teacher distinct from the phone', () {
    expect(
      schoolAccountDocId(schoolId, phone),
      isNot(schoolAccountDocId(schoolId, dualDeskStaffUsername(phone))),
    );
    expect(
      schoolAccountDocId(schoolId, dualDeskStaffUsername(phone)),
      '${schoolId}__${phone.toLowerCase()}.staff',
    );
    expect(isDualDeskUsername('$phone.staff'), isTrue);
    expect(isDualDeskUsername(phone), isFalse);
  });

  test('same phone and email may be used once as teacher and once as staff',
      () async {
    expect(
      await AuthService.preparePhoneForStaffRegistration(
        phone,
        schoolId: schoolId,
        email: email,
        asStaff: false,
      ),
      isNull,
    );
    final teacher = addDesk(
      name: 'Selam Teacher',
      asStaff: false,
    );
    final teacherPass = AuthService.generateTempPassword();
    expect(
      AuthService.registerTeacherAccount(
        fullName: teacher.fullName,
        schoolId: schoolId,
        phone: phone,
        email: email,
        linkedTeacherId: teacher.teacherId,
        password: teacherPass,
        asStaff: false,
        loginUsername: teacher.loginUsername,
      ),
      isNull,
    );

    expect(
      await AuthService.preparePhoneForStaffRegistration(
        phone,
        schoolId: schoolId,
        email: email,
        asStaff: true,
      ),
      isNull,
    );
    final staff = addDesk(
      name: 'Selam HR',
      asStaff: true,
    );
    final staffPass = AuthService.generateTempPassword();
    expect(
      AuthService.registerTeacherAccount(
        fullName: staff.fullName,
        schoolId: schoolId,
        phone: phone,
        email: email,
        linkedTeacherId: staff.teacherId,
        password: staffPass,
        asStaff: true,
        loginUsername: staff.loginUsername,
      ),
      isNull,
    );

    final staffAccount = AuthService.findUser(staff.loginUsername!);
    staffAccount!.staffRoles = const [StaffRoles.humanResource];

    expect(teacher.loginUsername, phone);
    expect(staff.loginUsername, '$phone.staff');
    expect(AuthService.findUser(phone)?.linkedTeacherId, teacher.teacherId);
    expect(staffAccount.linkedTeacherId, staff.teacherId);

    expect(
      AuthService.validateLogin(
        roleKey: AuthService.roleTeacher,
        username: phone,
        password: teacherPass,
        schoolId: schoolId,
        loginDesk: 'teacher',
      ),
      isNull,
    );
    expect(AuthService.currentUser?.linkedTeacherId, teacher.teacherId);
    expect(AuthService.isAdministrationStaff, isFalse);

    expect(
      AuthService.validateLogin(
        roleKey: AuthService.roleTeacher,
        username: phone,
        password: staffPass,
        schoolId: schoolId,
        loginDesk: 'staff',
      ),
      isNull,
    );
    expect(AuthService.currentUser?.linkedTeacherId, staff.teacherId);
    expect(AuthService.isAdministrationStaff, isTrue);
  });

  test('a third use of the same phone and email is blocked', () async {
    final first = addDesk(
      name: 'Selam Teacher',
      asStaff: false,
    );
    expect(
      AuthService.registerTeacherAccount(
        fullName: first.fullName,
        schoolId: schoolId,
        phone: phone,
        email: email,
        linkedTeacherId: first.teacherId,
        password: AuthService.generateTempPassword(),
        asStaff: false,
        loginUsername: first.loginUsername,
      ),
      isNull,
    );
    final second = addDesk(
      name: 'Selam HR',
      asStaff: true,
    );
    expect(
      AuthService.registerTeacherAccount(
        fullName: second.fullName,
        schoolId: schoolId,
        phone: phone,
        email: email,
        linkedTeacherId: second.teacherId,
        password: AuthService.generateTempPassword(),
        asStaff: true,
        loginUsername: second.loginUsername,
      ),
      isNull,
    );

    expect(
      await AuthService.preparePhoneForStaffRegistration(
        phone,
        schoolId: schoolId,
        email: email,
        asStaff: true,
      ),
      'exists',
    );
    expect(
      AuthService.staffContactReuseStatus(
        phone: phone,
        schoolId: schoolId,
        email: email,
        asStaff: false,
      ),
      'exists',
    );
  });

  test('same phone with a different email cannot be reused', () async {
    final first = addDesk(
      name: 'Selam Teacher',
      asStaff: false,
    );
    expect(
      AuthService.registerTeacherAccount(
        fullName: first.fullName,
        schoolId: schoolId,
        phone: phone,
        email: email,
        linkedTeacherId: first.teacherId,
        password: AuthService.generateTempPassword(),
        asStaff: false,
        loginUsername: first.loginUsername,
      ),
      isNull,
    );

    expect(
      await AuthService.preparePhoneForStaffRegistration(
        phone,
        schoolId: schoolId,
        email: 'other.selam@school.et',
        asStaff: true,
      ),
      'exists',
    );
  });

  test('two classroom teachers cannot share one phone', () async {
    final first = addDesk(
      name: 'Selam Teacher',
      asStaff: false,
    );
    expect(
      AuthService.registerTeacherAccount(
        fullName: first.fullName,
        schoolId: schoolId,
        phone: phone,
        email: email,
        linkedTeacherId: first.teacherId,
        password: AuthService.generateTempPassword(),
        asStaff: false,
        loginUsername: first.loginUsername,
      ),
      isNull,
    );

    expect(
      await AuthService.preparePhoneForStaffRegistration(
        phone,
        schoolId: schoolId,
        email: email,
        asStaff: false,
      ),
      'exists',
    );
  });
}
