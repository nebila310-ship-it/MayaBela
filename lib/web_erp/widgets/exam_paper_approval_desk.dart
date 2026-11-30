import 'package:flutter/material.dart';

import 'package:mayabela/models/exam_models.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/exam_paper_print_service.dart';
import 'package:mayabela/services/exam_service.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';
import 'package:mayabela/web_erp/widgets/exam_draft_board.dart';
import 'package:mayabela/web_erp/widgets/exam_paper_workflow_config_card.dart';
import 'package:mayabela/widgets/staff_role_labels.dart';
import 'package:mayabela/l10n/app_strings.dart';

/// Draft-exam review then approval queue. Approved papers are print-ready only.
class ExamPaperApprovalDesk extends StatelessWidget {
  const ExamPaperApprovalDesk({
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
      listenable: ExamService.instance,
      builder: (context, _) {
        return _ExamPaperApprovalBody(
          schoolId: schoolId,
          showSettings: showSettings,
          showHistory: showHistory,
        );
      },
    );
  }
}

class _ExamPaperApprovalBody extends StatelessWidget {
  const _ExamPaperApprovalBody({
    required this.schoolId,
    required this.showSettings,
    required this.showHistory,
  });

  final String schoolId;
  final bool showSettings;
  final bool showHistory;

  SchoolRoleCatalogService get _catalog => SchoolRoleCatalogService.instance;
  ExamService get _exams => ExamService.instance;

  bool get _canReview =>
      _catalog.currentUserCanReviewExamPapers(schoolId: schoolId);
  bool get _canApprove =>
      _catalog.currentUserCanApproveExamPapers(schoolId: schoolId);

  String _decisionLabel(ExamPaperReviewDecision decision) {
    return switch (decision) {
      ExamPaperReviewDecision.reviewed => 'Reviewed',
      ExamPaperReviewDecision.approved => 'Approved',
      ExamPaperReviewDecision.changesRequested => 'Changes requested',
    };
  }

  String _actorLabel(ExamPaperReview review) {
    final roleKey = (review.reviewerRole ?? '').trim();
    final role = roleKey.isEmpty ? null : StaffRoles.lookup(roleKey);
    final roleName = role == null
        ? roleKey
        : staffRoleLabel(role, AppLocale.instance.strings);
    final who = review.reviewerUsername.trim();
    if (who.isEmpty) return roleName;
    if (roleName.isEmpty) return who;
    return '$who ($roleName)';
  }

  @override
  Widget build(BuildContext context) {
    final awaitingReview = _exams
        .papersVisibleToCurrentUser(schoolId)
        .where((p) => p.isAwaitingReview)
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final awaitingApproval = _exams
        .papersVisibleToCurrentUser(schoolId)
        .where((p) => p.isAwaitingApproval)
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final history = _exams.reviewsForSchool(schoolId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showSettings)
          const ExamPaperWorkflowConfigCard(compact: true)
        else
          Text(
            'Teachers submit a draft exam. ${_catalog.examPaperReviewerLabel(schoolId: schoolId)} '
            'reviews it, then ${_catalog.examPaperApproverLabel(schoolId: schoolId)} '
            'marks it ready for print. Parents never see the paper.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        const SizedBox(height: 16),
        ExamDraftBoard(groups: _exams.draftGroups(schoolId)),
        const SizedBox(height: 16),
        Text(
          'Waiting for review (${awaitingReview.length})',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (awaitingReview.isEmpty)
          _empty(context, 'No draft exams waiting for review.')
        else
          for (final paper in awaitingReview)
            _paperCard(context, paper, approvalStage: false),
        const SizedBox(height: 16),
        Text(
          'Waiting for approval (${awaitingApproval.length})',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (awaitingApproval.isEmpty)
          _empty(context, 'No reviewed exams waiting for approval.')
        else
          for (final paper in awaitingApproval)
            _paperCard(context, paper, approvalStage: true),
        if (showHistory && history.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Who reviewed and who approved',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          for (final review in history.take(30))
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(
                '${_decisionLabel(review.decision)} by ${_actorLabel(review)}',
              ),
              subtitle: Text(
                '${_paperTitle(review)}'
                '${review.notes.isEmpty ? '' : ' — ${review.notes}'}',
              ),
            ),
        ],
      ],
    );
  }

  String _paperTitle(ExamPaperReview review) {
    final paper = _exams.paperById(review.paperId);
    if (paper == null) return review.paperId;
    return '${paper.title} · ${paper.className} · ${paper.subject}';
  }

  Widget _empty(BuildContext context, String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: WebErpTheme.cardDecoration(context),
      child: Text(text),
    );
  }

  Widget _paperCard(
    BuildContext context,
    ExamPaper paper, {
    required bool approvalStage,
  }) {
    final canAct = approvalStage ? _canApprove : _canReview;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: WebErpTheme.cardDecoration(context),
        child: ListTile(
          title: Text(paper.title),
          subtitle: Text(
            [
              paper.className,
              paper.subject,
              paper.reviewLabel,
              if (paper.createdBy != null && paper.createdBy!.trim().isNotEmpty)
                paper.createdBy!.trim(),
            ].join(' · '),
          ),
          trailing: Wrap(
            spacing: 4,
            children: [
              if (paper.isPrintReady)
                TextButton(
                  onPressed: () => _print(context, paper),
                  child: const Text('Print'),
                ),
              if (canAct)
                TextButton(
                  onPressed: () => showExamPaperReviewDialog(
                    context,
                    paper,
                    approvalStage: approvalStage,
                  ),
                  child: Text(approvalStage ? 'Approve' : 'Review'),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _print(BuildContext context, ExamPaper paper) async {
    try {
      await ExamPaperPrintService.download(paper);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not prepare the print file ($e).')),
      );
    }
  }
}

Future<void> showExamPaperReviewDialog(
  BuildContext context,
  ExamPaper paper, {
  required bool approvalStage,
}) async {
  final notes = TextEditingController();
  final decision = await showDialog<ExamPaperReviewDecision>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(
        approvalStage ? 'Approve ${paper.title}' : 'Review ${paper.title}',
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
            ExamPaperReviewDecision.changesRequested,
          ),
          child: const Text('Request changes'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            approvalStage
                ? ExamPaperReviewDecision.approved
                : ExamPaperReviewDecision.reviewed,
          ),
          child: Text(approvalStage ? 'Approve for print' : 'Mark reviewed'),
        ),
      ],
    ),
  );
  final text = notes.text;
  notes.dispose();
  if (decision == null) return;
  try {
    await ExamService.instance.reviewPaper(
      paperId: paper.id,
      decision: decision,
      notes: text,
    );
  } on StateError catch (e) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Could not record that decision (${e.message}).')),
    );
  }
}
