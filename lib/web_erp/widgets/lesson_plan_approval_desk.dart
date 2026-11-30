import 'package:flutter/material.dart';

import 'package:mayabela/models/curriculum_models.dart';
import 'package:mayabela/models/lesson_plan_models.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/curriculum_service.dart';
import 'package:mayabela/services/lesson_plan_service.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/lesson_plan_pace_service.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';
import 'package:mayabela/web_erp/widgets/lesson_plan_pace_chip.dart';
import 'package:mayabela/web_erp/widgets/lesson_plan_progress_board.dart';
import 'package:mayabela/web_erp/widgets/lesson_plan_workflow_config_card.dart';
import 'package:mayabela/widgets/staff_role_labels.dart';
import 'package:mayabela/l10n/app_strings.dart';

/// Lesson-plan review then approval queue, history, and owner settings.
class LessonPlanApprovalDesk extends StatelessWidget {
  const LessonPlanApprovalDesk({
    super.key,
    this.showSettings = true,
    this.showHistory = true,
  });

  final bool showSettings;
  final bool showHistory;

  @override
  Widget build(BuildContext context) {
    final schoolId = AuthService.activeSchoolId ?? '';
    return ListenableBuilder(
      listenable: Listenable.merge([
        LessonPlanService.instance,
        CurriculumService.instance,
      ]),
      builder: (context, _) {
        return _LessonPlanApprovalBody(
          schoolId: schoolId,
          showSettings: showSettings,
          showHistory: showHistory,
        );
      },
    );
  }
}

class _LessonPlanApprovalBody extends StatelessWidget {
  const _LessonPlanApprovalBody({
    required this.schoolId,
    required this.showSettings,
    required this.showHistory,
  });

  final String schoolId;
  final bool showSettings;
  final bool showHistory;

  SchoolRoleCatalogService get _catalog => SchoolRoleCatalogService.instance;
  LessonPlanService get _plans => LessonPlanService.instance;
  CurriculumService get _curriculum => CurriculumService.instance;

  bool get _canReview =>
      _catalog.currentUserCanReviewLessonPlans(schoolId: schoolId);
  bool get _canApprove =>
      _catalog.currentUserCanApproveLessonPlans(schoolId: schoolId);

  String _decisionLabel(LessonPlanReviewDecision decision) {
    return switch (decision) {
      LessonPlanReviewDecision.reviewed => 'Reviewed',
      LessonPlanReviewDecision.approved => 'Approved',
      LessonPlanReviewDecision.changesRequested => 'Changes requested',
    };
  }

  String _actorLabel(LessonPlanReview review) {
    final roleKey = (review.reviewerRole ?? '').trim();
    final role = roleKey.isEmpty ? null : StaffRoles.lookup(roleKey);
    final roleName = role == null
        ? roleKey
        : staffRoleLabel(role, AppLocale.instance.strings);
    final who = review.reviewerUsername.trim().isEmpty
        ? 'Unknown'
        : review.reviewerUsername.trim();
    if (roleName.isEmpty) return who;
    return '$who ($roleName)';
  }

  String _planTitle(LessonPlanReview review) {
    for (final plan in _plans.forSchool(schoolId)) {
      if (plan.id == review.lessonPlanId) return plan.title;
    }
    return review.lessonPlanId;
  }

