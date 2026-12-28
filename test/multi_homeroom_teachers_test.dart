import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/class_structure_service.dart';
import 'package:mayabela/services/parent_messaging_policy.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/section_teacher_assignment_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_access_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'MHR-001';
  const className = 'Grade 4A';
  const teacherAId = 'TCH-MHR-A';
  const teacherBId = 'TCH-MHR-B';
  const studentId = 'STU-MHR-1';

  AdminTeacherRecord teacher({
    required String id,
    required String name,
    required String username,
  }) {
    return AdminTeacherRecord(
      teacherId: id,
      fullName: name,
      assignedClass: className,
      schoolId: schoolId,
      loginUsername: username,
      roles: const [TeacherStaffRole.homeroomTeacher],
      classAssignments: const [
        TeacherClassAssignment(
          className: className,
          role: TeacherStaffRole.homeroomTeacher,
        ),
      ],
    );
  }

  void signIn({
    String username = 'mhr.admin',
    String roleKey = AuthService.roleAdmin,
    String? linkedTeacherId,
  }) {
    AuthService.currentUser = RegisteredUser(
      username: username,
      password: 'x',
      roleKey: roleKey,
      schoolId: schoolId,
      linkedTeacherId: linkedTeacherId,
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    signIn();
    SchoolRegistryService.instance.applyPersistedSchools([
      SchoolRecord(
        id: schoolId,
        name: 'Multi Homeroom School',
        gradeLevels: const ['Grade 4'],
        sections: const ['Grade 4A'],
      ),
    ]);
    TeacherRegistryService.instance.applyPersistedTeachers([
      teacher(id: teacherAId, name: 'Ms. Abebe', username: 'abebe.hr'),
      teacher(id: teacherBId, name: 'Mr. Bekele', username: 'bekele.hr'),
    ]);
    StudentRegistryService.instance.applyPersistedStudents([
      AdminStudentRecord(
        studentId: studentId,
        fullName: 'Kidus Tesfaye',
        grade: 'Grade 4',
        className: className,
        schoolId: schoolId,
        dateOfBirth: DateTime(2016, 1, 1),
        fatherName: 'Tesfaye Kidane',
        homeroomTeacherId: teacherAId,
      ),
    ], replace: true);
  });

  tearDown(() {
    TeacherRegistryService.instance.removeTeacher(teacherAId);
    TeacherRegistryService.instance.removeTeacher(teacherBId);
    AuthService.currentUser = null;
  });

  test('a class can keep two homeroom teachers', () {
    final ids = SchoolDataService.instance.homeroomTeacherIdsForClass(
      className,
    );
    expect(ids.toSet(), {teacherAId, teacherBId});
    expect(
      SchoolDataService.instance.homeroomTeacherNameForClass(className),
      contains('Abebe'),
    );
    expect(
      SchoolDataService.instance.homeroomTeacherNameForClass(className),
      contains('Bekele'),
    );

    final sectionTeachers = ClassStructureService.instance.teachersForSection(
      'Grade 4',
      'A',
    );
    expect(
      sectionTeachers
          .where((t) => t.isHomeroom)
          .map((t) => t.teacher.teacherId),
      containsAll([teacherAId, teacherBId]),
    );
  });

  test('assigning a second homeroom teacher does not drop the first', () {
    SchoolDataService.instance.assignHomeroomTeacherForClass(
      className: className,
      teacherId: teacherAId,
      schoolId: schoolId,
    );
    SchoolDataService.instance.assignHomeroomTeacherForClass(
      className: className,
      teacherId: teacherBId,
      schoolId: schoolId,
    );

    expect(
      SchoolDataService.instance.homeroomTeacherIdsForClass(className).toSet(),
      {teacherAId, teacherBId},
    );
  });

  test('both homeroom teachers can edit the class timetable', () {
    signIn(
      username: 'abebe.hr',
      roleKey: AuthService.roleTeacher,
      linkedTeacherId: teacherAId,
    );
    expect(TeacherAccessService.instance.isHomeroomFor(className), isTrue);

    signIn(
      username: 'bekele.hr',
      roleKey: AuthService.roleTeacher,
      linkedTeacherId: teacherBId,
    );
    expect(TeacherAccessService.instance.isHomeroomFor(className), isTrue);
  });

  test(
    'adding another registered homeroom teacher does not drop existing ones',
    () async {
      await SectionTeacherAssignmentService.instance.setHomeroomTeachers(
        className: className,
        teacherIds: const [teacherBId],
      );

      expect(
        SchoolDataService.instance
            .homeroomTeacherIdsForClass(className)
            .toSet(),
        {teacherAId, teacherBId},
      );
    },
  );

  test('parents may message every homeroom teacher of the class', () {
    final contacts = ParentMessagingPolicy.homeroomStaffListForStudent(
      studentId,
    );
    expect(contacts.map((c) => c.rawId).toSet(), {teacherAId, teacherBId});
    expect(
      ParentMessagingPolicy.isHomeroomStaffForStudent(
        'teacher:$teacherAId',
        studentId,
      ),
      isTrue,
    );
    expect(
      ParentMessagingPolicy.isHomeroomStaffForStudent(
        'teacher:$teacherBId',
        studentId,
      ),
      isTrue,
    );
  });

  test(
    'registered homeroom teachers assigned as subject still have full HR access',
    () {
      TeacherRegistryService.instance.applyPersistedTeachers([
        AdminTeacherRecord(
          teacherId: teacherAId,
          fullName: 'Ms. Abebe',
          assignedClass: className,
          schoolId: schoolId,
          loginUsername: 'abebe.hr',
          roles: const [TeacherStaffRole.homeroomTeacher],
          classAssignments: const [
            TeacherClassAssignment(
              className: className,
              role: TeacherStaffRole.subjectTeacher,
            ),
          ],
        ),
        AdminTeacherRecord(
          teacherId: teacherBId,
          fullName: 'Mr. Bekele',
          assignedClass: className,
          schoolId: schoolId,
          loginUsername: 'bekele.hr',
          roles: const [TeacherStaffRole.homeroomTeacher],
          classAssignments: const [
            TeacherClassAssignment(
              className: className,
              role: TeacherStaffRole.subjectTeacher,
            ),
          ],
        ),
      ]);

      expect(
        SchoolDataService.instance
            .homeroomTeacherIdsForClass(className)
            .toSet(),
        {teacherAId, teacherBId},
      );

      signIn(
        username: 'abebe.hr',
        roleKey: AuthService.roleTeacher,
        linkedTeacherId: teacherAId,
      );
      expect(TeacherAccessService.instance.isHomeroomFor(className), isTrue);

      signIn(
        username: 'bekele.hr',
        roleKey: AuthService.roleTeacher,
        linkedTeacherId: teacherBId,
      );
      expect(TeacherAccessService.instance.isHomeroomFor(className), isTrue);
    },
  );

  test('deactivating one homeroom teacher keeps the co-teacher', () {
    SchoolDataService.instance.assignHomeroomTeacherForClass(
      className: className,
      teacherId: teacherAId,
      schoolId: schoolId,
    );
    SchoolDataService.instance.assignHomeroomTeacherForClass(
      className: className,
      teacherId: teacherBId,
      schoolId: schoolId,
    );

    final ok = SchoolDataService.instance.deactivateTeacherWithReplacement(
      teacherId: teacherAId,
      homeroomReplacementsByClass: const {},
    );
    expect(ok, isTrue);
    expect(SchoolDataService.instance.homeroomTeacherIdsForClass(className), [
      teacherBId,
    ]);
    expect(
      StudentRegistryService.instance.lookupById(studentId)?.homeroomTeacherId,
      teacherBId,
    );
  });
}
