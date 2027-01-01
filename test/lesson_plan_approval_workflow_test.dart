import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/models/curriculum_models.dart';
import 'package:mayabela/models/lesson_plan_models.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/curriculum_service.dart';
import 'package:mayabela/services/lesson_plan_service.dart';
import 'package:mayabela/services/notification_service.dart';
import 'package:mayabela/services/rbac/module_access.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/web_erp/widgets/lesson_plan_workflow_config_card.dart';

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
    NotificationService.instance.resetForTests();
    AuthService.currentUser = null;
    SchoolRoleCatalogService.instance.resetForTests();
    SchoolRoleCatalogService.instance.putEmptyForTests(schoolId);
  });

  tearDown(() {
    AuthService.currentUser = null;
    SchoolRoleCatalogService.instance.resetForTests();
  });

  test('Department Head is a built-in office role on academic desks', () {
    final role = StaffRoles.lookup(StaffRoles.departmentHead);
    expect(role, isNotNull);
    expect(role!.labelEn, 'Department Head');
    expect(StaffRoles.idPrefixFor(StaffRoles.departmentHead), 'DH');

    signIn(
      username: 'dh.desk',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.departmentHead],
    );
    expect(ModuleAccess.canView('lesson_plans'), isTrue);
    expect(ModuleAccess.canManage('lesson_plans'), isTrue);
    expect(ModuleAccess.canView('academic'), isTrue);
    expect(ModuleAccess.canManage('academic'), isTrue);
  });

  test('defaults are Department Head review then Vice Principal approval', () {
    expect(
      SchoolRoleCatalogService.instance.lessonPlanReviewerRoleKey(
        schoolId: schoolId,
      ),
      StaffRoles.departmentHead,
    );
    expect(
      SchoolRoleCatalogService.instance.lessonPlanApproverRoleKey(
        schoolId: schoolId,
      ),
      StaffRoles.vicePresident,
    );
  });

  test('school owner can pick reviewer and approver from existing roles',
      () async {
    signIn(username: 'owner', roleKey: AuthService.roleAdmin);
    final err = await SchoolRoleCatalogService.instance.setLessonPlanWorkflow(
      reviewerRoleKey: StaffRoles.sectionDirector,
      approverRoleKey: StaffRoles.principal,
      schoolId: schoolId,
    );
    expect(err, isNull);
    expect(
      SchoolRoleCatalogService.instance.lessonPlanReviewerRoleKey(
        schoolId: schoolId,
      ),
      StaffRoles.sectionDirector,
    );
    expect(
      SchoolRoleCatalogService.instance.lessonPlanApproverRoleKey(
        schoolId: schoolId,
      ),
      StaffRoles.principal,
    );
  });

  test('Full Access can set the workflow; a classroom teacher cannot', () async {
    signIn(
      username: 'fa.user',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.fullAccess],
    );
    expect(
      SchoolRoleCatalogService.instance.currentUserCanConfigureLessonPlanWorkflow,
      isTrue,
    );
    expect(
      await SchoolRoleCatalogService.instance.setLessonPlanWorkflow(
        reviewerRoleKey: StaffRoles.qualityAssurance,
        approverRoleKey: StaffRoles.vicePresident,
        schoolId: schoolId,
      ),
      isNull,
    );

    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    expect(
      SchoolRoleCatalogService.instance.currentUserCanConfigureLessonPlanWorkflow,
      isFalse,
    );
    expect(
      await SchoolRoleCatalogService.instance.setLessonPlanWorkflow(
        reviewerRoleKey: StaffRoles.librarian,
        approverRoleKey: StaffRoles.principal,
        schoolId: schoolId,
      ),
      'not_allowed',
    );
    expect(
      SchoolRoleCatalogService.instance.lessonPlanReviewerRoleKey(
        schoolId: schoolId,
      ),
      StaffRoles.qualityAssurance,
    );
  });

  test('teacher submit stays draft until the approver publishes', () async {
    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    final plan = await LessonPlanService.instance.createPlan(
      title: 'Plant parts',
      className: 'Grade 4A',
      subject: 'Science',
      schoolId: schoolId,
    );
    await LessonPlanService.instance.submitForReview(plan.id);
    expect(plan.status, LessonPlanStatus.draft);
    expect(plan.reviewStatus, LessonPlanReviewStatus.pending);
    expect(
      LessonPlanService.instance.awaitingReviewCount(schoolId),
      1,
    );

    signIn(username: 'parent.4a', roleKey: AuthService.roleParent);
    expect(
      LessonPlanService.instance.publishedForClass(
        'Grade 4A',
        schoolId: schoolId,
      ),
      isEmpty,
    );

    signIn(
      username: 'vp.skip',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.vicePresident],
    );
    await expectLater(
      CurriculumService.instance.reviewLessonPlan(
        lessonPlanId: plan.id,
        decision: LessonPlanReviewDecision.approved,
      ),
      throwsA(
        isA<StateError>().having((e) => e.message, 'message', 'needs_review_first'),
      ),
    );

    signIn(
      username: 'dh.review',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.departmentHead],
    );
    await expectLater(
      CurriculumService.instance.reviewLessonPlan(
        lessonPlanId: plan.id,
        decision: LessonPlanReviewDecision.approved,
      ),
      throwsA(
        isA<StateError>().having((e) => e.message, 'message', 'not_approver'),
      ),
    );
    await CurriculumService.instance.reviewLessonPlan(
      lessonPlanId: plan.id,
      decision: LessonPlanReviewDecision.reviewed,
    );
    expect(plan.reviewStatus, LessonPlanReviewStatus.reviewed);
    expect(plan.isPublished, isFalse);

    signIn(username: 'parent.4a', roleKey: AuthService.roleParent);
    expect(
      LessonPlanService.instance.publishedForClass(
        'Grade 4A',
        schoolId: schoolId,
      ),
      isEmpty,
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
    expect(plan.reviewStatus, LessonPlanReviewStatus.approved);
    expect(plan.isPublished, isTrue);

    signIn(username: 'parent.4a', roleKey: AuthService.roleParent);
    expect(
      LessonPlanService.instance
          .publishedForClass('Grade 4A', schoolId: schoolId)
          .map((p) => p.title),
      ['Plant parts'],
    );
  });

  test('owner can skip review and approve a pending plan', () async {
    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    final plan = await LessonPlanService.instance.createPlan(
      title: 'Owner skip',
      className: 'Grade 4A',
      subject: 'Science',
      schoolId: schoolId,
    );
    await LessonPlanService.instance.submitForReview(plan.id);

    signIn(username: 'owner', roleKey: AuthService.roleAdmin);
    await CurriculumService.instance.reviewLessonPlan(
      lessonPlanId: plan.id,
      decision: LessonPlanReviewDecision.approved,
    );
    expect(plan.reviewStatus, LessonPlanReviewStatus.approved);
    expect(plan.isPublished, isTrue);
  });

  test('configured roles, not the defaults, gate review and approval', () async {
    signIn(username: 'owner', roleKey: AuthService.roleAdmin);
    await SchoolRoleCatalogService.instance.setLessonPlanWorkflow(
      reviewerRoleKey: StaffRoles.qualityAssurance,
      approverRoleKey: StaffRoles.principal,
      schoolId: schoolId,
    );

    signIn(username: 'teacher.sci', roleKey: AuthService.roleTeacher);
    final plan = await LessonPlanService.instance.createPlan(
      title: 'Configured flow',
      className: 'Grade 4A',
      subject: 'Science',
      schoolId: schoolId,
    );
    await LessonPlanService.instance.submitForReview(plan.id);

    signIn(
      username: 'dh.blocked',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.departmentHead],
    );
    await expectLater(
      CurriculumService.instance.reviewLessonPlan(
        lessonPlanId: plan.id,
        decision: LessonPlanReviewDecision.reviewed,
      ),
      throwsA(
        isA<StateError>().having((e) => e.message, 'message', 'not_reviewer'),
      ),
    );

    signIn(
      username: 'qa.review',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.qualityAssurance],
    );
    await CurriculumService.instance.reviewLessonPlan(
      lessonPlanId: plan.id,
      decision: LessonPlanReviewDecision.reviewed,
    );

    signIn(
      username: 'principal.approve',
      roleKey: AuthService.roleTeacher,
      staffRoles: const [StaffRoles.principal],
    );
    await CurriculumService.instance.reviewLessonPlan(
      lessonPlanId: plan.id,
      decision: LessonPlanReviewDecision.approved,
    );
    expect(plan.isPublished, isTrue);
  });

  testWidgets('owner Approvals workflow card shows role pickers',
      (tester) async {
    await AppLocale.instance.load();
    signIn(username: 'owner', roleKey: AuthService.roleAdmin);
    tester.view.physicalSize = const Size(1400, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: LessonPlanWorkflowConfigCard(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Lesson plan workflow'), findsOneWidget);
    expect(find.text('Teacher prepares'), findsOneWidget);
    expect(find.text('Reviewed by'), findsOneWidget);
    expect(find.text('Approved by'), findsOneWidget);
    expect(find.text('Parents see it'), findsOneWidget);
    expect(find.text('Department Head'), findsWidgets);
    expect(find.text('Vice Principal'), findsWidgets);
    expect(find.text('Save workflow'), findsOneWidget);

    await tester.tap(find.text('Save workflow'));
    await tester.pumpAndSettle();
    expect(find.text('Lesson plan workflow saved.'), findsOneWidget);
  });
}
