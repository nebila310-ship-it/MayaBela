import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/web_erp/pages/web_teachers_table_page.dart';
import 'package:mayabela/web_erp/widgets/web_roster_assignment_menu.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'TB-001';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = RegisteredUser(
      username: 'admin.dir',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: schoolId,
      fullName: 'Directory Admin',
    );
    AuthService.applySchoolContext(schoolId);
    TeacherRegistryService.instance.applyPersistedTeachers([
      AdminTeacherRecord(
        teacherId: 'TCH-POLISH-1',
        employeeId: 'TCH-POLISH-1',
        fullName: 'Unassigned Teacher',
        assignedClass: '',
        schoolId: schoolId,
        phone: '0911222701',
      ),
      AdminTeacherRecord(
        teacherId: 'TCH-POLISH-2',
        employeeId: 'TCH-POLISH-2',
        fullName: 'Homeroom Teacher',
        assignedClass: 'Grade 7A, Grade 8B',
        schoolId: schoolId,
        phone: '0911222702',
      ),
    ]);
  });

  tearDown(() {
    AuthService.currentUser = null;
  });

  testWidgets('assignment column is a compact dropdown, not a long sentence', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: WebTeachersTablePage(
            directoryMode: WebTeachersDirectoryMode.classroomTeachers,
            embedded: true,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(WebRosterAssignmentMenu), findsWidgets);
    expect(find.text('Not assigned yet'), findsNothing);
    expect(find.text('Unassigned'), findsWidgets);
    expect(find.textContaining('Grade 7A'), findsWidgets);
    expect(find.text('Grade 7A +1 more'), findsOneWidget);
    expect(find.text('Active'), findsWidgets);
    expect(find.byIcon(Icons.more_horiz), findsWidgets);
    expect(find.byType(Checkbox), findsNothing);

    await tester.tap(find.byKey(const Key('assignment-menu-TCH-POLISH-1')));
    await tester.pumpAndSettle();
    expect(find.text('Assign classes'), findsWidgets);
  });
}
