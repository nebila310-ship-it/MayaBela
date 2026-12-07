import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/models/exam_models.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/exam_service.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';
import 'package:mayabela/widgets/course_attachment_picker.dart';

/// Staff view of a prepared paper: filled questions and files, no answers.
class ExamPaperStaffPreview extends StatelessWidget {
  const ExamPaperStaffPreview({
    super.key,
    required this.paper,
    this.showHeader = true,
  });

  final ExamPaper paper;
  final bool showHeader;

  static String typeLabel(ExamQuestionType type) => switch (type) {
        ExamQuestionType.mcq => 'Multiple choice',
        ExamQuestionType.shortAnswer => 'Short answer',
        ExamQuestionType.essay => 'Essay',
      };

  @override
  Widget build(BuildContext context) {
    final questions = ExamService.instance.questionsOnPaper(paper);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeader) ...[
          Text(
            paper.title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            [
              paper.className,
              paper.subject,
              if (ExamService.instance.coverageFor(paper).isNotEmpty)
                'Covers ${ExamService.instance.coverageFor(paper)}',
              paper.reviewLabel,
              if (paper.createdBy != null && paper.createdBy!.trim().isNotEmpty)
                'Prepared by ${paper.createdBy!.trim()}',
              '${questions.length} question${questions.length == 1 ? '' : 's'}',
              if (paper.attachmentPaths.isNotEmpty)
                '${paper.attachmentPaths.length} paper file'
                '${paper.attachmentPaths.length == 1 ? '' : 's'}',
            ].join(' · '),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
        ],
        Text(tr('Questions as students will sit them. Answers are hidden. '
          'Parents never see this paper.'),
          style: theme.textTheme.bodySmall,
        ),
        if (ExamService.instance.coverageFor(paper).isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            'Unit / section covered: ${ExamService.instance.coverageFor(paper)}',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
        if (paper.attachmentPaths.isNotEmpty) ...[
          const SizedBox(height: 12),
          CourseAttachmentPicker(
            paths: paper.attachmentPaths,
            subdir: 'exam_paper_attachments',
            canEdit: false,
            allowShareDownload: true,
            sectionTitle: 'Filled paper file',
          ),
        ],
        if (questions.isEmpty && paper.attachmentPaths.isEmpty) ...[
          const SizedBox(height: 12),
          Text(tr('This draft has no questions and no attached file yet.')),
        ],
        if (questions.isEmpty && paper.attachmentPaths.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(tr('This draft is a filled paper file. Open the attachment to read '
            'the questions.'),
          ),
        ],
        for (var i = 0; i < questions.length; i++) ...[
          const SizedBox(height: 14),
          _StaffQuestionBlock(
            number: i + 1,
            question: questions[i],
          ),
        ],
      ],
    );
  }
}

class _StaffQuestionBlock extends StatelessWidget {
  const _StaffQuestionBlock({
    required this.number,
    required this.question,
  });

  final int number;
  final ExamQuestion question;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: WebErpTheme.paperEdgeOf(context)),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '$number. ${question.displayPrompt}',
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            Text(
              '${ExamPaperStaffPreview.typeLabel(question.type)} · '
              '${question.points.toStringAsFixed(0)} pts',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (question.attachmentPaths.isNotEmpty) ...[
              const SizedBox(height: 8),
              CourseAttachmentPicker(
                paths: question.attachmentPaths,
                subdir: 'exam_question_attachments',
                canEdit: false,
                allowShareDownload: true,
                sectionTitle: 'Question file',
              ),
            ],
            if (question.isMcq && question.choices.isNotEmpty) ...[
              const SizedBox(height: 8),
              for (final choice in question.choices)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text('${choice.id}. ${choice.text}'),
                ),
            ] else if (!question.isMcq) ...[
              const SizedBox(height: 8),
              Container(
                height: question.type == ExamQuestionType.essay ? 64 : 36,
                width: double.infinity,
                decoration: BoxDecoration(
                  border: Border.all(color: theme.dividerColor),
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Opens the filled draft so staff can read questions and files without answers.
Future<void> showExamPaperStaffPreview(
  BuildContext context,
  ExamPaper paper, {
  bool approvalStage = false,
  bool allowDecision = false,
}) async {
  if (AuthService.currentUser?.roleKey == AuthService.roleParent ||
      AuthService.currentUser?.roleKey == AuthService.roleStudent) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('Parents and students cannot open exam drafts.'))),
    );
    return;
  }
  if (!ExamService.instance.canViewPaper(paper)) {
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(tr('You cannot open this exam draft.'))),
    );
    return;
  }

  final notes = TextEditingController();
  final decision = await showDialog<ExamPaperReviewDecision>(
    context: context,
    builder: (context) {
      final height = MediaQuery.sizeOf(context).height;
      return Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 760,
            maxHeight: height * 0.9,
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  allowDecision
                      ? (approvalStage
                          ? 'Approve ${paper.title}'
                          : 'Review ${paper.title}')
                      : paper.title,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ExamPaperStaffPreview(
                          key: const Key('exam-staff-preview'),
                          paper: paper,
                        ),
                        if (allowDecision) ...[
                          const SizedBox(height: 16),
                          TextField(
                            controller: notes,
                            maxLines: 4,
                            decoration: InputDecoration(
                              labelText: tr('Notes for the teacher'),
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: Text(allowDecision ? 'Cancel' : 'Close'),
                    ),
                    if (allowDecision) ...[
                      TextButton(
                        onPressed: () => Navigator.pop(
                          context,
                          ExamPaperReviewDecision.changesRequested,
                        ),
                        child: Text(tr('Request changes')),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(
                          context,
                          approvalStage
                              ? ExamPaperReviewDecision.approved
                              : ExamPaperReviewDecision.reviewed,
                        ),
                        child: Text(
                          approvalStage ? 'Approve for print' : 'Mark reviewed',
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
  final text = notes.text;
  notes.dispose();
  if (!allowDecision || decision == null) return;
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