  String _historyForPlan(LessonPlan plan) {
    final reviews = _curriculum
        .reviewsForSchool(schoolId)
        .where((r) => r.lessonPlanId == plan.id)
        .toList();
    if (reviews.isEmpty) return '';
    return reviews
        .map((r) => '${_decisionLabel(r.decision)} by ${_actorLabel(r)}')
        .join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final awaitingReview = _plans.forSchool(schoolId).where((p) {
      return p.isAwaitingReview;
    }).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final awaitingApproval = _plans.forSchool(schoolId).where((p) {
      return p.isAwaitingApproval;
    }).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final done = _curriculum.reviewsForSchool(schoolId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showSettings)
          const LessonPlanWorkflowConfigCard(compact: true)
        else
          Text(
            'Teachers submit a draft. ${_catalog.lessonPlanReviewerLabel(schoolId: schoolId)} '
            'reviews it, then ${_catalog.lessonPlanApproverLabel(schoolId: schoolId)} '
            'approves it. Parents see the plan only after approval.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        const SizedBox(height: 16),
        LessonPlanProgressBoard(
          plans: _plans.forSchool(schoolId),
          schoolId: schoolId,
        ),
        const SizedBox(height: 16),
        Text(
          'Waiting for review (${awaitingReview.length})',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (awaitingReview.isEmpty)
          _empty(context, 'No lesson plans waiting for review.')
        else
          for (final plan in awaitingReview)
            _planCard(context, plan, approvalStage: false),
        const SizedBox(height: 16),
        Text(
          'Waiting for approval (${awaitingApproval.length})',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (awaitingApproval.isEmpty)
          _empty(context, 'No reviewed plans waiting for approval.')
        else
          for (final plan in awaitingApproval)
            _planCard(context, plan, approvalStage: true),
        if (showHistory && done.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Who reviewed and who approved',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          for (final review in done.take(30))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${_decisionLabel(review.decision)} by ${_actorLabel(review)}',
              ),
              subtitle: Text(
                '${_planTitle(review)}'
                '${review.notes.isEmpty ? '' : ' — ${review.notes}'}',
              ),
            ),
        ],
      ],
    );
  }

  Widget _empty(BuildContext context, String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: WebErpTheme.cardDecoration(context),
      child: Text(text),
    );
  }

  Widget _planCard(
    BuildContext context,
    LessonPlan plan, {
    required bool approvalStage,
  }) {
    final canAct = approvalStage ? _canApprove : _canReview;
    final history = _historyForPlan(plan);
    final pace = LessonPlanPace.forPlan(plan);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: WebErpTheme.cardDecoration(context),
        child: ListTile(
          leading: LessonPlanPaceChip(status: pace),
          title: Text(plan.title),
          subtitle: Text(
            [
              plan.className,
              plan.subject,
              plan.reviewLabel,
              if (plan.weekNumber != null) 'Week ${plan.weekNumber}',
              plan.weekLabel,
              if (history.isNotEmpty) history,
            ].join(' · '),
          ),
          isThreeLine: history.isNotEmpty,
          trailing: canAct
              ? TextButton(
                  onPressed: () => _reviewPlan(
                    context,
                    plan,
                    approvalStage: approvalStage,
                  ),
                  child: Text(approvalStage ? 'Approve' : 'Review'),
                )
              : null,
        ),
      ),
    );
  }

  Future<void> _reviewPlan(
    BuildContext context,
    LessonPlan plan, {
    required bool approvalStage,
  }) async {
    final notes = TextEditingController();
    final decision = await showDialog<LessonPlanReviewDecision>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          approvalStage ? 'Approve ${plan.title}' : 'Review ${plan.title}',
        ),
        content: TextField(
          controller: notes,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Notes for the teacher',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(
              context,
              LessonPlanReviewDecision.changesRequested,
            ),
            child: const Text('Request changes'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              approvalStage
                  ? LessonPlanReviewDecision.approved
                  : LessonPlanReviewDecision.reviewed,
            ),
            child: Text(approvalStage ? 'Approve' : 'Mark reviewed'),
          ),
        ],
      ),
    );
    final text = notes.text;
    notes.dispose();
    if (decision == null) return;
    try {
      await _curriculum.reviewLessonPlan(
        lessonPlanId: plan.id,
        decision: decision,
        notes: text,
        curriculumUnitId: plan.curriculumUnitId,
      );
    } on StateError catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not record that decision (${e.message}).')),
      );
    }
  }
}
