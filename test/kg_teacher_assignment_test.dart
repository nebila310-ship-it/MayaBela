import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/class_structure_service.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/widgets/teacher_class_assignment_editor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'KG-001';
  const kgGrades = ['PKG', 'LKG', 'UKG'];
  final structure = ClassStructureService.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = RegisteredUser(
      username: 'kg.admin',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: schoolId,
    );
    SchoolRegistryService.instance.applyPersistedSchools([
      SchoolRecord(
        id: schoolId,
        name: 'KG School',
        gradeLevels: kgGrades,
        sections: const ['LKGA', 'PKGA', 'UKGA', 'LKG A', 'PKG A', 'UKG A'],
      ),
    ]);
    StudentRegistryService.instance.applyPersistedStudents(
      const [],
      replace: true,
    );
  });

  tearDown(() {
    AuthService.currentUser = null;
  });

  test('parses compact and spaced kindergarten class names', () {
    const cases = {
      'LKGA': (grade: 'LKG', section: 'A'),
      'LKG A': (grade: 'LKG', section: 'A'),
      'PKGA': (grade: 'PKG', section: 'A'),
      'PKG B': (grade: 'PKG', section: 'B'),
      'UKGA': (grade: 'UKG', section: 'A'),
      'UKG C': (grade: 'UKG', section: 'C'),
      'PreKGA': (grade: 'PreKG', section: 'A'),
      'PreKG B': (grade: 'PreKG', section: 'B'),
    };
    for (final entry in cases.entries) {
      final parts = StudentRegistryService.parseClassNameParts(entry.key);
      expect(parts, isNotNull, reason: entry.key);
      expect(parts!.grade, entry.value.grade, reason: entry.key);
      expect(parts.section, entry.value.section, reason: entry.key);
    }
  });

  test('buildClassName keeps a space for kindergarten sections', () {
    expect(StudentRegistryService.buildClassName('LKG', 'A'), 'LKG A');
    expect(StudentRegistryService.buildClassName('PKG', 'A'), 'PKG A');
    expect(StudentRegistryService.buildClassName('UKG', 'A'), 'UKG A');
    expect(StudentRegistryService.buildClassName('Grade 4', 'A'), 'Grade 4A');
  });

  test('LKGA and LKG A are the same class', () {
    expect(StudentRegistryService.classNamesMatch('LKGA', 'LKG A'), isTrue);
    expect(StudentRegistryService.classNamesMatch('PKGA', 'PKG A'), isTrue);
    expect(StudentRegistryService.classNamesMatch('UKGA', 'UKG A'), isTrue);
    expect(
      StudentRegistryService.classNameQueryValues('LKG A'),
      containsAll(['LKG A', 'LKGA']),
    );
  });

  test('LKG A is not a leftover combined section list', () {
    expect(ClassStructureService.looksLikeCombinedSectionList('A, B'), isTrue);
    expect(ClassStructureService.looksLikeCombinedSectionList('A B'), isTrue);
    expect(
      ClassStructureService.looksLikeCombinedSectionList('LKG A'),
      isFalse,
    );
    expect(
      ClassStructureService.looksLikeCombinedSectionList('PKG A'),
      isFalse,
    );
    expect(
      ClassStructureService.looksLikeCombinedSectionList('UKG B'),
      isFalse,
    );
    expect(
      ClassStructureService.looksLikeCombinedSectionList('LKG A, B'),
      isTrue,
    );
  });

  test('editor reload keeps LKG/PKG/UKG sections from compact saves', () {
    final teacher = AdminTeacherRecord(
      teacherId: 'TCH-KG-1',
      fullName: 'KG Teacher',
      assignedClass: 'LKGA, PKGA, UKGA',
      schoolId: schoolId,
      roles: const [TeacherStaffRole.homeroomTeacher],
      classAssignments: const [
        TeacherClassAssignment(
          className: 'LKGA',
          role: TeacherStaffRole.homeroomTeacher,
        ),
        TeacherClassAssignment(
          className: 'PKGA',
          role: TeacherStaffRole.subjectTeacher,
        ),
        TeacherClassAssignment(
          className: 'UKGA',
          role: TeacherStaffRole.subjectTeacher,
        ),
      ],
    );

    final entries = teacherAssignmentEntriesFromRecord(
      teacher,
      schoolGrades: kgGrades,
    );
    expect(entries, hasLength(3));
    expect(entries.map((e) => e.selectedGrade).toList(), ['LKG', 'PKG', 'UKG']);
    expect(entries.map((e) => e.section.text).toList(), ['A', 'A', 'A']);

    final rebuilt = buildTeacherClassAssignments(entries);
    expect(rebuilt.map((a) => a.className).toSet(), {
      'LKG A',
      'PKG A',
      'UKG A',
    });
    for (final entry in entries) {
      entry.dispose();
    }
  });

  test('JSON round-trip keeps kindergarten classAssignments', () {
    final teacher = AdminTeacherRecord(
      teacherId: 'TCH-KG-2',
      fullName: 'Persist Teacher',
      assignedClass: 'LKG A, PKG A, UKG A',
      schoolId: schoolId,
      classAssignments: const [
        TeacherClassAssignment(
          className: 'LKG A',
          role: TeacherStaffRole.homeroomTeacher,
        ),
        TeacherClassAssignment(
          className: 'PKG A',
          role: TeacherStaffRole.subjectTeacher,
        ),
        TeacherClassAssignment(
          className: 'UKG A',
          role: TeacherStaffRole.subjectTeacher,
        ),
      ],
    );

    final decoded =
        jsonDecode(jsonEncode(teacher.toMap())) as Map<String, dynamic>;
    final copy = AdminTeacherRecord.fromMap(decoded);
    expect(copy.classAssignments.map((a) => a.className).toList(), [
      'LKG A',
      'PKG A',
      'UKG A',
    ]);
    expect(copy.assignedClass, 'LKG A, PKG A, UKG A');
  });

  test('teacher portal lists LKG/PKG/UKG assignments after registry load', () {
    final teacher = TeacherRegistryService.instance.addTeacher(
      schoolId: schoolId,
      fullName: 'Portal KG Teacher',
      email: 'kg.portal@test.local',
      phone: '0911000888',
      assignedClass: 'LKGA, PKGA, UKGA',
      roles: const [TeacherStaffRole.homeroomTeacher],
      loginUsername: 'kg_portal_teacher',
      classAssignments: const [
        TeacherClassAssignment(
          className: 'LKGA',
          role: TeacherStaffRole.homeroomTeacher,
        ),
        TeacherClassAssignment(
          className: 'PKGA',
          role: TeacherStaffRole.subjectTeacher,
        ),
        TeacherClassAssignment(
          className: 'UKGA',
          role: TeacherStaffRole.subjectTeacher,
        ),
      ],
    );

    final classes = SchoolDataService.instance.getClassAssignmentsForTeacher(
      teacher.teacherId,
    );
    expect(classes.map((a) => a.className).toSet(), {'LKGA', 'PKGA', 'UKGA'});
    expect(
      classes.any(
        (a) => StudentRegistryService.classNamesMatch(a.className, 'LKG A'),
      ),
      isTrue,
    );

    TeacherRegistryService.instance.removeTeacher(teacher.teacherId);
  });

  test('saving KG assignments keeps sections after leftover prune', () async {
    final teacher = TeacherRegistryService.instance.addTeacher(
      schoolId: schoolId,
      fullName: 'Section KG Teacher',
      email: 'kg.section@test.local',
      phone: '0911000999',
      assignedClass: 'LKG A, PKG A, UKG A',
      roles: const [TeacherStaffRole.homeroomTeacher],
      loginUsername: 'kg_section_teacher',
      classAssignments: const [
        TeacherClassAssignment(
          className: 'LKG A',
          role: TeacherStaffRole.homeroomTeacher,
        ),
        TeacherClassAssignment(
          className: 'PKG A',
          role: TeacherStaffRole.subjectTeacher,
        ),
        TeacherClassAssignment(
          className: 'UKG A',
          role: TeacherStaffRole.subjectTeacher,
        ),
      ],
    );

    await structure.syncAfterTeacherAssignments(
      previousClassNames: const ['LKGA', 'PKGA', 'UKGA'],
      nextClassNames: const ['LKG A', 'PKG A', 'UKG A'],
    );
    await structure.pruneCombinedLeftoverEmptySections();

    expect(structure.sectionsForGrade('LKG'), contains('A'));
    expect(structure.sectionsForGrade('PKG'), contains('A'));
    expect(structure.sectionsForGrade('UKG'), contains('A'));
    expect(structure.teachersForSection('LKG', 'A'), isNotEmpty);
    expect(structure.teachersForSection('PKG', 'A'), isNotEmpty);
    expect(structure.teachersForSection('UKG', 'A'), isNotEmpty);

    TeacherRegistryService.instance.removeTeacher(teacher.teacherId);
  });

  test('fromMap rebuilds KG classAssignments from assignedClass', () {
    final copy = AdminTeacherRecord.fromMap({
      'teacherId': 'TCH-KG-3',
      'fullName': 'Legacy KG Teacher',
      'assignedClass': 'LKG A, PKG A, UKG A',
      'schoolId': schoolId,
      'roles': ['homeroomTeacher'],
    });
    expect(copy.classAssignments.map((a) => a.className).toList(), [
      'LKG A',
      'PKG A',
      'UKG A',
    ]);
    expect(copy.classAssignments.first.role, TeacherStaffRole.homeroomTeacher);
  });

  test('fromMap rebuilds KG classAssignments from assignedClassNames', () {
    final copy = AdminTeacherRecord.fromMap({
      'teacherId': 'TCH-KG-4',
      'fullName': 'Names KG Teacher',
      'assignedClass': '',
      'assignedClassNames': ['LKG A', 'PKG A'],
      'schoolId': schoolId,
      'roles': ['subjectTeacher'],
    });
    expect(copy.assignedClass, 'LKG A, PKG A');
    expect(copy.classAssignments.map((a) => a.className).toSet(), {
      'LKG A',
      'PKG A',
    });
  });

  test('fromMap reads classAssignments stored as a JSON string', () {
    final copy = AdminTeacherRecord.fromMap({
      'teacherId': 'TCH-KG-5',
      'fullName': 'Encoded KG Teacher',
      'assignedClass': '',
      'schoolId': schoolId,
      'classAssignments': jsonEncode([
        {
          'className': 'LKG A',
          'role': 'homeroomTeacher',
          'teachingSlots': [],
        },
      ]),
    });
    expect(copy.classAssignments, hasLength(1));
    expect(copy.classAssignments.single.className, 'LKG A');
  });

  test('cloud pull without classAssignments keeps the local KG save', () {
    final teacher = TeacherRegistryService.instance.addTeacher(
      schoolId: schoolId,
      fullName: 'Stale Pull KG Teacher',
      email: 'kg.stale@test.local',
      phone: '0911000777',
      assignedClass: 'LKG A, PKG A, UKG A',
      roles: const [TeacherStaffRole.homeroomTeacher],
      loginUsername: 'kg_stale_teacher',
      classAssignments: const [
        TeacherClassAssignment(
          className: 'LKG A',
          role: TeacherStaffRole.homeroomTeacher,
        ),
        TeacherClassAssignment(
          className: 'PKG A',
          role: TeacherStaffRole.subjectTeacher,
        ),
        TeacherClassAssignment(
          className: 'UKG A',
          role: TeacherStaffRole.subjectTeacher,
        ),
      ],
    );

    final healed = TeacherRegistryService.instance.applyPersistedTeachers([
      AdminTeacherRecord(
        teacherId: teacher.teacherId,
        fullName: teacher.fullName,
        assignedClass: '',
        schoolId: schoolId,
        email: teacher.email,
        phone: teacher.phone,
        loginUsername: teacher.loginUsername,
      ),
    ]);
    expect(healed, isTrue);

    final kept = TeacherRegistryService.instance.lookupById(teacher.teacherId)!;
    expect(kept.classAssignments.map((a) => a.className).toSet(), {
      'LKG A',
      'PKG A',
      'UKG A',
    });
    expect(kept.assignedClass, 'LKG A, PKG A, UKG A');

    TeacherRegistryService.instance.removeTeacher(teacher.teacherId);
  });

  test('Academics still lists LKG A when school.sections dropped it', () {
    final teacher = TeacherRegistryService.instance.addTeacher(
      schoolId: schoolId,
      fullName: 'Section Drop KG Teacher',
      email: 'kg.drop@test.local',
      phone: '0911000666',
      assignedClass: 'LKG A, PKG A, UKG A',
      roles: const [TeacherStaffRole.homeroomTeacher],
      loginUsername: 'kg_drop_teacher',
      classAssignments: const [
        TeacherClassAssignment(
          className: 'LKG A',
          role: TeacherStaffRole.homeroomTeacher,
        ),
        TeacherClassAssignment(
          className: 'PKG A',
          role: TeacherStaffRole.subjectTeacher,
        ),
        TeacherClassAssignment(
          className: 'UKG A',
          role: TeacherStaffRole.subjectTeacher,
        ),
      ],
    );

    SchoolRegistryService.instance.upsertSchool(
      SchoolRecord(
        id: schoolId,
        name: 'KG School',
        gradeLevels: kgGrades,
        sections: const ['Grade 1A'],
      ),
    );

    expect(structure.sectionsForGrade('LKG'), contains('A'));
    expect(structure.sectionsForGrade('PKG'), contains('A'));
    expect(structure.sectionsForGrade('UKG'), contains('A'));
    expect(structure.teachersForSection('LKG', 'A'), isNotEmpty);

    final classes = SchoolDataService.instance.getClassAssignmentsForTeacher(
      teacher.teacherId,
    );
    expect(classes.map((a) => a.className).toSet(), {
      'LKG A',
      'PKG A',
      'UKG A',
    });

    TeacherRegistryService.instance.removeTeacher(teacher.teacherId);
  });

  test('fromMap unions assignedClass names onto a partial nested list', () {
    final copy = AdminTeacherRecord.fromMap({
      'teacherId': 'TCH-KG-6',
      'fullName': 'Partial KG Teacher',
      'assignedClass': 'LKG A, PKG A, UKG A',
      'schoolId': schoolId,
      'roles': ['homeroomTeacher'],
      'classAssignments': [
        {
          'className': 'Grade 4A',
          'role': 'subjectTeacher',
          'teachingSlots': [],
        },
      ],
    });
    expect(copy.classAssignments.map((a) => a.className).toSet(), {
      'Grade 4A',
      'LKG A',
      'PKG A',
      'UKG A',
    });
  });

  test('cloud pull with an older class does not drop LKG/PKG/UKG', () {
    final teacher = TeacherRegistryService.instance.addTeacher(
      schoolId: schoolId,
      fullName: 'Stale Class KG Teacher',
      email: 'kg.staleclass@test.local',
      phone: '0911000555',
      assignedClass: 'LKG A, PKG A, UKG A',
      roles: const [TeacherStaffRole.homeroomTeacher],
      loginUsername: 'kg_stale_class_teacher',
      classAssignments: const [
        TeacherClassAssignment(
          className: 'LKG A',
          role: TeacherStaffRole.homeroomTeacher,
        ),
        TeacherClassAssignment(
          className: 'PKG A',
          role: TeacherStaffRole.subjectTeacher,
        ),
        TeacherClassAssignment(
          className: 'UKG A',
          role: TeacherStaffRole.subjectTeacher,
        ),
      ],
    );

    final healed = TeacherRegistryService.instance.applyPersistedTeachers([
      AdminTeacherRecord(
        teacherId: teacher.teacherId,
        fullName: teacher.fullName,
        assignedClass: 'Grade 4A',
        schoolId: schoolId,
        email: teacher.email,
        phone: teacher.phone,
        loginUsername: teacher.loginUsername,
        classAssignments: const [
          TeacherClassAssignment(
            className: 'Grade 4A',
            role: TeacherStaffRole.subjectTeacher,
          ),
        ],
      ),
    ]);
    expect(healed, isTrue);

    final kept = TeacherRegistryService.instance.lookupById(teacher.teacherId)!;
    expect(kept.classAssignments.map((a) => a.className).toSet(), {
      'Grade 4A',
      'LKG A',
      'PKG A',
      'UKG A',
    });
    expect(
      ClassStructureService.instance.teachersForSection('LKG', 'A'),
      isNotEmpty,
    );
    expect(
      ClassStructureService.instance.teachersForSection('PKG', 'A'),
      isNotEmpty,
    );
    expect(
      ClassStructureService.instance.teachersForSection('UKG', 'A'),
      isNotEmpty,
    );

    TeacherRegistryService.instance.removeTeacher(teacher.teacherId);
  });

  test('empty nested classAssignment maps fall back to assignedClass', () {
    final copy = AdminTeacherRecord.fromMap({
      'teacherId': 'TCH-KG-7',
      'fullName': 'Blank Nested KG Teacher',
      'assignedClass': 'LKG A, UKG A',
      'schoolId': schoolId,
      'roles': ['homeroomTeacher'],
      'classAssignments': [
        {'className': '', 'role': 'subjectTeacher'},
      ],
    });
    expect(copy.classAssignments.map((a) => a.className).toSet(), {
      'LKG A',
      'UKG A',
    });
  });
}
