import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/models/lesson_plan_models.dart';
import 'package:mayabela/services/lesson_plan_pace_service.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';
import 'package:mayabela/web_erp/widgets/lesson_plan_pace_chip.dart';

/// Reviewer/approver view: who is late, on track, or ahead of the weekly plan.
class LessonPlanProgressBoard extends StatelessWidget {
  const LessonPlanProgressBoard({
    super.key,
    required this.plans,
    required this.schoolId,
  });

  final List<LessonPlan> plans;
  final String schoolId;

  @override
  Widget build(BuildContext context) {
    final groups = LessonPlanPace.groups(plans: plans, schoolId: schoolId);
    if (groups.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: WebErpTheme.cardDecoration(context),
        child: Text(tr('Progress appears here once teachers prepare weekly or term plans.'),
        ),
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: WebErpTheme.cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('Progress against the weekly plan'),
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 4),
          Text(tr('Red = late. Green = on track. Orange = ahead of the calendar.'),
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
          ),
          const SizedBox(height: 12),
          for (final group in groups)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      [
                        group.className,
                        group.subject,
                        if (group.teacher.isNotEmpty) group.teacher,
                      ].join(' · '),
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  Text(
                    '${group.preparedThroughExpected}/${group.expectedWeeks} weeks'
                    '${group.termLabel.isEmpty ? '' : ' · ${group.termLabel}'}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(width: 8),
                  LessonPlanPaceChip(
                    status: group.status,
                    detail: group.label,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
