import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/staff_registry_notifier.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_access_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/widgets/dashboard_welcome_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'MAL838';
  const teacherId = 'TCH-1022';
  const className = 'Grade 4A';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLocale.instance.setLanguage('en');
    AuthService.currentUser = RegisteredUser(
      username: '0911222222',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: schoolId,
      fullName: 'Bety Hagos',
      linkedTeacherId: teacherId,
      phone: '0911222222',
    );
    AuthService.applySchoolContext(schoolId);
    TeacherRegistryService.instance.applyPersistedTeachers([
      AdminTeacherRecord(
        teacherId: teacherId,
        fullName: 'Bety Hagos',
        assignedClass: '',
        schoolId: schoolId,
        phone: '0911222222',
        loginUsername: '0911222222',
      ),
    ]);
    StudentRegistryService.instance.applyPersistedStudents(
      const [],
      replace: true,
    );
  });

  tearDown(() {
    AuthService.currentUser = null;
    AuthService.clearCloudAccessScope();
  });

  testWidgets('teacher welcome counts update when roster data arrives', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TeacherDashboardSummary())),
    );
    await tester.pump();

    expect(find.text('0 classes'), findsOneWidget);
    expect(find.text('0 students'), findsOneWidget);

    TeacherRegistryService.instance.applyPersistedTeachers([
      AdminTeacherRecord(
        teacherId: teacherId,
        fullName: 'Bety Hagos',
        assignedClass: className,
        schoolId: schoolId,
        phone: '0911222222',
        loginUsername: '0911222222',
        classAssignments: const [
          TeacherClassAssignment(
            className: className,
            role: TeacherStaffRole.homeroomTeacher,
          ),
        ],
      ),
    ]);
    StudentRegistryService.instance.applyPersistedStudents([
      AdminStudentRecord(
        studentId: 'STU-1',
        fullName: 'Kidus One',
        grade: 'Grade 4',
        className: className,
        schoolId: schoolId,
        dateOfBirth: DateTime(2016, 1, 1),
      ),
      AdminStudentRecord(
        studentId: 'STU-2',
        fullName: 'Sara Two',
        grade: 'Grade 4',
        className: className,
        schoolId: schoolId,
        dateOfBirth: DateTime(2016, 2, 2),
      ),
    ], replace: true);
    StaffRegistryNotifier.instance.notifyChanged();
    await tester.pump();

    expect(TeacherAccessService.instance.myClasses, isNotEmpty);
    expect(find.text('1 classes'), findsOneWidget);
    expect(find.text('2 students'), findsOneWidget);
    expect(find.text('0 classes'), findsNothing);
  });
}
