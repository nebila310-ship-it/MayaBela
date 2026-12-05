import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/models/transfer_models.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/roster_bulk_delete_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/web_erp/pages/web_students_table_page.dart';
import 'package:mayabela/web_erp/pages/web_teachers_table_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'TB-001';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = RegisteredUser(
      username: 'admin.bulk',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: schoolId,
      fullName: 'Bulk Admin',
    );
    AuthService.applySchoolContext(schoolId);
    StudentRegistryService.instance.applyPersistedStudents(
      const [],
      replace: true,
    );
  });

  tearDown(() {
    AuthService.currentUser = null;
  });

  AdminStudentRecord student({required String id, bool active = true}) {
    return AdminStudentRecord(
      studentId: id,
      fullName: 'Student $id',
      grade: 'Grade 2',
      className: 'Grade 2C',
      schoolId: schoolId,
      dateOfBirth: DateTime(2016, 1, 1),
      isActive: active,
      lifecycleStatus: active
          ? StudentLifecycleStatus.active
          : StudentLifecycleStatus.left,
    );
  }

  test(
    'bulk student delete withdraws listed students and skips leftovers',
    () async {
      StudentRegistryService.instance.applyPersistedStudents([
        student(id: 'STU-BDEL-1'),
        student(id: 'STU-BDEL-2'),
        student(id: 'STU-BDEL-3', active: false),
      ], replace: true);

      final count = await RosterBulkDeleteService.instance.deleteStudents([
        'STU-BDEL-1',
        'STU-BDEL-2',
        'STU-BDEL-3',
        'STU-MISSING',
      ]);

      expect(count, 2);
      expect(
        StudentRegistryService.instance.lookupAnyById('STU-BDEL-1')!.isActive,
        isFalse,
      );
      expect(
        StudentRegistryService.instance
            .lookupAnyById('STU-BDEL-1')!
            .lifecycleStatus,
        StudentLifecycleStatus.left,
      );
      expect(
        StudentRegistryService.instance.lookupAnyById('STU-BDEL-2')!.isActive,
        isFalse,
      );
      expect(
        StudentRegistryService.instance.lookupAnyById('STU-BDEL-3')!.isActive,
        isFalse,
      );
    },
  );

  test(
    'bulk teacher delete removes staff, classes, and frees the phone',
    () async {
      const phone = '0911222401';
      TeacherRegistryService.instance.applyPersistedTeachers([
        AdminTeacherRecord(
          teacherId: 'TCH-BDEL-1',
          fullName: 'Bulk Teacher One',
          assignedClass: 'Grade 7A',
          schoolId: schoolId,
          email: 'bulk1@school.test',
          phone: phone,
          loginUsername: phone,
          classAssignments: const [
            TeacherClassAssignment(
              className: 'Grade 7A',
              role: TeacherStaffRole.homeroomTeacher,
            ),
          ],
        ),
        AdminTeacherRecord(
          teacherId: 'TCH-BDEL-2',
          fullName: 'Bulk Teacher Two',
          assignedClass: '',
          schoolId: schoolId,
          email: 'bulk2@school.test',
          phone: '0911222402',
          loginUsername: '0911222402',
        ),
      ]);

      expect(
        AuthService.registerTeacherAccount(
          fullName: 'Bulk Teacher One',
          schoolId: schoolId,
          phone: phone,
          linkedTeacherId: 'TCH-BDEL-1',
          email: 'bulk1@school.test',
        ),
        isNull,
      );
      expect(AuthService.accountExists(phone), isTrue);

      final count = await RosterBulkDeleteService.instance.deleteTeachers([
        'TCH-BDEL-1',
        'TCH-BDEL-2',
      ]);

      expect(count, 2);
      expect(
        TeacherRegistryService.instance.lookupAnyById('TCH-BDEL-1'),
        isNull,
      );
      expect(
        TeacherRegistryService.instance.lookupAnyById('TCH-BDEL-2'),
        isNull,
      );
      expect(AuthService.accountExists(phone), isFalse);
    },
  );

  testWidgets('students directory select-all listed covers every filtered row', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    StudentRegistryService.instance.applyPersistedStudents([
      for (var i = 1; i <= 12; i++) student(id: 'STU-BDEL-${1000 + i}'),
    ], replace: true);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: WebStudentsTablePage())),
    );
    await tester.pumpAndSettle();

    final deleteBtn = tester.widget<FilledButton>(
      find.byKey(const Key('bulk-delete-students')),
    );
    expect(deleteBtn.onPressed, isNull);

    await tester.ensureVisible(find.byKey(const Key('select-all-students')));
    await tester.tap(find.byKey(const Key('select-all-students')));
    await tester.pump();

    expect(find.text('Delete selected (12)'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const Key('bulk-delete-students')));
    await tester.tap(find.byKey(const Key('bulk-delete-students')));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Remove 12 students from this school? They will no longer appear in class lists.',
      ),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(ElevatedButton, 'Remove student'));
    await tester.pumpAndSettle();

    expect(find.text('12 students removed'), findsOneWidget);
    expect(
      StudentRegistryService.instance
          .visibleStudents(schoolId: schoolId)
          .where((s) => s.isActive),
      isEmpty,
    );
  });

  testWidgets('teachers directory bulk-deletes the listed classroom teachers', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    TeacherRegistryService.instance.applyPersistedTeachers([
      for (var i = 1; i <= 3; i++)
        AdminTeacherRecord(
          teacherId: 'TCH-BDEL-UI-$i',
          fullName: 'Classroom $i',
          assignedClass: '',
          schoolId: schoolId,
          email: 'class$i@school.test',
          phone: '09112225${i.toString().padLeft(2, '0')}',
          loginUsername: '09112225${i.toString().padLeft(2, '0')}',
        ),
    ]);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: WebTeachersTablePage(
            directoryMode: WebTeachersDirectoryMode.classroomTeachers,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final listed = TeacherRegistryService.instance.visibleClassroomTeachers(
      schoolId: schoolId,
    );
    expect(
      listed.map((t) => t.teacherId),
      containsAll(['TCH-BDEL-UI-1', 'TCH-BDEL-UI-2', 'TCH-BDEL-UI-3']),
    );

    await tester.ensureVisible(find.byKey(const Key('select-all-teachers')));
    await tester.tap(find.byKey(const Key('select-all-teachers')));
    await tester.pump();
    expect(find.text('Delete selected (${listed.length})'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('bulk-delete-teachers')));
    await tester.tap(find.byKey(const Key('bulk-delete-teachers')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ElevatedButton, 'Remove staff'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining('${listed.length} staff removed'),
      findsOneWidget,
    );
    expect(
      TeacherRegistryService.instance.lookupAnyById('TCH-BDEL-UI-1'),
      isNull,
    );
    expect(
      TeacherRegistryService.instance.lookupAnyById('TCH-BDEL-UI-2'),
      isNull,
    );
    expect(
      TeacherRegistryService.instance.lookupAnyById('TCH-BDEL-UI-3'),
      isNull,
    );
  });
}
