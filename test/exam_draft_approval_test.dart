import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/models/exam_models.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/curriculum_service.dart';
import 'package:mayabela/services/dashboard_badge_service.dart';
import 'package:mayabela/services/exam_paper_print_service.dart';
import 'package:mayabela/services/exam_service.dart';
import 'package:mayabela/services/notification_service.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/web_erp/pages/web_approvals_page.dart';
import 'package:mayabela/web_erp/widgets/exam_draft_board.dart';
import 'package:mayabela/web_erp/widgets/exam_paper_approval_desk.dart';
import 'package:mayabela/web_erp/widgets/exam_paper_staff_preview.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'TB-001';

  void signIn({
    required String username,
    required String roleKey,
    List<String> staffRoles = const [],
  }) {
    AuthService.currentUser = RegisteredUser(
      username: username,
      password: 'x',
      roleKey: roleKey,
      schoolId: schoolId,
      staffRoles: staffRoles,
      fullName: username,
    );
  }

  Future<ExamPaper> preparePaper({
    String coverageLabel = '',
    String? curriculumUnitId,
  }) async {
    final question = await ExamService.instance.createQuestion(
      subject: 'Science',
      prompt: 'Water freezes at which temperature?',
      type: ExamQuestionType.mcq,
      points: 5,
      choices: const [
        ExamChoice(id: 'A', text: '0 degrees C'),
        ExamChoice(id: 'B', text: '100 degrees C'),
      ],
      correctChoiceId: 'A',
      attachmentPaths: const [
        'exam_question_attachments/question_sheet.pdf',
      ],
      schoolId: schoolId,
    );
    return ExamService.instance.createPaper(
      title: 'Grade 4A Science midterm',
      className: 'Grade 4A',
      subject: 'Science',
      questionIds: [question.id],
      attachmentPaths: const [
        'exam_paper_attachments/grade4_science_midterm.xlsx',
      ],
      schoolId: schoolId,
      coverageLabel: coverageLabel,
      curriculumUnitId: curriculumUnitId,
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ExamService.resetForTests();
    CurriculumService.resetForTests();
    NotificationService.instance.resetForTests();
    AuthService.currentUser = null;
    SchoolRoleCatalogService.instance.resetForTests();
    SchoolRoleCatalogService.instance.putEmptyForTests(schoolId);
  });

  tearDown(() {
    AuthService.currentUser = null;
    SchoolRoleCatalogService.instance.resetForTests();
  });

  test('teacher submit is visible to selected roles and never to parents',
      () async {
    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    final paper = await preparePaper();
    await ExamService.instance.submitPaperForReview(paper.id);
    expect(paper.isAwaitingReview, isTrue);
    expect(paper.isPrintReady, isFalse);

    signIn(
      username: 'dh.desk',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.departmentHead],
    );
    expect(ExamService.instance.canViewPaper(paper), isTrue);
    expect(ExamService.instance.pendingExamReviewCount(schoolId), 1);
    expect(
      ExamService.instance.draftGroups(schoolId).single.className,
      'Grade 4A',
    );
    expect(
      ExamService.instance.draftGroups(schoolId).single.subject,
      'Science',
    );

    signIn(username: 'parent.abebe', roleKey: AuthService.roleParent);
    expect(ExamService.instance.canViewPaper(paper), isFalse);
    expect(
      ExamService.instance.openPapersForClass('Grade 4A', schoolId: schoolId),
      isEmpty,
    );

    signIn(username: 'sara.student', roleKey: AuthService.roleStudent);
    expect(ExamService.instance.canViewPaper(paper), isFalse);
    expect(
      () => ExamService.instance.startAttempt(
        paperId: paper.id,
        studentName: 'Sara Bekele',
      ),
      throwsStateError,
    );
  });

  test('cannot open a sitting until the paper is approved', () async {
    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    final paper = await preparePaper();
    expect(
      () => ExamService.instance.setPaperStatus(
        paper.id,
        ExamPaperStatus.published,
      ),
      throwsStateError,
    );
    await ExamService.instance.submitPaperForReview(paper.id);
    signIn(username: 'owner', roleKey: AuthService.roleAdmin);
    await ExamService.instance.reviewPaper(
      paperId: paper.id,
      decision: ExamPaperReviewDecision.approved,
    );
    expect(paper.isPrintReady, isTrue);
    expect(paper.status, ExamPaperStatus.draft);
    await ExamService.instance.setPaperStatus(
      paper.id,
      ExamPaperStatus.published,
    );
    expect(paper.isPublished, isTrue);
  });

  test('department head reviews then VP approves for print', () async {
    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    final paper = await preparePaper();
    await ExamService.instance.submitPaperForReview(paper.id);

    signIn(
      username: 'dh.review',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.departmentHead],
    );
    await ExamService.instance.reviewPaper(
      paperId: paper.id,
      decision: ExamPaperReviewDecision.reviewed,
      notes: 'Clear questions',
    );
    expect(paper.isAwaitingApproval, isTrue);

    signIn(
      username: 'vp.approve',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.vicePresident],
    );
    await ExamService.instance.reviewPaper(
      paperId: paper.id,
      decision: ExamPaperReviewDecision.approved,
    );
    expect(paper.isPrintReady, isTrue);
    expect(paper.reviews, hasLength(2));
    final pdf = await ExamPaperPrintService.buildPdf(paper);
    expect(pdf, isNotEmpty);
    expect(
      ExamPaperPrintService.fileNameFor(paper),
      contains('Grade_4A'),
    );
  });

  test('approvals badge includes pending draft exams', () async {
    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    final paper = await preparePaper();
    await ExamService.instance.submitPaperForReview(paper.id);
    signIn(
      username: 'dh.desk',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.departmentHead],
    );
    expect(
      DashboardBadgeService.instance.countFor('approvals'),
      greaterThanOrEqualTo(1),
    );
  });

  test('legacy maps without review fields still load as drafts', () {
    final paper = ExamPaper.fromMap({
      'id': 'EX-OLD',
      'schoolId': schoolId,
      'title': 'Old paper',
      'className': 'Grade 4A',
      'subject': 'Science',
    });
    expect(paper.reviewStatus, ExamPaperReviewStatus.none);
    expect(paper.reviews, isEmpty);
    expect(paper.coverageLabel, isEmpty);
    expect(paper.curriculumUnitId, isNull);
  });

  test('teacher records the unit or section the draft exam covers', () async {
    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    final unit = await CurriculumService.instance.createUnit(
      title: 'Unit 3 Photosynthesis',
      subject: 'Science',
      className: 'Grade 4A',
      schoolId: schoolId,
    );
    final paper = await preparePaper(
      coverageLabel: 'Unit 3, Section B',
      curriculumUnitId: unit.id,
    );
    expect(paper.coverageLabel, 'Unit 3, Section B');
    expect(paper.curriculumUnitId, unit.id);
    expect(
      ExamService.instance.coverageFor(paper),
      'Unit 3, Section B',
    );
    expect(unit.examPaperIds, contains(paper.id));

    paper.coverageLabel = '';
    expect(
      ExamService.instance.coverageFor(paper),
      'Unit 3 Photosynthesis',
    );
  });

  testWidgets('exam desk shows draft exam tiles by class and subject',
      (tester) async {
    await AppLocale.instance.load();
    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    final paper = await preparePaper();
    await ExamService.instance.submitPaperForReview(paper.id);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ExamDraftBoard(
            groups: ExamService.instance.draftGroups(schoolId),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Draft exams by class and subject'), findsOneWidget);
    expect(find.text('Grade 4A'), findsWidgets);
    expect(find.text('Science'), findsWidgets);
    expect(find.textContaining('waiting'), findsOneWidget);
  });

  testWidgets('approvals hub opens draft exam workflow without parents',
      (tester) async {
    await AppLocale.instance.load();
    signIn(username: 'owner', roleKey: AuthService.roleAdmin);
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: WebApprovalsPage())),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Draft exams'), findsOneWidget);
    await tester.tap(find.text('Draft exams'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Draft exam workflow'), findsOneWidget);
    expect(find.text('Ready for print'), findsOneWidget);
    expect(find.textContaining('Parents never see'), findsWidgets);
    expect(find.text('Waiting for review (0)'), findsWidgets);
  });

  testWidgets('approval desk shows submitted draft and print-ready copy',
      (tester) async {
    await AppLocale.instance.load();
    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    final paper = await preparePaper();
    await ExamService.instance.submitPaperForReview(paper.id);

    signIn(
      username: 'dh.review',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.departmentHead],
    );

    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ExamPaperApprovalDesk(),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Grade 4A Science midterm'), findsWidgets);
    expect(find.textContaining('Waiting for review'), findsWidgets);
    expect(find.byType(ExamDraftBoard), findsOneWidget);
    expect(find.text('Open'), findsWidgets);
  });

  testWidgets('staff preview shows filled questions and files without answers',
      (tester) async {
    await AppLocale.instance.load();
    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    final paper = await preparePaper(
      coverageLabel: 'Unit 3, Section B',
    );
    await ExamService.instance.submitPaperForReview(paper.id);

    signIn(
      username: 'dh.review',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.departmentHead],
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ExamPaperStaffPreview(paper: paper),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(
      find.textContaining('Water freezes at which temperature?'),
      findsOneWidget,
    );
    expect(find.text('A. 0 degrees C'), findsOneWidget);
    expect(find.text('B. 100 degrees C'), findsOneWidget);
    expect(find.text('grade4_science_midterm.xlsx'), findsOneWidget);
    expect(find.text('question_sheet.pdf'), findsOneWidget);
    expect(find.textContaining('Correct answer'), findsNothing);
    expect(find.text('Answer'), findsNothing);
    expect(find.textContaining('Answers are hidden'), findsOneWidget);
    expect(find.textContaining('Parents never see'), findsOneWidget);
    expect(
      find.textContaining('Unit / section covered: Unit 3, Section B'),
      findsOneWidget,
    );
  });

  testWidgets('review opens the filled draft so staff can see what is in it',
      (tester) async {
    await AppLocale.instance.load();
    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    final paper = await preparePaper();
    await ExamService.instance.submitPaperForReview(paper.id);

    signIn(
      username: 'dh.review',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.departmentHead],
    );

    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: ExamPaperApprovalDesk(),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('Open').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.byKey(const Key('exam-staff-preview')), findsOneWidget);
    expect(
      find.textContaining('Water freezes at which temperature?'),
      findsWidgets,
    );
    expect(find.text('A. 0 degrees C'), findsOneWidget);
    expect(find.textContaining('Correct answer'), findsNothing);
    expect(find.text('Close'), findsOneWidget);
  });

  testWidgets('parent cannot open a draft exam preview', (tester) async {
    await AppLocale.instance.load();
    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    final paper = await preparePaper();
    await ExamService.instance.submitPaperForReview(paper.id);

    signIn(username: 'parent.abebe', roleKey: AuthService.roleParent);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showExamPaperStaffPreview(context, paper),
              child: const Text('Try open'),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Try open'));
    await tester.pump();

    expect(find.byKey(const Key('exam-staff-preview')), findsNothing);
    expect(
      find.textContaining('Parents and students cannot open'),
      findsOneWidget,
    );
  });
}
