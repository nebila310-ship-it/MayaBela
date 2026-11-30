import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/models/curriculum_models.dart';
import 'package:mayabela/models/lesson_plan_models.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/curriculum_service.dart';
import 'package:mayabela/services/dashboard_badge_service.dart';
import 'package:mayabela/services/exam_service.dart';
import 'package:mayabela/services/lesson_plan_service.dart';
import 'package:mayabela/services/notification_service.dart';
import 'package:mayabela/services/rbac/module_access.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/web_erp/config/web_erp_nav_config.dart';
import 'package:mayabela/services/rbac/school_module_catalog.dart';
import 'package:mayabela/web_erp/pages/web_academic_hub_page.dart';
import 'package:mayabela/web_erp/pages/web_approvals_page.dart';
import 'package:mayabela/web_erp/router/web_erp_router.dart';
import 'package:mayabela/web_erp/widgets/lesson_plan_approval_desk.dart';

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

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    LessonPlanService.resetForTests();
    CurriculumService.resetForTests();
    ExamService.resetForTests();
    NotificationService.instance.resetForTests();
    AuthService.currentUser = null;
    SchoolRoleCatalogService.instance.resetForTests();
    SchoolRoleCatalogService.instance.putEmptyForTests(schoolId);
  });

  tearDown(() {
    AuthService.currentUser = null;
    SchoolRoleCatalogService.instance.resetForTests();
  });

  test('Approvals is an ERP tile with a real page', () {
    signIn(username: 'owner', roleKey: AuthService.roleAdmin);
    expect(
      webErpAllNavItems.any((item) => item.id == 'approvals'),
      isTrue,
    );
    expect(
      webErpNavItemsForCurrentUser().map((e) => e.id),
      contains('approvals'),
    );
    expect(WebErpRouter.pageFor('approvals'), isA<WebApprovalsPage>());
    expect(WebErpRouter.pageFor('academic'), isA<WebAcademicHubPage>());
    final academics = webErpAllNavItems
        .where((item) => item.section == 'Academics')
        .map((item) => item.id)
        .toList();
    expect(academics.take(2).toList(), ['academic', 'approvals']);
  });

  test('Department Head and VP see Approvals; a classroom teacher does not', () {
    signIn(
      username: 'dh.desk',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.departmentHead],
    );
    expect(ModuleAccess.canView('approvals'), isTrue);

    signIn(
      username: 'vp.desk',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.vicePresident],
    );
    expect(ModuleAccess.canView('approvals'), isTrue);
    expect(ModuleAccess.canManage('approvals'), isTrue);

    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    expect(ModuleAccess.canView('approvals'), isFalse);
  });

  test('Approvals badge is pending lesson plans plus pending grades', () async {
    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    final plan = await LessonPlanService.instance.createPlan(
      title: 'Plant parts',
      className: 'Grade 4A',
      subject: 'Science',
      schoolId: schoolId,
    );
    await LessonPlanService.instance.submitForReview(plan.id);

    signIn(
      username: 'dh.desk',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.departmentHead],
    );
    expect(LessonPlanService.instance.pendingReviewCount(schoolId), 1);
    expect(
      DashboardBadgeService.instance.countFor('approvals'),
      1 +
          SchoolDataService.instance.pendingGradeApprovalCount(
            schoolId: schoolId,
          ),
    );
  });

  testWidgets('Approvals hub lets staff pick lesson-plan or grade workflow',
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

    expect(find.text('Lesson plans'), findsWidgets);
    expect(find.text('Grade approval'), findsOneWidget);
    expect(find.text('Draft exams'), findsOneWidget);
    expect(find.text('Waiting for review (0)'), findsOneWidget);
    expect(find.text('Lesson plan workflow'), findsOneWidget);
    expect(find.text('Reviewed by'), findsWidgets);
    expect(find.text('Approved by'), findsWidgets);
    expect(find.text('Teacher prepares'), findsWidgets);
    expect(find.text('Parents see it'), findsOneWidget);
    expect(find.textContaining('Department Head'), findsWidgets);
    expect(find.textContaining('Vice Principal'), findsWidgets);
    expect(find.text('Save workflow'), findsOneWidget);

    await tester.tap(find.text('Grade approval'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Grade approval workflow'), findsOneWidget);
    expect(find.text('Teacher enters marks'), findsOneWidget);
    expect(find.text('Reviewed and approved by'), findsOneWidget);
    expect(find.text('Parents see grades'), findsOneWidget);
    expect(find.text('Who reviewed and who approved'), findsOneWidget);
    expect(find.text('Save workflow'), findsOneWidget);
  });

  testWidgets('lesson-plan desk shows who reviewed and who approved',
      (tester) async {
    await AppLocale.instance.load();
    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    final plan = await LessonPlanService.instance.createPlan(
      title: 'Plant parts',
      className: 'Grade 4A',
      subject: 'Science',
      schoolId: schoolId,
    );
    await LessonPlanService.instance.submitForReview(plan.id);

    signIn(
      username: 'dh.review',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.departmentHead],
    );
    await CurriculumService.instance.reviewLessonPlan(
      lessonPlanId: plan.id,
      decision: LessonPlanReviewDecision.reviewed,
      notes: 'Looks complete',
    );

    signIn(
      username: 'vp.approve',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.vicePresident],
    );
    await CurriculumService.instance.reviewLessonPlan(
      lessonPlanId: plan.id,
      decision: LessonPlanReviewDecision.approved,
    );

    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LessonPlanApprovalDesk(),
          ),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('Who reviewed and who approved'), findsOneWidget);
    expect(find.textContaining('Reviewed by dh.review'), findsWidgets);
    expect(find.textContaining('Approved by vp.approve'), findsWidgets);
    expect(find.textContaining('Plant parts'), findsWidgets);
    expect(plan.reviewStatus, LessonPlanReviewStatus.approved);
  });

  test('school pack with Academic Management still shows Approvals', () {
    expect(
      SchoolModuleCatalog.isEnabledFor({'academic', 'students'}, 'approvals'),
      isTrue,
    );
    expect(
      SchoolModuleCatalog.isEnabledFor({'examinations'}, 'approvals'),
      isTrue,
    );
    expect(
      SchoolModuleCatalog.isEnabledFor({'finance'}, 'approvals'),
      isFalse,
    );
  });

  testWidgets('Academic Management opens on Approvals & workflow',
      (tester) async {
    await AppLocale.instance.load();
    signIn(username: 'owner', roleKey: AuthService.roleAdmin);
    tester.view.physicalSize = const Size(1400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: WebAcademicHubPage())),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    expect(find.text('Academic Management'), findsOneWidget);
    expect(find.text('Approvals & workflow'), findsWidgets);
    expect(find.text('Lesson plans'), findsWidgets);
    expect(find.text('Grade approval'), findsOneWidget);
    expect(find.text('Classes'), findsOneWidget);
  });
}
