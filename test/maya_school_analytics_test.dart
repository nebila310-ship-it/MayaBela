import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/announcement.dart';
import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/models/markbook.dart';
import 'package:mayabela/models/teacher_features.dart';
import 'package:mayabela/services/attendance_intelligence_service.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/maya_assistant_service.dart';
import 'package:mayabela/services/maya_school_analytics_service.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'MYA-001';
  const lkg = 'LKG A';
  const ukg = 'UKG A';
  const pkg = 'PKG A';
  final day = DateTime(2026, 12, 10, 9, 30);

  late List<AdminStudentRecord> roster;

  setUpAll(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = RegisteredUser(
      username: 'admin.mya',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: schoolId,
      fullName: 'Maya Admin',
    );
    roster = _seedSchool(
      schoolId: schoolId,
      day: day,
      lkg: lkg,
      ukg: ukg,
      pkg: pkg,
    );
  });

  setUp(() {
    AuthService.currentUser = RegisteredUser(
      username: 'admin.mya',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: schoolId,
      fullName: 'Maya Admin',
    );
    AttendanceIntelligenceService.resetForTests();
    SchoolDataService.instance.debugAttendanceNow = day;
  });

  tearDown(() {
    SchoolDataService.instance.debugAttendanceNow = null;
    AuthService.currentUser = null;
  });

  test('late and absent today includes class and whole-school rates', () {
    final answer = MayaSchoolAnalyticsService.instance.answer(
      'how many late and absent today from class and overall school',
      now: day,
    );
    expect(answer, isNotNull);
    expect(answer!.intent, MayaMetricIntent.attendanceToday);
    expect(answer.text, contains('whole school'));
    expect(answer.text, contains('Late: 2 (16.7% of marked)'));
    expect(answer.text, contains('Absent: 2 (16.7% of marked)'));
    expect(answer.text, contains('Present on time: 8'));
    expect(answer.text, contains('By class'));
    expect(answer.text, contains('$lkg — present 3, late 1'));
    expect(answer.text, contains('$ukg — present 3, late 0'));
    expect(answer.text, contains('$pkg — present 2, late 1'));
  });

  test('LKG question calculates that class then the school totals', () {
    final answer = MayaSchoolAnalyticsService.instance.answer(
      'how many late in LKG today',
      now: day,
    );
    expect(answer, isNotNull);
    expect(answer!.text, contains(lkg));
    expect(answer.text, contains('Late: 1 (20% of marked)'));
    expect(answer.text, contains('Absent: 1 (20% of marked)'));
    expect(answer.text, contains('Whole school'));
    expect(answer.text, contains('Late: 2 (16.7% of marked)'));
  });

  test('matrix answers with grade, attendance, and participation averages', () {
    final answer = MayaSchoolAnalyticsService.instance.answer(
      'grade, attendance and participation matrix',
      now: day,
    );
    expect(answer, isNotNull);
    expect(answer!.intent, MayaMetricIntent.matrix);
    expect(answer.text, contains('grades × attendance × participation'));
    expect(answer.text, contains('Grade average:'));
    expect(answer.text, contains('Attendance rate:'));
    expect(answer.text, contains('Participation average:'));
    expect(answer.text, contains('By class'));
    expect(answer.text, contains(lkg));
    expect(answer.text, isNot(contains('n/a (0 scored)')));
  });

  test('admin suggestions ask for calculated school metrics', () {
    final tips = MayaAssistantService.suggestionsForRole(AuthService.roleAdmin);
    expect(
      tips.join(' ').toLowerCase(),
      contains('late and absent today'),
    );
    expect(tips.join(' ').toLowerCase(), contains('matrix'));
  });

  test('how-to attendance is not treated as a late/absent calculation', () async {
    final reply = await MayaAssistantService.instance.reply(
      roleKey: AuthService.roleAdmin,
      userMessage: 'How do I take attendance?',
    );
    expect(reply.toLowerCase(), isNot(contains('late: 2')));
    expect(reply, contains('Attendance'));
  });

  test('Maya assistant replies with the calculated late/absent numbers', () async {
    final reply = await MayaAssistantService.instance.reply(
      roleKey: AuthService.roleAdmin,
      userMessage: 'How many late and absent today by class and whole school?',
    );
    expect(reply, contains('Late: 2 (16.7% of marked)'));
    expect(reply, contains('Absent: 2 (16.7% of marked)'));
    expect(reply, contains('By class'));
  });

  test('cloud facts stay aggregates with no student names', () {
    final facts = MayaSchoolAnalyticsService.instance.cloudFacts(now: day);
    expect(facts['enrolled'], 12);
    expect((facts['today'] as Map)['late'], 2);
    expect((facts['today'] as Map)['absent'], 2);
    final encoded = facts.toString().toLowerCase();
    expect(encoded, isNot(contains('maya lkg late')));
    expect(encoded, isNot(contains('maya ukg absent')));
  });

  test('parents only see their linked child, not school-wide late totals', () {
    final child = roster.firstWhere((s) => s.fullName == 'Maya Lkg Late');
    AuthService.currentUser = RegisteredUser(
      username: 'parent.mya',
      password: 'x',
      roleKey: AuthService.roleParent,
      schoolId: schoolId,
      linkedStudentIds: [child.studentId],
    );

    final answer = MayaSchoolAnalyticsService.instance.answer(
      'how many late and absent today overall school',
      now: day,
    );
    expect(answer, isNotNull);
    expect(answer!.intent, MayaMetricIntent.child);
    expect(answer.text, contains('Maya Lkg Late'));
    expect(answer.text.toLowerCase(), contains('late'));
    expect(answer.text, isNot(contains('Late: 2 (16.7% of marked)')));
    expect(answer.text, contains('staff-only'));
  });

  test('classroom teacher only calculates assigned LKG, not UKG', () {
    TeacherRegistryService.instance.applyPersistedTeachers([
      AdminTeacherRecord(
        teacherId: 'TCH-MYA-1',
        fullName: 'LKG Homeroom',
        assignedClass: lkg,
        schoolId: schoolId,
        loginUsername: 'teacher.lkg.mya',
        classAssignments: const [
          TeacherClassAssignment(
            className: lkg,
            role: TeacherStaffRole.homeroomTeacher,
          ),
        ],
      ),
    ]);
    AuthService.currentUser = RegisteredUser(
      username: 'teacher.lkg.mya',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: schoolId,
      linkedTeacherId: 'TCH-MYA-1',
    );

    final answer = MayaSchoolAnalyticsService.instance.answer(
      'late and absent today from class and overall school',
      now: day,
    );
    expect(answer, isNotNull);
    expect(answer!.text, contains(lkg));
    expect(answer.text, contains('Late: 1 (20% of marked)'));
    expect(answer.text, isNot(contains('$ukg —')));
    expect(answer.text, isNot(contains('Late: 2 (16.7% of marked)')));
  });
}

