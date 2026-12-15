import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/announcement.dart';
import 'package:mayabela/models/grade_workflow.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/grade_workflow_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/school_data_service.dart';


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'MAYU-INTL';
  const student = 'Hibir Sara';
  const className = 'Grade 4A';
  const subject = 'Mathematics';

  void signIn({
    required String username,
    required String roleKey,
    List<String> staffRoles = const [],
    List<String> staffPermissions = const [],
  }) {
    AuthService.currentUser = RegisteredUser(
      username: username,
      password: 'x',
      roleKey: roleKey,
      schoolId: schoolId,
      fullName: username,
      staffRoles: staffRoles,
      staffPermissions: staffPermissions,
    );
    AuthService.sessionSchoolId = schoolId;
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = null;
    AuthService.sessionSchoolId = null;
    SchoolDataService.instance.applyPersistedGradeReports([
      StudentGradeReport(
        studentName: student,
        studentId: 'STU-GA-SARA',
        className: className,
        term: 'Term 1',
        subjects: [
          SubjectGrade(
            subject: subject,
            score: 88,
            maxScore: 100,
            status: SubjectGradeStatus.draft,
          ),
        ],
      ),
    ]);
    signIn(username: 'admin.setup', roleKey: AuthService.roleAdmin);
    SchoolDataService.instance.adminUnlockSubjectGrade(
      studentName: student,
      className: className,
      subject: subject,
      adminId: 'ADM-1',
      adminName: 'Admin',
    );
  });

  tearDown(() {
    AuthService.currentUser = null;
    AuthService.sessionSchoolId = null;
  });

  test('classroom teacher cannot approve or publish grades', () {
    signIn(username: 'teacher.math', roleKey: AuthService.roleTeacher);
    expect(GradeWorkflowService.canPublishOrApprove(), isFalse);

    expect(
      SchoolDataService.instance.submitSubjectGradeForApproval(
        studentName: student,
        className: className,
        subject: subject,
        teacherId: 'TCH-1',
      ),
      isTrue,
    );
    var grade = SchoolDataService.instance
        .getGradeReportForStudent(student)!
        .subjects
        .firstWhere((s) => s.subject == subject);
    expect(grade.status, SubjectGradeStatus.pendingApproval);
    expect(grade.publishedToParents, isFalse);

    expect(
      SchoolDataService.instance.approveSubjectGrade(
        studentName: student,
        className: className,
        subject: subject,
        reviewerId: 'TCH-1',
        reviewerRole: AuthService.roleTeacher,
      ),
      isFalse,
    );
    expect(
      SchoolDataService.instance.updateTermReportCard(
        studentName: student,
        className: className,
        publish: true,
      ),
      isTrue,
    );
    final report = SchoolDataService.instance.getGradeReportForStudent(student)!;
    expect(report.reportCardPublished, isFalse);
    grade = report.subjects.firstWhere((s) => s.subject == subject);
    expect(grade.status, SubjectGradeStatus.pendingApproval);
  });

  test('section director can approve and publish', () {
    signIn(username: 'teacher.math', roleKey: AuthService.roleTeacher);
    expect(
      SchoolDataService.instance.submitSubjectGradeForApproval(
        studentName: student,
        className: className,
        subject: subject,
        teacherId: 'TCH-1',
      ),
      isTrue,
    );

    signIn(
      username: 'sd.approver',
      roleKey: AuthService.roleTeacher,
      staffPermissions: const [SchoolPermissions.approveGrades],
    );
    expect(GradeWorkflowService.canPublishOrApprove(), isTrue);
    expect(
      SchoolDataService.instance.approveSubjectGrade(
        studentName: student,
        className: className,
        subject: subject,
        reviewerId: 'SD-1',
        reviewerName: 'Section Director',
        reviewerRole: AuthService.roleTeacher,
      ),
      isTrue,
    );
    expect(
      SchoolDataService.instance.updateTermReportCard(
        studentName: student,
        className: className,
        publish: true,
      ),
      isTrue,
    );
    final report = SchoolDataService.instance.getGradeReportForStudent(student)!;
    expect(report.reportCardPublished, isTrue);
    final grade = report.subjects.firstWhere((s) => s.subject == subject);
    expect(grade.status, SubjectGradeStatus.approved);
    expect(grade.publishedToParents, isTrue);
  });
}
