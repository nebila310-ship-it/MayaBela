import 'package:flutter/material.dart';

import 'package:mayabela/models/academic_term.dart';
import 'package:mayabela/models/lesson_plan_models.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/theme/classroom_palette.dart';

/// Coverage of weekly plans against the term calendar, for reviewers.
class LessonPlanPaceGroup {
  const LessonPlanPaceGroup({
    required this.className,
    required this.subject,
    required this.teacher,
    required this.status,
    required this.expectedWeeks,
    required this.preparedThroughExpected,
    required this.preparedAhead,
    required this.termLabel,
  });

  final String className;
  final String subject;
  final String teacher;
  final LessonPlanPaceStatus status;
  final int expectedWeeks;
  final int preparedThroughExpected;
  final int preparedAhead;
  final String termLabel;

  int get behindBy =>
      expectedWeeks > preparedThroughExpected
          ? expectedWeeks - preparedThroughExpected
          : 0;

  String get label => switch (status) {
        LessonPlanPaceStatus.late =>
          behindBy <= 1 ? 'Late by 1 week' : 'Late by $behindBy weeks',
        LessonPlanPaceStatus.onTrack => 'On track',
        LessonPlanPaceStatus.ahead => preparedAhead == 1
            ? '1 week ahead'
            : '$preparedAhead weeks ahead',
      };

  Color get color => LessonPlanPace.colorOf(status);
}

/// Calendar pace: late = red, on track = green, ahead = orange.
abstract final class LessonPlanPace {
  static DateTime Function() clock = DateTime.now;

  @visibleForTesting
  static void resetClock() => clock = DateTime.now;

  static Color colorOf(LessonPlanPaceStatus status) => switch (status) {
        LessonPlanPaceStatus.late => ClassroomPalette.red,
        LessonPlanPaceStatus.onTrack => ClassroomPalette.green,
        LessonPlanPaceStatus.ahead => ClassroomPalette.orange,
      };

  static String labelOf(LessonPlanPaceStatus status) => switch (status) {
        LessonPlanPaceStatus.late => 'Late',
        LessonPlanPaceStatus.onTrack => 'On track',
        LessonPlanPaceStatus.ahead => 'Ahead',
      };

  static AcademicTerm termFor(String schoolId, [DateTime? now]) {
    final day = now ?? clock();
    final school = SchoolRegistryService.instance.lookup(schoolId);
    final terms = school?.academicTerms ?? const <AcademicTerm>[];
    for (final term in terms) {
      if (term.contains(day)) return term;
    }
    if (terms.isNotEmpty) {
      AcademicTerm nearest = terms.first;
      var best = (day.difference(terms.first.startDate)).abs();
      for (final term in terms) {
        final delta = (day.difference(term.startDate)).abs();
        if (delta < best) {
          best = delta;
          nearest = term;
        }
      }
      return nearest;
    }
    return fallbackTerm(day, school?.academicYear);
  }

  static AcademicTerm fallbackTerm(DateTime day, String? academicYear) {
    final startYear = _startYear(academicYear, day);
    final t1 = AcademicTerm(
      id: 't1',
      name: 'Term 1',
      startDate: DateTime(startYear, 9, 1),
      endDate: DateTime(startYear, 12, 15),
    );
    final t2 = AcademicTerm(
      id: 't2',
      name: 'Term 2',
      startDate: DateTime(startYear + 1, 1, 5),
      endDate: DateTime(startYear + 1, 3, 31),
    );
    final t3 = AcademicTerm(
      id: 't3',
      name: 'Term 3',
      startDate: DateTime(startYear + 1, 4, 8),
      endDate: DateTime(startYear + 1, 6, 30),
    );
    for (final term in [t1, t2, t3]) {
      if (term.contains(day)) return term;
    }
    if (day.month >= 7 && day.month <= 8) return t1;
    return t1;
  }