List<AdminStudentRecord> _seedSchool({
  required String schoolId,
  required DateTime day,
  required String lkg,
  required String ukg,
  required String pkg,
}) {
  final registry = StudentRegistryService.instance;
  final data = SchoolDataService.instance;

  AdminStudentRecord add({
    required String name,
    required String grade,
    required String className,
    required int dayOfBirth,
  }) {
    return registry.addStudent(
      schoolId: schoolId,
      fullName: name,
      grade: grade,
      className: className,
      dateOfBirth: DateTime(2019, 3, dayOfBirth),
    );
  }

  final lkgPresent = [
    add(name: 'Maya Lkg One', grade: 'LKG', className: lkg, dayOfBirth: 1),
    add(name: 'Maya Lkg Two', grade: 'LKG', className: lkg, dayOfBirth: 2),
    add(name: 'Maya Lkg Three', grade: 'LKG', className: lkg, dayOfBirth: 3),
  ];
  final lkgLate = add(
    name: 'Maya Lkg Late',
    grade: 'LKG',
    className: lkg,
    dayOfBirth: 4,
  );
  final lkgAbsent = add(
    name: 'Maya Lkg Absent',
    grade: 'LKG',
    className: lkg,
    dayOfBirth: 5,
  );
  final ukgPresent = [
    add(name: 'Maya Ukg One', grade: 'UKG', className: ukg, dayOfBirth: 6),
    add(name: 'Maya Ukg Two', grade: 'UKG', className: ukg, dayOfBirth: 7),
    add(name: 'Maya Ukg Three', grade: 'UKG', className: ukg, dayOfBirth: 8),
  ];
  final ukgAbsent = add(
    name: 'Maya Ukg Absent',
    grade: 'UKG',
    className: ukg,
    dayOfBirth: 9,
  );
  final pkgPresent = [
    add(name: 'Maya Pkg One', grade: 'PKG', className: pkg, dayOfBirth: 10),
    add(name: 'Maya Pkg Two', grade: 'PKG', className: pkg, dayOfBirth: 11),
  ];
  final pkgLate = add(
    name: 'Maya Pkg Late',
    grade: 'PKG',
    className: pkg,
    dayOfBirth: 12,
  );

  final all = [
    ...lkgPresent,
    lkgLate,
    lkgAbsent,
    ...ukgPresent,
    ukgAbsent,
    ...pkgPresent,
    pkgLate,
  ];

  AttendanceSession session(
    String className,
    List<AdminStudentRecord> present, {
    List<AdminStudentRecord> late = const [],
    List<AdminStudentRecord> absent = const [],
  }) {
    StudentAttendanceEntry mark(
      AdminStudentRecord student,
      AttendanceStatus status,
    ) {
      return StudentAttendanceEntry(
        studentName: student.fullName,
        studentId: student.studentId,
        status: status,
        taken: true,
        updatedAt: day,
      );
    }

    return AttendanceSession(
      className: className,
      date: day,
      conductedBy: 'Homeroom',
      schoolId: schoolId,
      entries: [
        for (final student in present) mark(student, AttendanceStatus.present),
        for (final student in late) mark(student, AttendanceStatus.late),
        for (final student in absent) mark(student, AttendanceStatus.absent),
      ],
    );
  }

  data.applyPersistedAttendance([
    session(lkg, lkgPresent, late: [lkgLate], absent: [lkgAbsent]),
    session(ukg, ukgPresent, absent: [ukgAbsent]),
    session(pkg, pkgPresent, late: [pkgLate]),
  ]);

  StudentGradeReport report({
    required AdminStudentRecord student,
    required double score,
    required double participation,
  }) {
    return StudentGradeReport(
      studentName: student.fullName,
      studentId: student.studentId,
      className: student.className,
      term: 'Term 1',
      subjects: [
        SubjectGrade(
          subject: 'English',
          score: score,
          maxScore: 100,
          publishedToParents: true,
          assessments: [
            AssessmentMark(
              categoryId: 'homework',
              label: 'Homework',
              weightPercent: 20,
              score: participation,
              maxScore: 100,
              enteredAt: day,
            ),
            AssessmentMark(
              categoryId: 'classwork',
              label: 'Classwork',
              weightPercent: 20,
              score: participation,
              maxScore: 100,
              enteredAt: day,
            ),
          ],
        ),
      ],
    );
  }

  data.applyPersistedGradeReports([
    for (final student in lkgPresent)
      report(student: student, score: 88, participation: 80),
    report(student: lkgLate, score: 41, participation: 38),
    report(student: lkgAbsent, score: 72, participation: 60),
    for (final student in ukgPresent)
      report(student: student, score: 81, participation: 75),
    report(student: ukgAbsent, score: 55, participation: 50),
    for (final student in pkgPresent)
      report(student: student, score: 90, participation: 85),
    report(student: pkgLate, score: 70, participation: 68),
  ]);

  return all;
}
