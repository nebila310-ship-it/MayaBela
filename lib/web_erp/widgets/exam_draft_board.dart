import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/services/exam_service.dart';
import 'package:mayabela/theme/classroom_palette.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';

/// Tiles of draft exams grouped by class and subject.
class ExamDraftBoard extends StatelessWidget {
  const ExamDraftBoard({
    super.key,
    required this.groups,
    this.onOpenGroup,
  });

  final List<ExamPaperDraftGroup> groups;
  final ValueChanged<ExamPaperDraftGroup>? onOpenGroup;

  @override
  Widget build(BuildContext context) {
    if (groups.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: WebErpTheme.cardDecoration(context),
        child: Text(tr('Draft exams appear here by class and subject once a teacher prepares one.'),
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr('Draft exams by class and subject'),
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 4),
        Text(tr('Each tile is one class and subject. Submit for review. Approved papers '
          'are ready for print and never go to parents.'),
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final group in groups) _tile(context, group),
          ],
        ),
      ],
    );
  }

  Widget _tile(BuildContext context, ExamPaperDraftGroup group) {
    final Color accent;
    final String status;
    if (group.waitingCount > 0) {
      accent = ClassroomPalette.amber;
      status = '${group.waitingCount} waiting';
    } else if (group.printReadyCount > 0) {
      accent = ClassroomPalette.green;
      status = '${group.printReadyCount} ready for print';
    } else {
      accent = ClassroomPalette.blue;
      status = '${group.draftCount} draft';
    }
    return Material(
      color: WebErpTheme.paperOf(context),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onOpenGroup == null ? null : () => onOpenGroup!(group),
        child: Ink(
          width: 220,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: accent.withValues(alpha: 0.45)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(12),
                  ),
                ),
                child: Text(
                  group.className,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.subject,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${group.papers.length} paper'
                      '${group.papers.length == 1 ? '' : 's'} · $status',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
