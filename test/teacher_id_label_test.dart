import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/widgets/dashboard_welcome_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'FR-001';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLocale.instance.setLanguage('en');
    AuthService.currentUser = RegisteredUser(
      username: '0911000001',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: schoolId,
      fullName: 'Mr,Shawel Birhanu',
      linkedTeacherId: 'TCH-1064',
      phone: '0911000001',
    );
    AuthService.applySchoolContext(schoolId);
    TeacherRegistryService.instance.applyPersistedTeachers([
      AdminTeacherRecord(
        teacherId: 'TCH-1064',
        employeeId: 'TCH-1064',
        fullName: 'Mr,Shawel Birhanu',
        assignedClass: '',
        schoolId: schoolId,
        phone: '0911000001',
        loginUsername: '0911000001',
      ),
    ]);
  });

  tearDown(() {
    AuthService.currentUser = null;
  });

  testWidgets('classroom teacher welcome card says Teacher ID, not staff ID', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: TeacherDashboardSummary())),
    );
    await tester.pumpAndSettle();

    expect(find.text('Teacher ID: TCH-1064'), findsOneWidget);
    expect(find.textContaining('Administration Staff ID'), findsNothing);
  });

  test('roster ID label is Teacher ID for classroom teachers', () {
    final s = AppLocale.instance.strings;
    expect(s.teacherId, 'Teacher ID');
    expect(
      s.rosterPersonIdLabel(administrationStaff: false),
      'Teacher ID',
    );
    expect(
      s.rosterPersonIdLabel(administrationStaff: true),
      'Administration Staff ID',
    );
  });
}
