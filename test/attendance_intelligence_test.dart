import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/announcement.dart';
import 'package:mayabela/models/attendance_intelligence_models.dart';
import 'package:mayabela/models/discipline_case.dart';
import 'package:mayabela/models/markbook.dart';
import 'package:mayabela/models/student_conduct.dart';
import 'package:mayabela/models/teacher_features.dart';
import 'package:mayabela/services/attendance_intelligence_service.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/discipline_service.dart';
import 'package:mayabela/services/rbac/module_access.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/web_erp/config/web_erp_nav_config.dart';
import 'package:mayabela/web_erp/widgets/at_risk_policy_panel.dart';
import 'package:mayabela/web_erp/widgets/at_risk_student_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const andClass = 'Grade 9Z-AND';
  const fridayClass = 'Grade 9Z-FRI';
  const hiddenClass = 'Grade 9Z-HID';
  const insightClass = 'Grade 9Z-INS';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = RegisteredUser(
      username: 'vp.intel',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: 'TB-001',
      staffRoles: const [StaffRoles.vicePresident],
    );
    AttendanceIntelligenceService.resetForTests();
    DisciplineService.instance.resetForTests();
  });

  tearDown(() => AuthService.currentUser = null);

  test('profile serializes with patterns and risk level', () {
    final original = StudentRiskProfile(
      studentName: 'Amina Hailu',
      className: andClass,
      studentId: 'STU-9001',
      level: RiskLevel.atRisk,
      present: 2,
      late: 0,
      absent: 4,
      sessions: 6,
      absenceRate: 4 / 6,
      lateRate: 0,
      attendanceRate: 2 / 6,
      consecutiveAbsences: 3,
      gradeAverage: 41,
      hasGrades: true,
      patterns: const [
        AbsencePattern(
          kind: AbsencePatternKind.consecutiveAbsences,
          label: '3 consecutive absences',
        ),
      ],
    );
    final copy = StudentRiskProfile.fromMap(original.toMap());
    expect(copy.level, RiskLevel.atRisk);
    expect(copy.absenceRate, closeTo(4 / 6, 0.0001));
    expect(copy.patterns, hasLength(1));
    expect(copy.patterns.first.kind, AbsencePatternKind.consecutiveAbsences);
    expect(copy.isAtRisk, isTrue);
  });

  test('at-risk still flags low grades with high absence', () {
    final monday = DateTime.utc(2026, 8, 3);
    _seedSessions(
      className: andClass,
      students: {
        'Amina Hailu': [
          AttendanceStatus.absent,
          AttendanceStatus.absent,
          AttendanceStatus.absent,
          AttendanceStatus.absent,
        ],
        'Bekele Tadesse': [
          AttendanceStatus.absent,
          AttendanceStatus.absent,
          AttendanceStatus.absent,
          AttendanceStatus.absent,
        ],
        'Chaltu Lemma': [
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
        ],
      },
      start: monday,
    );
    _seedGrades(andClass, {
      'Amina Hailu': 38,
      'Bekele Tadesse': 82,
      'Chaltu Lemma': 36,
    });

    final intel = AttendanceIntelligenceService.instance;
    final flags = intel.atRiskFlags(className: andClass);
    expect(flags.map((p) => p.studentName), ['Amina Hailu']);

    final amina = intel
        .profiles(className: andClass)
        .firstWhere((p) => p.studentName == 'Amina Hailu');
    expect(amina.level, RiskLevel.atRisk);
    expect(
      amina.patterns.any(
        (p) => p.kind == AbsencePatternKind.consecutiveAbsences,
      ),
      isTrue,
    );
    expect(
      amina.patterns.any((p) => p.kind == AbsencePatternKind.chronicAbsence),
      isTrue,
    );

    final bekele = intel
        .profiles(className: andClass)
        .firstWhere((p) => p.studentName == 'Bekele Tadesse');
    expect(bekele.level, RiskLevel.attendanceWatch);

    final chaltu = intel
        .profiles(className: andClass)
        .firstWhere((p) => p.studentName == 'Chaltu Lemma');
    expect(chaltu.level, RiskLevel.academicWatch);
  });

  test('weekday cluster is detected from existing sessions', () {
    final fridays = [
      DateTime.utc(2026, 8, 7),
      DateTime.utc(2026, 8, 14),
      DateTime.utc(2026, 8, 21),
      DateTime.utc(2026, 8, 28),
    ];
    SchoolDataService.instance.applyPersistedAttendance([
      for (final day in fridays)
        AttendanceSession(
          className: fridayClass,
          date: day,
          conductedBy: 'Ms. Test',
          entries: [
            StudentAttendanceEntry(
              studentName: 'Dawit Friday',
              status: AttendanceStatus.absent,
            ),
          ],
        ),
    ]);
    _seedGrades(fridayClass, {'Dawit Friday': 70});

    final profile = AttendanceIntelligenceService.instance
        .profiles(className: fridayClass)
        .firstWhere((p) => p.studentName == 'Dawit Friday');
    expect(
      profile.patterns.any((p) => p.kind == AbsencePatternKind.weekdayCluster),
      isTrue,
    );
  });

  test('students and parents never see at-risk flags', () {
    _seedSessions(
      className: hiddenClass,
      students: {
        'Hidden Risk': [
          AttendanceStatus.absent,
          AttendanceStatus.absent,
          AttendanceStatus.absent,
          AttendanceStatus.absent,
        ],
      },
      start: DateTime.utc(2026, 8, 3),
    );
    _seedGrades(hiddenClass, {'Hidden Risk': 30});
    expect(
      AttendanceIntelligenceService.instance.atRiskCount(
        className: hiddenClass,
      ),
      1,
    );

    AuthService.currentUser = RegisteredUser(
      username: 'sara',
      password: 'x',
      roleKey: AuthService.roleStudent,
      schoolId: 'TB-001',
    );
    expect(
      AttendanceIntelligenceService.instance.profiles(className: hiddenClass),
      isEmpty,
    );
    expect(
      AttendanceIntelligenceService.instance.teacherInsights(
        className: hiddenClass,
      ),
      isEmpty,
    );

    AuthService.currentUser = RegisteredUser(
      username: 'parent.sara',
      password: 'x',
      roleKey: AuthService.roleParent,
      schoolId: 'TB-001',
    );
    expect(
      AttendanceIntelligenceService.instance.atRiskFlags(
        className: hiddenClass,
      ),
      isEmpty,
    );
  });

  test('at-risk hides Mayu students when Fenote Raey is the active school', () {
    AuthService.currentUser = RegisteredUser(
      username: 'admin.mal838',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: 'MAL838',
      fullName: 'Mayu Admin',
    );
    StudentRegistryService.instance.addStudent(
      schoolId: 'MAL838',
      fullName: 'Helen Mayu',
      grade: '7',
      className: 'Grade 7A-MAYU',
      dateOfBirth: DateTime(2013, 3, 1),
    );
    _seedSessions(
      className: 'Grade 7A-MAYU',
      students: {
        'Helen Mayu': [
          AttendanceStatus.absent,
          AttendanceStatus.absent,
          AttendanceStatus.absent,
          AttendanceStatus.absent,
        ],
      },
      start: DateTime.utc(2026, 8, 3),
    );
    _seedGrades('Grade 7A-MAYU', {'Helen Mayu': 38});
    expect(
      AttendanceIntelligenceService.instance.atRiskFlags().map(
        (p) => p.studentName,
      ),
      contains('Helen Mayu'),
    );

    AuthService.currentUser = RegisteredUser(
      username: 'admin.fn0597',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: 'FN0597',
      fullName: 'Fenote Admin',
    );
    StudentRegistryService.instance.addStudent(
      schoolId: 'FN0597',
      fullName: 'Abel Fenote',
      grade: 'LKG',
      className: 'LKG A-FEN',
      dateOfBirth: DateTime(2021, 4, 2),
    );
    _seedSessions(
      className: 'LKG A-FEN',
      students: {
        'Abel Fenote': [
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
        ],
      },
      start: DateTime.utc(2026, 8, 3),
    );

    final fenote = AttendanceIntelligenceService.instance.profiles();
    expect(fenote.map((p) => p.studentName), isNot(contains('Helen Mayu')));
    expect(fenote.map((p) => p.className), isNot(contains('Grade 7A-MAYU')));
    expect(
      SchoolDataService.instance.attendanceSnapshot().map((s) => s.className),
      isNot(contains('Grade 7A-MAYU')),
    );

    SchoolDataService.instance.applyPersistedAttendance([
      AttendanceSession(
        className: 'Grade 7A-MAYU',
        date: DateTime.utc(2026, 8, 10),
        conductedBy: 'Mayu Teacher',
        entries: [
          StudentAttendanceEntry(
            studentName: 'Helen Mayu',
            status: AttendanceStatus.absent,
          ),
        ],
      ),
    ]);
    expect(
      AttendanceIntelligenceService.instance.profiles().map(
        (p) => p.studentName,
      ),
      isNot(contains('Helen Mayu')),
    );
  });

  test(
    'teacher insights compare high-absence marks to the rest of the class',
    () {
      _seedSessions(
        className: insightClass,
        students: {
          'Low Both': [
            AttendanceStatus.absent,
            AttendanceStatus.absent,
            AttendanceStatus.absent,
            AttendanceStatus.present,
          ],
          'Present High': [
            AttendanceStatus.present,
            AttendanceStatus.present,
            AttendanceStatus.present,
            AttendanceStatus.present,
          ],
        },
        start: DateTime.utc(2026, 8, 3),
      );
      _seedGrades(insightClass, {'Low Both': 40, 'Present High': 90});

      final insight = AttendanceIntelligenceService.instance
          .teacherInsights(className: insightClass)
          .single;
      expect(insight.atRiskCount, 1);
      expect(insight.highAbsenceGradeAverage, 40);
      expect(insight.othersGradeAverage, 90);
      expect(insight.note, contains('high absence'));
    },
  );

  test('analytics never write grades or exam scores', () {
    final before = SchoolDataService.instance.getAllGradeReports().length;
    AttendanceIntelligenceService.instance.profiles(className: insightClass);
    AttendanceIntelligenceService.instance.teacherInsights(
      className: insightClass,
    );
    expect(SchoolDataService.instance.getAllGradeReports(), hasLength(before));
  });

  test('weighted policy uses 75% grade cutoff and extra factors', () {
    final policy = AtRiskPolicy.defaults;
    expect(
      policy.factor(AtRiskFactorIds.grade)!.threshold,
      AttendanceIntelligenceThresholds.lowGradeThreshold,
    );
    expect(AttendanceIntelligenceThresholds.lowGradeThreshold, 75);

    AtRiskFactorScore score(String id, double value) {
      final factor = policy.factor(id)!;
      return AtRiskFactorScore(
        id: factor.id,
        label: factor.label,
        weight: factor.weight,
        threshold: factor.threshold,
        score: value,
      );
    }

    expect(
      policy.classify([
        score(AtRiskFactorIds.grade, 38),
        score(AtRiskFactorIds.attendance, 0),
      ]),
      RiskLevel.atRisk,
    );
    expect(
      policy.classify([
        score(AtRiskFactorIds.grade, 82),
        score(AtRiskFactorIds.attendance, 0),
      ]),
      RiskLevel.attendanceWatch,
    );
    expect(
      policy.classify([
        score(AtRiskFactorIds.grade, 36),
        score(AtRiskFactorIds.attendance, 100),
      ]),
      RiskLevel.academicWatch,
    );
    expect(
      policy.classify([
        score(AtRiskFactorIds.grade, 60),
        score(AtRiskFactorIds.attendance, 100),
      ]),
      RiskLevel.academicWatch,
    );
    expect(
      policy.classify([
        score(AtRiskFactorIds.grade, 80),
        score(AtRiskFactorIds.attendance, 100),
      ]),
      RiskLevel.clear,
    );
    expect(
      policy.classify([
        score(AtRiskFactorIds.grade, 80),
        score(AtRiskFactorIds.attendance, 100),
        score(AtRiskFactorIds.participation, 40),
      ]),
      RiskLevel.supportWatch,
    );
    expect(
      policy.classify([
        score(AtRiskFactorIds.grade, 60),
        score(AtRiskFactorIds.attendance, 100),
        score(AtRiskFactorIds.participation, 40),
      ]),
      RiskLevel.atRisk,
    );
    expect(
      policy.classify([
        score(AtRiskFactorIds.grade, 80),
        score(AtRiskFactorIds.attendance, 100),
        score(AtRiskFactorIds.behaviour, 40),
      ]),
      RiskLevel.supportWatch,
    );
  });

  test('grades between 50 and 75 become an academic watch', () {
    const className = 'Grade 9Z-CUT';
    _seedSessions(
      className: className,
      students: {
        'Hana Sixty': [
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
        ],
      },
      start: DateTime.utc(2026, 8, 3),
    );
    _seedGrades(className, {'Hana Sixty': 60});

    final profile = AttendanceIntelligenceService.instance
        .profiles(className: className)
        .firstWhere((p) => p.studentName == 'Hana Sixty');
    expect(profile.lowGrades, isTrue);
    expect(profile.level, RiskLevel.academicWatch);
    expect(profile.isAtRisk, isFalse);
  });

  test('low participation with weak grades flags at-risk', () {
    const className = 'Grade 9Z-PAR';
    _seedSessions(
      className: className,
      students: {
        'Lidya Work': [
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
        ],
      },
      start: DateTime.utc(2026, 8, 3),
    );
    SchoolDataService.instance.applyPersistedGradeReports([
      StudentGradeReport(
        studentName: 'Lidya Work',
        className: className,
        term: 'Term 1',
        subjects: [
          SubjectGrade(
            subject: 'Science',
            score: 60,
            maxScore: 100,
            assessments: [
              AssessmentMark(
                categoryId: 'classwork',
                label: 'Classwork',
                weightPercent: 15,
                score: 40,
              ),
              AssessmentMark(
                categoryId: 'homework',
                label: 'Homework',
                weightPercent: 10,
                score: 35,
              ),
            ],
          ),
        ],
      ),
    ]);

    final profile = AttendanceIntelligenceService.instance
        .profiles(className: className)
        .firstWhere((p) => p.studentName == 'Lidya Work');
    expect(profile.factor(AtRiskFactorIds.participation)?.fails, isTrue);
    expect(profile.lowGrades, isTrue);
    expect(profile.level, RiskLevel.atRisk);
  });

  test('needs-attention behaviour with weak grades flags at-risk', () {
    const className = 'Grade 9Z-BEH';
    _seedSessions(
      className: className,
      students: {
        'Yonas Quiet': [
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
        ],
      },
      start: DateTime.utc(2026, 8, 3),
    );
    SchoolDataService.instance.applyPersistedGradeReports([
      StudentGradeReport(
        studentId: 'STU-BEH-1',
        studentName: 'Yonas Quiet',
        className: className,
        term: 'Term 1',
        subjects: [SubjectGrade(subject: 'Science', score: 60, maxScore: 100)],
      ),
    ]);
    SchoolDataService.instance.setStudentConduct(
      className: className,
      studentId: 'STU-BEH-1',
      rating: StudentConductRating.needsAttention,
    );

    final profile = AttendanceIntelligenceService.instance
        .profiles(className: className)
        .firstWhere((p) => p.studentName == 'Yonas Quiet');
    expect(profile.factor(AtRiskFactorIds.behaviour)?.fails, isTrue);
    expect(profile.level, RiskLevel.atRisk);
  });

  test(
    'open discipline case lowers behaviour when there is no conduct rating',
    () {
      const className = 'Grade 9Z-DC';
      _seedSessions(
        className: className,
        students: {
          'Marta Case': [
            AttendanceStatus.present,
            AttendanceStatus.present,
            AttendanceStatus.present,
            AttendanceStatus.present,
          ],
        },
        start: DateTime.utc(2026, 8, 3),
      );
      _seedGrades(className, {'Marta Case': 88});
      DisciplineService.instance.applyPersistedData([
        DisciplineCase(
          id: 'dc-marta',
          schoolId: 'TB-001',
          studentId: 'STU-DC-1',
          studentName: 'Marta Case',
          className: className,
          reporterId: 'vp.intel',
          reporterName: 'VP',
          reporterRole: AuthService.roleTeacher,
          kind: DisciplineCaseKind.behaviour,
          title: 'Disruption',
          description: 'Talking over the lesson',
          createdAt: DateTime.utc(2026, 8, 1),
          updatedAt: DateTime.utc(2026, 8, 1),
        ),
      ]);

      final profile = AttendanceIntelligenceService.instance
          .profiles(className: className)
          .firstWhere((p) => p.studentName == 'Marta Case');
      expect(profile.factor(AtRiskFactorIds.behaviour)?.hasScore, isTrue);
      expect(profile.factor(AtRiskFactorIds.behaviour)!.score, 65);
      expect(profile.level, RiskLevel.supportWatch);
    },
  );

  test('admin custom factor and staff score expand the at-risk rule', () async {
    const className = 'Grade 9Z-CUS';
    _seedSessions(
      className: className,
      students: {
        'Sara Home': [
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
        ],
      },
      start: DateTime.utc(2026, 8, 3),
    );
    _seedGrades(className, {'Sara Home': 88});

    final intel = AttendanceIntelligenceService.instance;
    await intel.savePolicy(
      AtRiskPolicy.defaults.withFactor(
        const AtRiskFactor(
          id: 'home_support',
          label: 'Home support',
          weight: 60,
          threshold: 75,
          custom: true,
        ),
      ),
    );
    await intel.saveAssessment(
      const AtRiskAssessment(
        studentName: 'Sara Home',
        className: className,
        status: AtRiskAssessmentStatus.watching,
        notes: 'Parents missed two check-ins.',
        scores: {'home_support': 20, AtRiskFactorIds.participation: 20},
      ),
    );

    final profile = intel
        .profiles(className: className)
        .firstWhere((p) => p.studentName == 'Sara Home');
    expect(profile.factor('home_support')?.fails, isTrue);
    expect(profile.level, RiskLevel.atRisk);
    expect(profile.assessment?.notes, contains('Parents missed'));
  });

  testWidgets('staff can expand a student card and save an assessment', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    const profile = StudentRiskProfile(
      studentName: 'Abel Review',
      className: 'Grade 9Z-UI',
      level: RiskLevel.atRisk,
      present: 0,
      late: 0,
      absent: 4,
      sessions: 4,
      absenceRate: 1,
      lateRate: 0,
      attendanceRate: 0,
      consecutiveAbsences: 4,
      gradeAverage: 40,
      hasGrades: true,
      patterns: [],
      factorScores: [
        AtRiskFactorScore(
          id: AtRiskFactorIds.grade,
          label: 'Grades',
          weight: 40,
          threshold: 75,
          score: 40,
          detail: 'Markbook average vs 75%',
        ),
        AtRiskFactorScore(
          id: AtRiskFactorIds.attendance,
          label: 'Attendance',
          weight: 30,
          threshold: 85,
          score: 0,
          detail: 'Present 0% vs 85%',
        ),
      ],
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AtRiskStudentCard(profile: profile, canAssess: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Abel Review'));
    await tester.pumpAndSettle();

    expect(find.text('Evaluate and assess'), findsOneWidget);
    expect(find.text('Save assessment'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('at-risk-assessment-notes')),
      'Called the family.',
    );
    await tester.ensureVisible(find.text('Save assessment'));
    await tester.tap(find.text('Save assessment'));
    await tester.pumpAndSettle();

    expect(
      AttendanceIntelligenceService.instance
          .assessmentFor(className: 'Grade 9Z-UI', studentName: 'Abel Review')
          ?.notes,
      'Called the family.',
    );
  });

  testWidgets('admins get an expandable rules panel with extra factors', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AtRiskPolicyPanel(canManage: true),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('At-risk rules'));
    await tester.pumpAndSettle();

    expect(find.text('Grades'), findsOneWidget);
    expect(find.text('Participation'), findsOneWidget);
    expect(find.text('Behaviour'), findsOneWidget);
    expect(find.text('Add a custom factor'), findsOneWidget);
    expect(find.text('Save rules'), findsOneWidget);
  });

  test('at-risk rides the attendance module', () {
    expect(ModuleAccess.canView('at_risk'), isTrue);
    expect(ModuleAccess.canManage('at_risk'), isTrue);
    expect(ModuleAccess.normalize('at_risk'), 'attendance');
    expect(ModuleAccess.normalize('attendance_insights'), 'attendance');

    AuthService.currentUser = RegisteredUser(
      username: 'owner.intel',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: 'TB-001',
    );
    final ids = webErpNavItemsForCurrentUser().map((e) => e.id).toSet();
    expect(ids, contains('at_risk'));
    expect(ids, contains('attendance'));
  });
}

void _seedSessions({
  required String className,
  required Map<String, List<AttendanceStatus>> students,
  required DateTime start,
}) {
  final days = students.values
      .map((s) => s.length)
      .fold<int>(0, (a, b) => a > b ? a : b);
  SchoolDataService.instance.applyPersistedAttendance([
    for (var i = 0; i < days; i++)
      AttendanceSession(
        className: className,
        date: start.add(Duration(days: i)),
        conductedBy: 'Ms. Test',
        entries: [
          for (final entry in students.entries)
            if (i < entry.value.length)
              StudentAttendanceEntry(
                studentName: entry.key,
                status: entry.value[i],
              ),
        ],
      ),
  ]);
}

void _seedGrades(String className, Map<String, double> averages) {
  SchoolDataService.instance.applyPersistedGradeReports([
    for (final entry in averages.entries)
      StudentGradeReport(
        studentName: entry.key,
        className: className,
        term: 'Term 1',
        subjects: [
          SubjectGrade(subject: 'Science', score: entry.value, maxScore: 100),
        ],
      ),
  ]);
}
