import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/announcement.dart';
import 'package:mayabela/models/attendance_intelligence_models.dart';
import 'package:mayabela/models/discipline_case.dart';
import 'package:mayabela/models/teacher_features.dart';
import 'package:mayabela/services/attendance_intelligence_service.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/discipline_service.dart';
import 'package:mayabela/services/rbac/module_access.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/school_data_service.dart';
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
    AttendanceIntelligenceService.resetForTests();
    DisciplineService.instance.resetForTests();
    AuthService.currentUser = RegisteredUser(
      username: 'vp.intel',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: 'TB-001',
      staffRoles: const [StaffRoles.vicePresident],
    );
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
      band: StandingBand.red,
      standing: 40,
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
    expect(copy.band, StandingBand.red);
  });

  test('grade and attendance come from live data until teachers score', () {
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
    expect(intel.atRiskFlags(className: andClass), isEmpty);

    final amina = intel
        .profiles(className: andClass)
        .firstWhere((p) => p.studentName == 'Amina Hailu');
    expect(amina.factor(AtRiskFactorIds.grade)?.score, 38);
    expect(amina.factor(AtRiskFactorIds.attendance)?.score, 0);
    expect(amina.factor(AtRiskFactorIds.participation)?.hasScore, isFalse);
    expect(amina.band, StandingBand.pending);
    expect(amina.patterns.any((p) => p.kind == AbsencePatternKind.consecutiveAbsences), isTrue);
    expect(amina.patterns.any((p) => p.kind == AbsencePatternKind.chronicAbsence), isTrue);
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

  test('students and parents never see at-risk flags', () async {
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
    await _scoreTeacher(
      className: hiddenClass,
      studentName: 'Hidden Risk',
      participation: 30,
      behaviour: 30,
    );
    expect(
      AttendanceIntelligenceService.instance.atRiskCount(className: hiddenClass),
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
      AttendanceIntelligenceService.instance.teacherInsights(className: hiddenClass),
      isEmpty,
    );

    AuthService.currentUser = RegisteredUser(
      username: 'parent.sara',
      password: 'x',
      roleKey: AuthService.roleParent,
      schoolId: 'TB-001',
    );
    expect(
      AttendanceIntelligenceService.instance.atRiskFlags(className: hiddenClass),
      isEmpty,
    );
  });

  test('teacher insights compare high-absence marks to the rest of the class', () {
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
    _seedGrades(insightClass, {
      'Low Both': 40,
      'Present High': 90,
    });

    final insight = AttendanceIntelligenceService.instance
        .teacherInsights(className: insightClass)
        .single;
    expect(insight.atRiskCount, 0);
    expect(insight.highAbsenceGradeAverage, 40);
    expect(insight.othersGradeAverage, 90);
    expect(insight.note, contains('high absence'));
  });

  test('analytics never write grades or exam scores', () {
    final before = SchoolDataService.instance.getAllGradeReports().length;
    AttendanceIntelligenceService.instance.profiles(className: insightClass);
    AttendanceIntelligenceService.instance.teacherInsights(className: insightClass);
    expect(SchoolDataService.instance.getAllGradeReports(), hasLength(before));
  });

  test('four-factor average uses red / orange / green bands', () {
    final policy = AtRiskPolicy.defaults;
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

    List<AtRiskFactorScore> four(double g, double a, double p, double b) => [
          score(AtRiskFactorIds.grade, g),
          score(AtRiskFactorIds.attendance, a),
          score(AtRiskFactorIds.participation, p),
          score(AtRiskFactorIds.behaviour, b),
        ];

    expect(policy.fourFactorAverage(four(40, 40, 40, 40)), 40);
    expect(policy.bandFor(four(40, 40, 40, 40)), StandingBand.red);
    expect(policy.classify(four(40, 40, 40, 40)), RiskLevel.atRisk);

    expect(policy.fourFactorAverage(four(80, 80, 80, 80)), 80);
    expect(policy.bandFor(four(80, 80, 80, 80)), StandingBand.orange);

    expect(policy.fourFactorAverage(four(90, 90, 90, 90)), 90);
    expect(policy.bandFor(four(90, 90, 90, 90)), StandingBand.green);
    expect(policy.classify(four(90, 90, 90, 90)), RiskLevel.clear);

    expect(policy.fourFactorAverage(four(85, 85, 85, 85)), 85);
    expect(policy.bandFor(four(85, 85, 85, 85)), StandingBand.orange);

    expect(
      policy.fourFactorAverage([
        score(AtRiskFactorIds.grade, 90),
        score(AtRiskFactorIds.attendance, 90),
      ]),
      isNull,
    );
    expect(
      policy.bandFor([
        score(AtRiskFactorIds.grade, 90),
        score(AtRiskFactorIds.attendance, 90),
      ]),
      StandingBand.pending,
    );
  });

  test('teacher scores complete the four-factor band and sort reds first',
      () async {
    const className = 'Grade 9Z-BAND';
    _seedSessions(
      className: className,
      students: {
        'Red Student': [
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
        ],
        'Orange Student': [
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
        ],
        'Green Student': [
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
          AttendanceStatus.present,
        ],
      },
      start: DateTime.utc(2026, 8, 3),
    );
    _seedGrades(className, {
      'Red Student': 40,
      'Orange Student': 80,
      'Green Student': 92,
    });
    await _scoreTeacher(
      className: className,
      studentName: 'Red Student',
      participation: 40,
      behaviour: 40,
    );
    await _scoreTeacher(
      className: className,
      studentName: 'Orange Student',
      participation: 80,
      behaviour: 80,
    );
    await _scoreTeacher(
      className: className,
      studentName: 'Green Student',
      participation: 90,
      behaviour: 90,
    );

    final scored = AttendanceIntelligenceService.instance
        .scoredProfiles(className: className);
    expect(scored.map((p) => p.studentName), [
      'Red Student',
      'Orange Student',
      'Green Student',
    ]);
    expect(scored[0].band, StandingBand.red);
    expect(scored[0].isAtRisk, isTrue);
    expect(scored[1].band, StandingBand.orange);
    expect(scored[2].band, StandingBand.green);
    expect(scored[0].standing, 55);
    expect(scored[1].standing, 85);
    expect(scored[2].standing, closeTo(93, 0.1));
  });

  test('incidents are listed for the teacher and do not auto-score behaviour',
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
    expect(profile.factor(AtRiskFactorIds.behaviour)?.hasScore, isFalse);
    expect(profile.incidents, hasLength(1));
    expect(profile.incidents.first.title, 'Disruption');
    expect(profile.band, StandingBand.pending);
  });

  testWidgets('staff can expand a student card and save an assessment',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final profile = StudentRiskProfile(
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
      band: StandingBand.red,
      standing: 40,
      patterns: [],
      incidents: [
        BehaviourIncident(
          id: 'dc-1',
          title: 'Disruption',
          kindLabel: 'Behaviour',
          statusLabel: 'submitted',
          createdAt: DateTime.utc(2026, 8, 1),
          description: 'Talking over the lesson',
        ),
      ],
      factorScores: [
        AtRiskFactorScore(
          id: AtRiskFactorIds.grade,
          label: 'Grades',
          weight: 25,
          threshold: 75,
          score: 40,
          detail: 'From markbook average',
        ),
        AtRiskFactorScore(
          id: AtRiskFactorIds.attendance,
          label: 'Attendance',
          weight: 25,
          threshold: 85,
          score: 0,
          detail: 'From smart attendance',
        ),
        AtRiskFactorScore(
          id: AtRiskFactorIds.participation,
          label: 'Participation',
          weight: 25,
          threshold: 75,
          detail: 'Teacher enters the participation score',
        ),
        AtRiskFactorScore(
          id: AtRiskFactorIds.behaviour,
          label: 'Behaviour',
          weight: 25,
          threshold: 75,
          detail: '1 incident to date — teacher enters the score',
        ),
      ],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: AtRiskStudentCard(
              profile: profile,
              canAssess: true,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Abel Review'));
    await tester.pumpAndSettle();

    expect(find.text('Teacher scores'), findsOneWidget);
    expect(find.text('Save teacher scores'), findsOneWidget);
    expect(find.text('Behavioural incidents to date'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('score-Abel Review-participation')),
      '70',
    );
    await tester.enterText(
      find.byKey(const Key('score-Abel Review-behaviour')),
      '60',
    );
    await tester.enterText(
      find.byKey(const Key('at-risk-assessment-notes')),
      'Called the family.',
    );
    await tester.ensureVisible(find.text('Save teacher scores'));
    await tester.tap(find.text('Save teacher scores'));
    await tester.pumpAndSettle();

    expect(
      AttendanceIntelligenceService.instance
          .assessmentFor(className: 'Grade 9Z-UI', studentName: 'Abel Review')
          ?.notes,
      'Called the family.',
    );
    expect(
      AttendanceIntelligenceService.instance
          .assessmentFor(className: 'Grade 9Z-UI', studentName: 'Abel Review')
          ?.scores[AtRiskFactorIds.participation],
      70,
    );
  });

  testWidgets('admins get an expandable rules panel with extra factors',
      (tester) async {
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
  final days = students.values.map((s) => s.length).fold<int>(0, (a, b) => a > b ? a : b);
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

Future<void> _scoreTeacher({
  required String className,
  required String studentName,
  required double participation,
  required double behaviour,
}) {
  return AttendanceIntelligenceService.instance.saveAssessment(
    AtRiskAssessment(
      studentName: studentName,
      className: className,
      scores: {
        AtRiskFactorIds.participation: participation,
        AtRiskFactorIds.behaviour: behaviour,
      },
    ),
  );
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
