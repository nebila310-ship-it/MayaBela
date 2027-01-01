import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/screens/class_timetable_screen.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/cloud/document_store.dart';
import 'package:mayabela/services/rbac/module_access.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/timetable_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = null;
    SchoolRoleCatalogService.instance.resetForTests();
  });

  tearDown(() {
    AuthService.currentUser = null;
    SchoolRoleCatalogService.instance.resetForTests();
  });

  void signIn({
    required String roleKey,
    List<String> staffRoles = const [],
  }) {
    AuthService.currentUser = RegisteredUser(
      username: 'timetable.lead',
      password: 'x',
      roleKey: roleKey,
      schoolId: 'TB-001',
      staffRoles: staffRoles,
    );
  }

  group('TimetableService school-wide editors', () {
    test('principal and vice principal can edit every class', () {
      signIn(
        roleKey: AuthService.roleTeacher,
        staffRoles: const [StaffRoles.principal],
      );
      expect(TimetableService.instance.canManageAllClasses, isTrue);
      expect(TimetableService.instance.canEdit('Grade 1A'), isTrue);
      expect(TimetableService.instance.canEdit('Grade 12B'), isTrue);

      signIn(
        roleKey: AuthService.roleTeacher,
        staffRoles: const [StaffRoles.vicePresident],
      );
      expect(TimetableService.instance.canManageAllClasses, isTrue);
      expect(TimetableService.instance.canEdit('KG A'), isTrue);

      signIn(
        roleKey: AuthService.roleTeacher,
        staffRoles: const [StaffRoles.vicePrincipal],
      );
      expect(TimetableService.instance.canManageAllClasses, isTrue);
    });

    test('school owner can edit every class', () {
      signIn(roleKey: AuthService.roleAdmin);
      expect(TimetableService.instance.canManageAllClasses, isTrue);
      expect(TimetableService.instance.canEdit('Grade 4C'), isTrue);
    });

    test('classroom teacher without a homeroom cannot edit other classes', () {
      signIn(roleKey: AuthService.roleTeacher);
      expect(TimetableService.instance.canManageAllClasses, isFalse);
      expect(TimetableService.instance.canEdit('Grade 1A'), isFalse);
    });
  });

  group('ERP timetable desk', () {
    test('principal manages timetable without unlocking academic edits', () {
      signIn(
        roleKey: AuthService.roleTeacher,
        staffRoles: const [StaffRoles.principal],
      );
      expect(ModuleAccess.canView('timetable'), isTrue);
      expect(ModuleAccess.canManage('timetable'), isTrue);
      expect(ModuleAccess.isReadOnly('timetable'), isFalse);
      expect(ModuleAccess.canManage('academic'), isFalse);
    });

    test('vice principal manages timetable', () {
      signIn(
        roleKey: AuthService.roleTeacher,
        staffRoles: const [StaffRoles.vicePresident],
      );
      expect(ModuleAccess.canManage('timetable'), isTrue);
      expect(
        AuthService.hasPermission(SchoolPermissions.manageTimetables),
        isTrue,
      );
    });

    test('board sees timetables read-only', () {
      signIn(
        roleKey: AuthService.roleTeacher,
        staffRoles: const [StaffRoles.schoolBoard],
      );
      expect(ModuleAccess.canView('timetable'), isTrue);
      expect(ModuleAccess.canManage('timetable'), isFalse);
      expect(TimetableService.instance.canManageAllClasses, isFalse);
    });
  });

  group('Cloud write gate', () {
    test('principal and VP may save any class timetable row', () {
      expect(
        DocumentStore.clientMayWriteRow(
          roleKey: 'teacher',
          collection: 'class_timetables',
          docId: 'Grade 9B',
          data: {'className': 'Grade 9B'},
          staffRoles: const [StaffRoles.principal],
        ),
        isTrue,
      );
      expect(
        DocumentStore.clientMayWriteRow(
          roleKey: 'teacher',
          collection: 'class_timetables',
          docId: 'Grade 9B',
          data: {'className': 'Grade 9B'},
          staffRoles: const [StaffRoles.vicePresident],
          permissions: {SchoolPermissions.manageTimetables},
        ),
        isTrue,
      );
    });

    test('classroom teacher only saves an assigned class timetable', () {
      expect(
        DocumentStore.clientMayWriteRow(
          roleKey: 'teacher',
          collection: 'class_timetables',
          docId: 'Grade 5A',
          data: {'className': 'Grade 5A'},
          assignedClasses: const ['Grade 5A'],
        ),
        isTrue,
      );
      expect(
        DocumentStore.clientMayWriteRow(
          roleKey: 'teacher',
          collection: 'class_timetables',
          docId: 'Grade 9B',
          data: {'className': 'Grade 9B'},
          assignedClasses: const ['Grade 5A'],
        ),
        isFalse,
      );
    });
  });

  testWidgets('principal sees add-slot controls instead of view-only', (
    tester,
  ) async {
    signIn(
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.principal],
    );
    TimetableService.instance.cacheTimetable(
      TimetableService.instance.defaultForClass(
        className: 'Grade 2A',
        homeroomTeacherId: 'TCH-2A',
        homeroomTeacherName: 'Homeroom Two',
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: ClassTimetableScreen(
          mode: TimetableViewMode.adminDetail,
          initialClass: 'Grade 2A',
        ),
      ),
    );
    await tester.pumpAndSettle();

    final s = AppLocale.instance.strings;
    expect(find.text(s.timetableReadOnlyHint), findsNothing);
    expect(find.text(s.timetableAddSlot), findsOneWidget);
  });

  testWidgets('board still sees a class timetable as view-only', (tester) async {
    signIn(
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.schoolBoard],
    );
    TimetableService.instance.cacheTimetable(
      TimetableService.instance.defaultForClass(
        className: 'Grade 2A',
        homeroomTeacherId: 'TCH-2A',
        homeroomTeacherName: 'Homeroom Two',
      ),
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: ClassTimetableScreen(
          mode: TimetableViewMode.adminDetail,
          initialClass: 'Grade 2A',
          readOnly: true,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final s = AppLocale.instance.strings;
    expect(find.text(s.timetableReadOnlyHint), findsOneWidget);
    expect(find.text(s.timetableAddSlot), findsNothing);
  });

  test('admin hub no longer opens every class as view-only', () {
    final screen = File(
      'lib/screens/class_timetable_screen.dart',
    ).readAsStringSync();
    expect(screen, contains('readOnly: !canManage'));
    expect(screen, isNot(contains('readOnly: true')));
    expect(
      File('supabase/functions/_shared/school_auth.ts').readAsStringSync(),
      contains('"manage_timetables"'),
    );
    final vp = File(
      'supabase/functions/_shared/school_auth.ts',
    ).readAsStringSync();
    final start = vp.indexOf('vice_president: withBaseline([');
    final end = vp.indexOf(']),', start);
    expect(vp.substring(start, end), contains('"manage_timetables"'));
  });
}
