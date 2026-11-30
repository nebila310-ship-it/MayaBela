import 'package:flutter/material.dart';

import 'package:mayabela/models/lesson_plan_models.dart';
import 'package:mayabela/services/lesson_plan_pace_service.dart';

class LessonPlanPaceChip extends StatelessWidget {
  const LessonPlanPaceChip({super.key, required this.status, this.detail});

  final LessonPlanPaceStatus status;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    final color = LessonPlanPace.colorOf(status);
    final text = detail ?? LessonPlanPace.labelOf(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.45)),
      ),
      child: Text(
        text,
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w700,
          fontSize: 12,
        ),
      ),
    );
  }
}
