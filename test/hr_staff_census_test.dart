import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/employee_registry_service.dart';
import 'package:mayabela/services/hr_staff_census.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/web_erp/pages/staff_role_home_page.dart';
import 'package:mayabela/web_erp/services/web_admin_stats_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'FN0597';

  AdminTeacherRecord classroomTeacher() {
    return AdminTeacherRecord(
      teacherId: 'TCH-2001',
      fullName: 'Sara Teacher',
      assignedClass: 'Grade 4A',
      schoolId: schoolId,
      phone: '0911200100',
      loginUsername: 'sara.tch',
    );
  }

  AdminTeacherRecord adminStaff() {
    return AdminTeacherRecord(
      teacherId: 'OWN-0001',
      fullName: 'Tenna Derib',
      assignedClass: '',
      schoolId: schoolId,
      phone: '0911000001',
      loginUsername: 'tenna.admin',
      staffRoles: const [StaffRoles.fullAccess],
    );
  }

  void clearSchool() {
    for (final teacher in List<AdminTeacherRecord>.from(
      TeacherRegistryService.instance.teachersForSchool(schoolId),
    )) {
      TeacherRegistryService.instance.removeTeacher(
        teacher.teacherId,
        schoolId: schoolId,
      );
    }
    EmployeeRegistryService.instance.applyPersistedEmployees(const []);
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = RegisteredUser(
      username: 'owner',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: schoolId,
      fullName: 'Alebel Deribie',
    );
    AuthService.applySchoolContext(schoolId);
    clearSchool();
  });

  tearDown(() {
    AuthService.currentUser = null;
    clearSchool();
  });

  test(
    'staff census is administration + classroom teachers + other staff',
    () {
      TeacherRegistryService.instance.applyPersistedTeachers([
        classroomTeacher(),
        adminStaff(),
      ]);
      EmployeeRegistryService.instance.addEmployee(
        schoolId: schoolId,
        fullName: 'Abebe Guard',
        jobTitle: 'Guard',
      );
      EmployeeRegistryService.instance.addEmployee(
        schoolId: schoolId,
        fullName: 'Inactive Cook',
        jobTitle: 'Cook',
      );
      final inactive = EmployeeRegistryService.instance
          .employeesForSchool(schoolId)
          .last;
      EmployeeRegistryService.instance.deactivateEmployee(inactive.employeeId);

      final census = HrStaffCensus.forSchool(schoolId);
      expect(census.classroomTeachers, 1);
      expect(census.administrationStaff, 1);
      expect(census.otherStaff, 1);
      expect(census.withLogin, 2);
      expect(census.total, 3);
      expect(census.breakdownLabel, '1 admin · 1 teachers · 1 other staff');

      final stats = WebAdminStatsService.instance.load();
      expect(stats.totalTeachers, 1);
      expect(stats.totalAdministrationStaff, 1);
      expect(stats.totalOtherStaff, 1);
      expect(stats.totalStaff, 3);
    },
  );

  testWidgets(
    'Today at a glance shows the exact employee total, not teachers only',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      TeacherRegistryService.instance.applyPersistedTeachers([
        classroomTeacher(),
        adminStaff(),
      ]);
      EmployeeRegistryService.instance.addEmployee(
        schoolId: schoolId,
        fullName: 'Abebe Guard',
        jobTitle: 'Guard',
      );

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: StaffRoleHomePage())),
      );
      await tester.pump();

      expect(find.text('Staff on record'), findsOneWidget);
      expect(find.text('Teachers on record'), findsNothing);
      expect(find.text('3'), findsWidgets);
      expect(find.text('1 admin · 1 teachers · 1 other staff'), findsOneWidget);
    },
  );
}