  static int expectedWeekIndex(AcademicTerm term, [DateTime? now]) {
    final day = now ?? clock();
    final start = LessonPlan.mondayOf(term.startDate);
    final current = LessonPlan.mondayOf(day);
    if (current.isBefore(start)) return 0;
    final last = LessonPlan.mondayOf(term.endDate);
    final capped = current.isAfter(last) ? last : current;
    return (capped.difference(start).inDays ~/ 7) + 1;
  }

  static int totalWeeks(AcademicTerm term) {
    final start = LessonPlan.mondayOf(term.startDate);
    final last = LessonPlan.mondayOf(term.endDate);
    if (last.isBefore(start)) return 1;
    return (last.difference(start).inDays ~/ 7) + 1;
  }

  static List<DateTime> mondaysIn(AcademicTerm term) {
    final start = LessonPlan.mondayOf(term.startDate);
    final last = LessonPlan.mondayOf(term.endDate);
    final weeks = <DateTime>[];
    var cursor = start;
    while (!cursor.isAfter(last)) {
      weeks.add(cursor);
      cursor = cursor.add(const Duration(days: 7));
    }
    return weeks;
  }

  static LessonPlanPaceStatus forPlan(LessonPlan plan, {DateTime? now}) {
    final today = now ?? clock();
    final thisMonday = LessonPlan.mondayOf(today);
    if (plan.weekStart.isAfter(thisMonday)) {
      return plan.isPrepared
          ? LessonPlanPaceStatus.ahead
          : LessonPlanPaceStatus.onTrack;
    }
    if (plan.weekStart.isBefore(thisMonday) && !plan.isPrepared) {
      return LessonPlanPaceStatus.late;
    }
    return LessonPlanPaceStatus.onTrack;
  }

  static List<LessonPlanPaceGroup> groups({
    required List<LessonPlan> plans,
    required String schoolId,
    DateTime? now,
  }) {
    final today = now ?? clock();
    final term = termFor(schoolId, today);
    final expected = expectedWeekIndex(term, today);
    final thisMonday = LessonPlan.mondayOf(today);
    final buckets = <String, List<LessonPlan>>{};
    for (final plan in plans) {
      final key = '${plan.className}\u0001${plan.subject}\u0001'
          '${(plan.createdBy ?? '').trim()}';
      buckets.putIfAbsent(key, () => []).add(plan);
    }
    final reports = <LessonPlanPaceGroup>[];
    for (final entry in buckets.entries) {
      final parts = entry.key.split('\u0001');
      final prepared = entry.value.where((p) => p.isPrepared).toList();
      final weekSet = <DateTime>{};
      var ahead = 0;
      for (final plan in prepared) {
        weekSet.add(LessonPlan.mondayOf(plan.weekStart));
        if (LessonPlan.mondayOf(plan.weekStart).isAfter(thisMonday)) ahead++;
      }
      var throughExpected = 0;
      if (expected > 0) {
        final mondays = mondaysIn(term).take(expected);
        for (final monday in mondays) {
          if (weekSet.contains(monday)) throughExpected++;
        }
      }
      final status = throughExpected < expected
          ? LessonPlanPaceStatus.late
          : ahead > 0
              ? LessonPlanPaceStatus.ahead
              : LessonPlanPaceStatus.onTrack;
      reports.add(
        LessonPlanPaceGroup(
          className: parts[0],
          subject: parts[1],
          teacher: parts.length > 2 ? parts[2] : '',
          status: status,
          expectedWeeks: expected,
          preparedThroughExpected: throughExpected,
          preparedAhead: ahead,
          termLabel: term.name,
        ),
      );
    }
    reports.sort((a, b) {
      final byStatus = a.status.index.compareTo(b.status.index);
      if (byStatus != 0) return byStatus;
      final byClass = a.className.compareTo(b.className);
      if (byClass != 0) return byClass;
      return a.subject.compareTo(b.subject);
    });
    return reports;
  }

  static int _startYear(String? academicYear, DateTime day) {
    final raw = (academicYear ?? '').trim();
    final match = RegExp(r'(\d{4})').firstMatch(raw);
    if (match != null) return int.parse(match.group(1)!);
    return day.month >= 9 ? day.year : day.year - 1;
  }
}
