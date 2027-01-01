import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/class_timetable.dart';
import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/class_structure_service.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/services/timetable_service.dart';
import 'package:mayabela/widgets/teacher_class_assignment_editor.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'TB-001';
  final structure = ClassStructureService.instance;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = RegisteredUser(
      username: 'sd.sections',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: schoolId,
    );
    SchoolRegistryService.instance.applyPersistedSchools([
      SchoolRecord(
        id: schoolId,
        name: 'Test School',
        gradeLevels: const ['Grade 7', 'Grade 8'],
        sections: const [
          'Grade 7A',
          'Grade 7B',
          'Grade 7 A, B',
          'Grade 7 A B',
          'Grade 8A',
        ],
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

  test('A, B in one section box expands to Grade 7A and Grade 7B', () {
    expect(ClassStructureService.looksLikeCombinedSectionList('A, B'), isTrue);
    expect(ClassStructureService.looksLikeCombinedSectionList('A B'), isTrue);
    expect(ClassStructureService.looksLikeCombinedSectionList('A'), isFalse);
    expect(
      ClassStructureService.looksLikeCombinedSectionList('Blue House'),
      isFalse,
    );

    final entry = TeacherClassAssignmentEntry()
      ..selectedGrade = 'Grade 7'
      ..roleType = TeacherStaffRole.subjectTeacher;
    entry.section.text = 'A, B';

    final built = buildTeacherClassAssignments([entry]);
    expect(
      built.map((a) => a.className).toSet(),
      {'Grade 7A', 'Grade 7B'},
    );
    entry.dispose();
  });

  test('saving teacher classes drops leftover A, B shells', () async {
    final teacher = TeacherRegistryService.instance.addTeacher(
      schoolId: schoolId,
      fullName: 'Section Sync Teacher',
      email: 'sync@test.local',
      phone: '0911000777',
      assignedClass: 'Grade 7 A, B',
      roles: const [TeacherStaffRole.subjectTeacher],
      loginUsername: 'section_sync_teacher',
      classAssignments: const [
        TeacherClassAssignment(
          className: 'Grade 7 A, B',
          role: TeacherStaffRole.subjectTeacher,
        ),
      ],
    );
    TeacherRegistryService.instance.updateTeacher(
      teacher.copyWith(
        assignedClass: 'Grade 7A, Grade 7B',
        classAssignments: const [
          TeacherClassAssignment(
            className: 'Grade 7A',
            role: TeacherStaffRole.subjectTeacher,
          ),
          TeacherClassAssignment(
            className: 'Grade 7B',
            role: TeacherStaffRole.subjectTeacher,
          ),
        ],
      ),
    );

    await structure.syncAfterTeacherAssignments(
      previousClassNames: const ['Grade 7 A, B', 'Grade 7 A B'],
      nextClassNames: const ['Grade 7A', 'Grade 7B'],
    );

    final labels = structure.sectionsForGrade('Grade 7');
    expect(labels, containsAll(['A', 'B']));
    expect(labels, isNot(contains('A, B')));
    expect(labels, isNot(contains('A B')));

    TeacherRegistryService.instance.removeTeacher(teacher.teacherId);
  });

  test('empty leftover combined sections prune without a teacher save', () async {
    await structure.pruneCombinedLeftoverEmptySections();
    final labels = structure.sectionsForGrade('Grade 7');
    expect(labels, containsAll(['A', 'B']));
    expect(labels, isNot(contains('A, B')));
    expect(labels, isNot(contains('A B')));
  });

  test('does not delete a leftover class that still has a student', () async {
    StudentRegistryService.instance.applyPersistedStudents(
      [
        AdminStudentRecord(
          studentId: 'STU-SEC-1',
          fullName: 'Leftover Student',
          grade: 'Grade 7',
          className: 'Grade 7 A, B',
          schoolId: schoolId,
          dateOfBirth: DateTime(2013, 1, 1),
        ),
      ],
      replace: true,
    );

    await structure.pruneCombinedLeftoverEmptySections();
    expect(
      SchoolRegistryService.instance.sectionsForSchool(schoolId),
      contains('Grade 7 A, B'),
    );
  });

  test('admin can delete a newly created empty section', () async {
    expect(await structure.addSectionForGrade('Grade 8', 'C'), isTrue);
    expect(structure.sectionsForGrade('Grade 8'), contains('C'));

    expect(await structure.deleteSection('Grade 8C'), isTrue);

    expect(structure.sectionsForGrade('Grade 8'), isNot(contains('C')));
    expect(
      SchoolRegistryService.instance.sectionsForSchool(schoolId),
      isNot(contains('Grade 8C')),
    );
    expect(
      SchoolDataService.instance.getAllClassNames().any(
        (name) => StudentRegistryService.classNamesMatch(name, 'Grade 8C'),
      ),
      isFalse,
    );
  });

  test('deleting a section unassigns teachers and drops the timetable', () async {
    expect(await structure.addSectionForGrade('Grade 8', 'D'), isTrue);
    final teacher = TeacherRegistryService.instance.addTeacher(
      schoolId: schoolId,
      fullName: 'Delete Section Teacher',
      email: 'delete-section@test.local',
      phone: '0911000888',
      assignedClass: 'Grade 8D',
      roles: const [TeacherStaffRole.homeroomTeacher],
      loginUsername: 'delete_section_teacher',
      classAssignments: const [
        TeacherClassAssignment(
          className: 'Grade 8D',
          role: TeacherStaffRole.homeroomTeacher,
        ),
      ],
    );
    SchoolDataService.instance.setTeacherAssignmentsFromRegistry(teacher);
    TimetableService.instance.cacheTimetable(
      ClassTimetable(
        className: 'Grade 8D',
        homeroomTeacherId: teacher.teacherId,
        homeroomTeacherName: teacher.fullName,
        days: const {},
        updatedAt: DateTime(2027, 1, 1),
      ),
    );

    expect(structure.teachersForSection('Grade 8', 'D'), isNotEmpty);
    expect(await structure.deleteSection('Grade 8D'), isTrue);

    final updated = TeacherRegistryService.instance.lookupById(
      teacher.teacherId,
    );
    expect(updated, isNotNull);
    expect(
      updated!.assignedClassNames.any(
        (name) => StudentRegistryService.classNamesMatch(name, 'Grade 8D'),
      ),
      isFalse,
    );
    expect(structure.sectionsForGrade('Grade 8'), isNot(contains('D')));
    expect(structure.teachersForSection('Grade 8', 'D'), isEmpty);
    expect(TimetableService.instance.getTimetable('Grade 8D'), isNull);

    TeacherRegistryService.instance.removeTeacher(teacher.teacherId);
  });

  test('does not delete a section that still has a student', () async {
    expect(await structure.addSectionForGrade('Grade 8', 'E'), isTrue);
    StudentRegistryService.instance.applyPersistedStudents(
      [
        AdminStudentRecord(
          studentId: 'STU-SEC-E',
          fullName: 'Section E Student',
          grade: 'Grade 8',
          className: 'Grade 8E',
          schoolId: schoolId,
          dateOfBirth: DateTime(2012, 2, 2),
        ),
      ],
      replace: true,
    );

    expect(await structure.deleteSection('Grade 8E'), isFalse);
    expect(structure.sectionsForGrade('Grade 8'), contains('E'));
  });
}
