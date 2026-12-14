import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/announcement.dart';
import 'package:mayabela/models/grade_workflow.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/student_registry_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'MAYU-INTL';

  StudentGradeReport publishedReport({
    required String name,
    required String studentId,
  }) {
    return StudentGradeReport(
      studentName: name,
      studentId: studentId,
      className: 'Grade 4A',
      term: 'Term 1',
      reportCardPublished: true,
      subjects: [
        SubjectGrade(
          subject: 'Mathematics',
          score: studentId.endsWith('DAN') ? 42 : 88,
          maxScore: 100,
          status: SubjectGradeStatus.approved,
          publishedToParents: true,
        ),
      ],
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = null;
    AuthService.sessionSchoolId = null;
  });

  tearDown(() {
    AuthService.currentUser = null;
    AuthService.sessionSchoolId = null;
  });

  test('a student does not see a classmate grade report', () {
    StudentRegistryService.instance.applyPersistedStudents([
      AdminStudentRecord(
        studentId: 'STU-GR-SARA',
        fullName: 'Hibir Sara',
        grade: '4',
        className: 'Grade 4A',
        schoolId: schoolId,
        dateOfBirth: DateTime(2016, 3, 2),
      ),
      AdminStudentRecord(
        studentId: 'STU-GR-DAN',
        fullName: 'Hibir Daniel',
        grade: '4',
        className: 'Grade 4A',
        schoolId: schoolId,
        dateOfBirth: DateTime(2016, 6, 9),
      ),
    ]);

    AuthService.currentUser = RegisteredUser(
      username: 'admin.mayu',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: schoolId,
      fullName: 'Mayu Admin',
    );
    AuthService.sessionSchoolId = schoolId;

    SchoolDataService.instance.applyPersistedGradeReports([
      publishedReport(name: 'Hibir Sara', studentId: 'STU-GR-SARA'),
      publishedReport(name: 'Hibir Daniel', studentId: 'STU-GR-DAN'),
    ]);

    AuthService.currentUser = RegisteredUser(
      username: 'student.sara',
      password: 'x',
      roleKey: AuthService.roleStudent,
      schoolId: schoolId,
      fullName: 'Hibir Sara',
      linkedStudentId: 'STU-GR-SARA',
    );

    final visible = SchoolDataService.instance.getGradeReportsForParent();
    expect(visible.map((r) => r.studentId), contains('STU-GR-SARA'));
    expect(visible.map((r) => r.studentName), contains('Hibir Sara'));
    expect(visible.map((r) => r.studentId), isNot(contains('STU-GR-DAN')));
    expect(visible.map((r) => r.studentName), isNot(contains('Hibir Daniel')));
  });

  test('student applyPersistedGradeReports drops a classmate report card', () {
    StudentRegistryService.instance.applyPersistedStudents([
      AdminStudentRecord(
        studentId: 'STU-GR-SARA',
        fullName: 'Hibir Sara',
        grade: '4',
        className: 'Grade 4A',
        schoolId: schoolId,
        dateOfBirth: DateTime(2016, 3, 2),
      ),
      AdminStudentRecord(
        studentId: 'STU-GR-KID',
        fullName: 'Hibir Kidus',
        grade: '4',
        className: 'Grade 4A',
        schoolId: schoolId,
        dateOfBirth: DateTime(2016, 8, 1),
      ),
    ]);

    AuthService.currentUser = RegisteredUser(
      username: 'student.sara',
      password: 'x',
      roleKey: AuthService.roleStudent,
      schoolId: schoolId,
      fullName: 'Hibir Sara',
      linkedStudentId: 'STU-GR-SARA',
    );
    AuthService.sessionSchoolId = schoolId;

    SchoolDataService.instance.applyPersistedGradeReports([
      publishedReport(name: 'Hibir Kidus', studentId: 'STU-GR-KID'),
      publishedReport(name: 'Hibir Sara', studentId: 'GR-SARA'),
    ]);

    AuthService.currentUser = RegisteredUser(
      username: 'admin.mayu',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: schoolId,
      fullName: 'Mayu Admin',
    );

    final stored = SchoolDataService.instance.getAllGradeReports();
    expect(stored.map((r) => r.studentName), contains('Hibir Sara'));
    expect(stored.map((r) => r.studentName), isNot(contains('Hibir Kidus')));
  });
}
