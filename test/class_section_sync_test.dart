import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/class_structure_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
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
}
