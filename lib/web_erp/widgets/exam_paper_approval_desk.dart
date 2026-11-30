import 'package:flutter/material.dart';

import 'package:mayabela/models/exam_models.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/exam_paper_print_service.dart';
import 'package:mayabela/services/exam_service.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';
import 'package:mayabela/web_erp/widgets/exam_draft_board.dart';
import 'package:mayabela/web_erp/widgets/exam_paper_staff_preview.dart';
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

class _ExamPaperApprovalBody extends StatefulWidget {
  const _ExamPaperApprovalBody({
    required this.schoolId,
    required this.showSettings,
    required this.showHistory,
  });

  final String schoolId;
  final bool showSettings;
  final bool showHistory;

  @override
  State<_ExamPaperApprovalBody> createState() => _ExamPaperApprovalBodyState();
}

class _ExamPaperApprovalBodyState extends State<_ExamPaperApprovalBody> {
  String? _className;
  String? _subject;

  SchoolRoleCatalogService get _catalog => SchoolRoleCatalogService.instance;
  ExamService get _exams => ExamService.instance;
  String get _schoolId => widget.schoolId;

  bool get _canReview =>
      _catalog.currentUserCanReviewExamPapers(schoolId: _schoolId);
  bool get _canApprove =>
      _catalog.currentUserCanApproveExamPapers(schoolId: _schoolId);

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

  bool _matchesFilter(ExamPaper paper) {
    if (_className != null && paper.className != _className) return false;
    if (_subject != null && paper.subject != _subject) return false;
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final awaitingReview = _exams
        .papersVisibleToCurrentUser(_schoolId)
        .where((p) => p.isAwaitingReview && _matchesFilter(p))
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final awaitingApproval = _exams
        .papersVisibleToCurrentUser(_schoolId)
        .where((p) => p.isAwaitingApproval && _matchesFilter(p))
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final history = _exams.reviewsForSchool(_schoolId);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showSettings)
          const ExamPaperWorkflowConfigCard(compact: true)
        else
          Text(
            'Teachers submit a draft exam. ${_catalog.examPaperReviewerLabel(schoolId: _schoolId)} '
            'reviews it, then ${_catalog.examPaperApproverLabel(schoolId: _schoolId)} '
            'marks it ready for print. Parents never see the paper.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        const SizedBox(height: 16),
        ExamDraftBoard(
          groups: _exams.draftGroups(_schoolId),
          onOpenGroup: (group) => setState(() {
            _className = group.className;
            _subject = group.subject;
          }),
        ),
        if (_className != null || _subject != null) ...[
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => setState(() {
              _className = null;
              _subject = null;
            }),
            child: const Text('Show all classes and subjects'),
          ),
        ],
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
        if (widget.showHistory && history.isNotEmpty) ...[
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
    final questionCount = paper.questionIds.length;
    final fileCount = paper.attachmentPaths.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: WebErpTheme.cardDecoration(context),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                paper.title,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              Text(
                [
                  paper.className,
                  paper.subject,
                  if (_exams.coverageFor(paper).isNotEmpty)
                    'Covers ${_exams.coverageFor(paper)}',
                  paper.reviewLabel,
                  if (paper.createdBy != null &&
                      paper.createdBy!.trim().isNotEmpty)
                    paper.createdBy!.trim(),
                  '$questionCount question${questionCount == 1 ? '' : 's'}',
                  if (fileCount > 0)
                    '$fileCount file${fileCount == 1 ? '' : 's'}',
                ].join(' · '),
              ),
              const SizedBox(height: 4),
              Wrap(
                alignment: WrapAlignment.end,
                spacing: 4,
                children: [
                  TextButton(
                    onPressed: () => showExamPaperStaffPreview(
                      context,
                      paper,
                    ),
                    child: const Text('Open'),
                  ),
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

/// Opens the filled draft, then records the review or approval.
Future<void> showExamPaperReviewDialog(
  BuildContext context,
  ExamPaper paper, {
  required bool approvalStage,
}) {
  return showExamPaperStaffPreview(
    context,
    paper,
    approvalStage: approvalStage,
    allowDecision: true,
  );
}
