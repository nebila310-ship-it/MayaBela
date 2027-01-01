import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/rbac/module_access.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/widgets/staff_role_picker_table.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    AuthService.currentUser = null;
  });

  const expectedSchoolDesks = {
    StaffRoles.departmentHead,
    StaffRoles.unitLeader,
    StaffRoles.assistantTeacher,
    StaffRoles.assistantPrincipal,
    StaffRoles.counselor,
    StaffRoles.nurse,
    StaffRoles.it,
    StaffRoles.laboratory,
    StaffRoles.secretary,
    StaffRoles.cashier,
    StaffRoles.receptionist,
    StaffRoles.disciplineOfficer,
    StaffRoles.specialNeeds,
    StaffRoles.kgCoordinator,
    StaffRoles.curriculumCoordinator,
    StaffRoles.examOfficer,
    StaffRoles.security,
    StaffRoles.driver,
    StaffRoles.maintenance,
    StaffRoles.cafeteria,
    StaffRoles.dataClerk,
    StaffRoles.sportsCoordinator,
  };

  test('built-in catalog includes typical school staff desks', () {
    final keys = StaffRoles.templates.map((r) => r.key).toSet();
    expect(keys, containsAll(expectedSchoolDesks));
    expect(StaffRoles.lookup(StaffRoles.departmentHead)?.labelEn, 'Department Head');
    expect(StaffRoles.lookup(StaffRoles.it)?.labelEn, 'IT / ICT');
    expect(StaffRoles.lookup(StaffRoles.laboratory)?.labelEn, 'Laboratory');
    expect(StaffRoles.lookup(StaffRoles.assistantTeacher)?.labelEn, 'Assistant Teacher');
    expect(StaffRoles.lookup(StaffRoles.counselor)?.labelEn, 'Counselor');
    expect(StaffRoles.lookup(StaffRoles.unitLeader)?.labelEn, 'Unit Leader');
    expect(StaffRoles.lookup(StaffRoles.nurse)?.labelEn, 'School Nurse');
  });

  test('every built-in role has a unique enrolment prefix of 4 chars or fewer', () {
    final prefixes = <String, String>{};
    for (final role in StaffRoles.templates) {
      final prefix = StaffRoles.idPrefixFor(role.key);
      expect(prefix, isNotEmpty, reason: role.key);
      expect(prefix.length, lessThanOrEqualTo(4), reason: '${role.key} → $prefix');
      expect(
        prefixes.containsValue(prefix),
        isFalse,
        reason: '$prefix used by ${role.key} and ${prefixes.entries.firstWhere((e) => e.value == prefix, orElse: () => MapEntry('', '')).key}',
      );
      prefixes[role.key] = prefix;
    }
  });

  test('JWT catalog stamps every Dart built-in role key', () {
    final ts = File('supabase/functions/_shared/school_auth.ts').readAsStringSync();
    final start = ts.indexOf('export const STAFF_ROLE_PERMISSIONS');
    expect(start, greaterThan(0));
    final block = ts.substring(start, ts.indexOf('};', start) + 2);
    for (final role in StaffRoles.templates) {
      expect(
        block.contains('${role.key}:'),
        isTrue,
        reason: '${role.key} missing from school_auth.ts STAFF_ROLE_PERMISSIONS',
      );
    }
  });

  test('IT, nurse, counselor, and unit leader get their desks', () {
    void signIn(String role) {
      AuthService.currentUser = RegisteredUser(
        username: 'catalog.$role',
        password: 'x',
        roleKey: AuthService.roleTeacher,
        schoolId: 'TB-001',
        staffRoles: [role],
      );
    }

    signIn(StaffRoles.it);
    expect(ModuleAccess.canView('digital_ops'), isTrue);
    expect(ModuleAccess.canManage('digital_ops'), isTrue);
    expect(ModuleAccess.canView('cctv'), isTrue);

    signIn(StaffRoles.nurse);
    expect(ModuleAccess.canView('students'), isTrue);
    expect(ModuleAccess.canView('safeguarding'), isTrue);
    expect(ModuleAccess.canManage('students'), isFalse);

    signIn(StaffRoles.counselor);
    expect(ModuleAccess.canView('student_affairs'), isTrue);
    expect(ModuleAccess.canView('parents'), isTrue);

    signIn(StaffRoles.unitLeader);
    expect(ModuleAccess.canView('academic'), isTrue);
    expect(ModuleAccess.canManage('academic'), isTrue);

    signIn(StaffRoles.laboratory);
    expect(ModuleAccess.canView('inventory'), isTrue);
    expect(ModuleAccess.canView('learning_materials'), isTrue);
  });

  testWidgets('assign-role picker lists school desks and can search them', (
    tester,
  ) async {
    AppLocale.instance.setLanguage('en');
    tester.view.physicalSize = const Size(1400, 2200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final selected = <String>{};
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: StaffRolePickerTable(
              roles: StaffRoles.templates,
              selected: selected,
              multiSelect: true,
              onChanged: (next) => selected
                ..clear()
                ..addAll(next),
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Department Head'), findsWidgets);
    expect(find.text('IT / ICT'), findsOneWidget);
    expect(find.text('Laboratory'), findsOneWidget);
    expect(find.text('Assistant Teacher'), findsOneWidget);
    expect(find.text('Counselor'), findsOneWidget);
    expect(find.text('Unit Leader'), findsOneWidget);
    expect(find.text('School Nurse'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'nurse');
    await tester.pump();
    expect(find.text('School Nurse'), findsOneWidget);
    expect(find.text('Department Head'), findsNothing);
    expect(find.text('IT / ICT'), findsNothing);
  });
}
