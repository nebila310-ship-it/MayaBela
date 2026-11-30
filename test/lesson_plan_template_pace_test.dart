import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/models/academic_term.dart';
import 'package:mayabela/models/lesson_plan_models.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/lesson_plan_pace_service.dart';
import 'package:mayabela/services/lesson_plan_service.dart';
import 'package:mayabela/services/lesson_plan_template_service.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/theme/classroom_palette.dart';
import 'package:mayabela/web_erp/widgets/lesson_plan_pace_chip.dart';
import 'package:mayabela/web_erp/widgets/lesson_plan_progress_board.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'TB-001';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LessonPlanService.resetForTests();
    SchoolRoleCatalogService.instance.resetForTests();
    SchoolRoleCatalogService.instance.putEmptyForTests(schoolId);
    LessonPlanPace.resetClock();
    AuthService.currentUser = RegisteredUser(
      username: 'teacher.sci',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: schoolId,
      fullName: 'Science Teacher',
    );
  });

  tearDown(() {
    AuthService.currentUser = null;
    LessonPlanPace.resetClock();
  });

  test('weekly template round-trips so the system can read the file', () {
    final monday = DateTime(2026, 9, 7);
    final bytes = LessonPlanTemplateService.buildWorkbookBytes(
      cadence: LessonPlanCadence.weekly,
      className: 'Grade 4A',
      subject: 'Science',
      academicYear: '2025/2026',
      termLabel: 'Term 1',
      weekStarts: [monday],
    );
    expect(LessonPlanTemplateService.looksLikeTemplate(bytes), isTrue);
    final draft = LessonPlanTemplateService.parseBytes(bytes);
    expect(draft.rows, hasLength(1));
    expect(draft.rows.single.className, 'Grade 4A');
    expect(draft.rows.single.subject, 'Science');
    expect(draft.rows.single.weekStart, monday);
    expect(draft.rows.single.termLabel, 'Term 1');
  });

  test('year/term template has one row per Monday in the window', () {
    final weeks = [
      DateTime(2026, 9, 7),
      DateTime(2026, 9, 14),
      DateTime(2026, 9, 21),
    ];
    final bytes = LessonPlanTemplateService.buildWorkbookBytes(
      cadence: LessonPlanCadence.term,
      className: 'Grade 2A',
      subject: 'Physical Education',
      weekStarts: weeks,
    );
    final draft = LessonPlanTemplateService.parseBytes(bytes);
    expect(draft.rows.map((r) => r.weekStart), weeks);
    expect(draft.rows.map((r) => r.weekNumber), [1, 2, 3]);
  });

  test('upload fills weekly plans instead of typing each box', () async {
    final monday = DateTime(2026, 9, 7);
    final bytes = LessonPlanTemplateService.buildWorkbookBytes(
      cadence: LessonPlanCadence.weekly,
      className: 'Grade 4A',
      subject: 'Science',
      weekStarts: [monday],
    );
    final draft = LessonPlanTemplateService.parseBytes(bytes);
    final filled = [
      LessonPlanTemplateRow(
        weekStart: draft.rows.single.weekStart,
        weekNumber: 1,
        className: 'Grade 4A',
        subject: 'Science',
        title: 'Plant parts',
        objectives: 'Name the parts of a plant',
        activities: 'Label a diagram',
        termLabel: 'Term 1',
      ),
    ];
    final imported = await LessonPlanService.instance.importTemplateRows(filled);
    expect(imported, hasLength(1));
    expect(imported.single.title, 'Plant parts');
    expect(imported.single.objectives, 'Name the parts of a plant');
    expect(imported.single.parsedFromTemplate, isTrue);
    expect(imported.single.isPrepared, isTrue);
  });

  test('pace is late, on track, or ahead against the term calendar', () {
    LessonPlanPace.clock = () => DateTime(2026, 10, 5); // week 5 of Term 1 fallback
    final term = AcademicTerm(
      id: 't1',
      name: 'Term 1',
      startDate: DateTime(2026, 9, 7),
      endDate: DateTime(2026, 12, 14),
    );
    expect(LessonPlanPace.expectedWeekIndex(term, DateTime(2026, 10, 5)), 5);

    LessonPlan latePlan(DateTime week) => LessonPlan(
          id: 'LP-late',
          schoolId: schoolId,
          title: 'Empty past week',
          className: 'Grade 4A',
          subject: 'Science',
          weekStart: week,
          createdAt: week,
          updatedAt: week,
        );
    expect(
      LessonPlanPace.forPlan(
        latePlan(DateTime(2026, 9, 7)),
        now: DateTime(2026, 10, 5),
      ),
      LessonPlanPaceStatus.late,
    );

    final current = LessonPlan(
      id: 'LP-now',
      schoolId: schoolId,
      title: 'This week',
      className: 'Grade 4A',
      subject: 'Science',
      weekStart: DateTime(2026, 10, 5),
      objectives: 'Keep going',
      createdAt: DateTime(2026, 10, 5),
      updatedAt: DateTime(2026, 10, 5),
    );
    expect(
      LessonPlanPace.forPlan(current, now: DateTime(2026, 10, 5)),
      LessonPlanPaceStatus.onTrack,
    );

    final ahead = LessonPlan(
      id: 'LP-ahead',
      schoolId: schoolId,
      title: 'Next month',
      className: 'Grade 4A',
      subject: 'Science',
      weekStart: DateTime(2026, 11, 2),
      objectives: 'Planned in advance',
      createdAt: DateTime(2026, 10, 5),
      updatedAt: DateTime(2026, 10, 5),
    );
    expect(
      LessonPlanPace.forPlan(ahead, now: DateTime(2026, 10, 5)),
      LessonPlanPaceStatus.ahead,
    );
  });

  test('reviewer groups mark a class late when weekly coverage is behind', () {
    LessonPlanPace.clock = () => DateTime(2026, 10, 5);
    final termStart = DateTime(2026, 9, 7);
    final plans = [
      LessonPlan(
        id: 'LP-1',
        schoolId: schoolId,
        title: 'Week 1',
        className: 'Grade 4A',
        subject: 'Science',
        weekStart: termStart,
        objectives: 'Start',
        createdBy: 'teacher.sci',
        createdAt: termStart,
        updatedAt: termStart,
      ),
    ];
    final groups = LessonPlanPace.groups(
      plans: plans,
      schoolId: schoolId,
      now: DateTime(2026, 10, 5),
    );
    expect(groups, hasLength(1));
    expect(groups.single.status, LessonPlanPaceStatus.late);
    expect(groups.single.behindBy, greaterThan(0));
  });

  testWidgets('approvals progress board shows late red copy', (tester) async {
    await AppLocale.instance.load();
    LessonPlanPace.clock = () => DateTime(2026, 10, 5);
    final week = DateTime(2026, 9, 7);
    final plans = [
      LessonPlan(
        id: 'LP-board',
        schoolId: schoolId,
        title: 'Only week 1',
        className: 'Grade 4A',
        subject: 'Science',
        weekStart: week,
        objectives: 'Start',
        createdBy: 'teacher.sci',
        createdAt: week,
        updatedAt: week,
      ),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: LessonPlanProgressBoard(plans: plans, schoolId: schoolId),
        ),
      ),
    );
    expect(find.text('Progress against the weekly plan'), findsOneWidget);
    expect(find.textContaining('Late by'), findsOneWidget);
    expect(find.textContaining('Grade 4A'), findsOneWidget);
  });

  testWidgets('pace chips mark late red, on track green, and ahead orange',
      (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              LessonPlanPaceChip(status: LessonPlanPaceStatus.late),
              LessonPlanPaceChip(status: LessonPlanPaceStatus.onTrack),
              LessonPlanPaceChip(status: LessonPlanPaceStatus.ahead),
            ],
          ),
        ),
      ),
    );
    expect(find.text('Late'), findsOneWidget);
    expect(find.text('On track'), findsOneWidget);
    expect(find.text('Ahead'), findsOneWidget);
    expect(LessonPlanPace.colorOf(LessonPlanPaceStatus.late), ClassroomPalette.red);
    expect(
      LessonPlanPace.colorOf(LessonPlanPaceStatus.onTrack),
      ClassroomPalette.green,
    );
    expect(
      LessonPlanPace.colorOf(LessonPlanPaceStatus.ahead),
      ClassroomPalette.orange,
    );
  });
}
