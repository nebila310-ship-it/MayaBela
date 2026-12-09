import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/announcement.dart';
import 'package:mayabela/models/attendance_intelligence_models.dart';
import 'package:mayabela/models/student_conduct.dart';
import 'package:mayabela/models/teacher_features.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/demo_content.dart';
import 'package:mayabela/services/discipline_service.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_access_service.dart';

/// Rule-based attendance intelligence on top of live sessions + Phase B grades.
/// Does not write attendance, markbook scores, or admissions fields.
class AttendanceIntelligenceService extends ChangeNotifier {
  AttendanceIntelligenceService._();
  static final instance = AttendanceIntelligenceService._();

  final _data = SchoolDataService.instance;
  AtRiskPolicy _policy = AtRiskPolicy.defaults;
  final Map<String, AtRiskAssessment> _assessments = {};
  bool _hydrated = false;
  String _loadedSchoolId = '';

  AtRiskPolicy get policy => _policy;

  String get _schoolId =>
      (AuthService.activeSchoolId ?? AuthService.currentUser?.schoolId ?? '')
          .trim()
          .toUpperCase();

  String _policyKey([String? schoolId]) =>
      'at_risk_policy_${(schoolId ?? _schoolId).trim().toUpperCase()}';

  String _assessmentsKey([String? schoolId]) =>
      'at_risk_assessments_${(schoolId ?? _schoolId).trim().toUpperCase()}';

  String _assessmentId(String className, String studentName) =>
      '${className.trim()}\u0000${studentName.trim()}';

  bool get _isPublicReader {
    final role = AuthService.currentUser?.roleKey;
    return role == AuthService.roleStudent || role == AuthService.roleParent;
  }

  @visibleForTesting
  static void resetForTests() {
    instance._policy = AtRiskPolicy.defaults;
    instance._assessments.clear();
    instance._hydrated = true;
    instance._loadedSchoolId = instance._schoolId;
  }

  Future<void> ensureLoaded() async {
    final sid = _schoolId;
    if (_hydrated && _loadedSchoolId == sid) return;
    _hydrated = true;
    _loadedSchoolId = sid;
    _policy = AtRiskPolicy.defaults;
    _assessments.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      final policyRaw = prefs.getString(_policyKey());
      if (policyRaw != null && policyRaw.trim().isNotEmpty) {
        final decoded = jsonDecode(policyRaw);
        if (decoded is Map) {
          _policy = AtRiskPolicy.fromMap(Map<String, dynamic>.from(decoded));
        }
      }
      final assessmentRaw = prefs.getString(_assessmentsKey());
      if (assessmentRaw != null && assessmentRaw.trim().isNotEmpty) {
        final decoded = jsonDecode(assessmentRaw);
        if (decoded is List) {
          _assessments.clear();
          for (final item in decoded.whereType<Map>()) {
            final assessment = AtRiskAssessment.fromMap(
              Map<String, dynamic>.from(item),
            );
            _assessments[_assessmentId(
                  assessment.className,
                  assessment.studentName,
                )] =
                assessment;
          }
        }
      }
    } catch (_) {
      // Keep in-memory defaults if local storage is unavailable.
    }
    notifyListeners();
  }

  Future<void> savePolicy(AtRiskPolicy policy) async {
    _policy = policy;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_policyKey(), jsonEncode(policy.toMap()));
    } catch (_) {}
  }

  Future<void> saveAssessment(AtRiskAssessment assessment) async {
    _assessments[_assessmentId(assessment.className, assessment.studentName)] =
        assessment;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _assessmentsKey(),
        jsonEncode(_assessments.values.map((a) => a.toMap()).toList()),
      );
    } catch (_) {}
  }

  AtRiskAssessment? assessmentFor({
    required String className,
    required String studentName,
  }) {
    if (_loadedSchoolId != _schoolId) return null;
    return _assessments[_assessmentId(className, studentName)];
  }

  Set<String>? _scopeClasses({
    String? className,
    Iterable<String>? classNames,
  }) {
    if (className != null && className.trim().isNotEmpty) {
      return {className.trim()};
    }
    if (classNames != null) {
      return classNames.map((n) => n.trim()).where((n) => n.isNotEmpty).toSet();
    }
    return null;
  }

  /// Classroom teachers only see assigned classes unless they can open the
  /// staff attendance module school-wide.
  Set<String>? _roleScope(Set<String>? requested) {
    if (_isPublicReader) return const {};
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleTeacher) {
      final staff = AuthService.currentUser?.staffRoles ?? const <String>[];
      if (staff.isEmpty) {
        final mine = TeacherAccessService.instance.myClasses
            .map((a) => a.className)
            .toSet();
        if (requested == null) return mine;
        return requested.intersection(mine);
      }
    }
    return requested;
  }

  bool _studentOnActiveSchool({
    required String className,
    required String studentName,
    String? studentId,
  }) {
    final sid = _schoolId;
    if (sid.isEmpty) return false;
    if (!DemoContent.isRealSchool(sid)) return true;
    final id = studentId?.trim() ?? '';
    if (id.isNotEmpty) {
      final byId = StudentRegistryService.instance.lookupById(
        id,
        schoolId: sid,
      );
      if (byId != null) return true;
    }
    final want = studentName.trim().toLowerCase();
    if (want.isEmpty) return false;
    for (final student in StudentRegistryService.instance.studentsForClass(
      className,
      schoolId: sid,
    )) {
      if (student.fullName.trim().toLowerCase() == want) return true;
    }
    return false;
  }

  List<StudentRiskProfile> profiles({
    String? className,
    Iterable<String>? classNames,
  }) {
    if (_isPublicReader) return const [];
    if (_schoolId.isEmpty) return const [];
    final allowed = _roleScope(
      _scopeClasses(className: className, classNames: classNames),
    );
    if (allowed != null && allowed.isEmpty) return const [];

    final roster = <String, _StudentKey>{};
    for (final session in _data.attendanceSnapshot()) {
      if (allowed != null && !allowed.contains(session.className)) continue;
      for (final entry in session.entries) {
        if (!_studentOnActiveSchool(
          className: session.className,
          studentName: entry.studentName,
          studentId: entry.studentId,
        )) {
          continue;
        }
        final key = '${session.className}\u0000${entry.studentName}';
        roster[key] = _StudentKey(session.className, entry.studentName);
      }
    }
    for (final report in _data.getAllGradeReports()) {
      if (allowed != null && !allowed.contains(report.className)) continue;
      if (!_studentOnActiveSchool(
        className: report.className,
        studentName: report.studentName,
        studentId: report.studentId,
      )) {
        continue;
      }
      final key = '${report.className}\u0000${report.studentName}';
      roster.putIfAbsent(
        key,
        () => _StudentKey(report.className, report.studentName),
      );
    }

    final out = <StudentRiskProfile>[];
    for (final item in roster.values) {
      out.add(_profileFor(item.className, item.studentName));
    }
    out.sort((a, b) {
      final level = b.level.index.compareTo(a.level.index);
      if (level != 0) return level;
      return a.studentName.compareTo(b.studentName);
    });
    return out;
  }

  List<StudentRiskProfile> atRiskFlags({
    String? className,
    Iterable<String>? classNames,
  }) {
    return profiles(
      className: className,
      classNames: classNames,
    ).where((p) => p.isAtRisk).toList();
  }

  int atRiskCount({String? className, Iterable<String>? classNames}) =>
      atRiskFlags(className: className, classNames: classNames).length;

  List<StudentRiskProfile> patterns({
    String? className,
    Iterable<String>? classNames,
  }) {
    return profiles(
      className: className,
      classNames: classNames,
    ).where((p) => p.patterns.isNotEmpty).toList();
  }

  List<TeacherClassInsight> teacherInsights({
    String? className,
    Iterable<String>? classNames,
  }) {
    if (_isPublicReader) return const [];
    final all = profiles(className: className, classNames: classNames);
    final byClass = <String, List<StudentRiskProfile>>{};
    for (final p in all) {
      byClass.putIfAbsent(p.className, () => []).add(p);
    }
    final names = byClass.keys.toList()..sort();
    return [for (final name in names) _insightForClass(name, byClass[name]!)];
  }

  StudentRiskProfile _profileFor(String className, String studentName) {
    final snap = _data.attendanceSnapshotForStudent(
      studentName: studentName,
      className: className,
    );
    final sessions = snap.sessions;
    final absenceRate = sessions == 0 ? 0.0 : snap.absent / sessions;
    final lateRate = sessions == 0 ? 0.0 : snap.late / sessions;
    final consecutive = _maxConsecutiveAbsences(className, studentName);
    final weekday = _weekdayCluster(className, studentName);
    StudentGradeReport? gradeReport;
    for (final r in _data.getGradeReportsForClass(className)) {
      if (r.studentName == studentName) {
        gradeReport = r;
        break;
      }
    }
    gradeReport ??= _data.getGradeReportForStudent(studentName);
    final hasGrades = gradeReport != null && gradeReport.subjects.isNotEmpty;
    final gradeAvg = hasGrades ? gradeReport.average : null;
    final studentId =
        gradeReport?.studentId ??
        _data
            .findStudentInClass(className: className, studentName: studentName)
            ?.id;
    final assessment = assessmentFor(
      className: className,
      studentName: studentName,
    );

    final enoughSessions =
        sessions >= AttendanceIntelligenceThresholds.minSessionsForRate;
    final patterns = <AbsencePattern>[];
    if (consecutive >=
        AttendanceIntelligenceThresholds.consecutiveAbsenceThreshold) {
      patterns.add(
        AbsencePattern(
          kind: AbsencePatternKind.consecutiveAbsences,
          label: '$consecutive consecutive absences',
          detail: 'Streak of missed days in $className',
        ),
      );
    }
    if (enoughSessions &&
        absenceRate >= AttendanceIntelligenceThresholds.highAbsenceRate) {
      patterns.add(
        AbsencePattern(
          kind: AbsencePatternKind.chronicAbsence,
          label:
              '${(absenceRate * 100).round()}% absence rate over $sessions sessions',
        ),
      );
    }
    if (enoughSessions &&
        lateRate >= AttendanceIntelligenceThresholds.frequentLateRate) {
      patterns.add(
        AbsencePattern(
          kind: AbsencePatternKind.frequentLate,
          label: '${(lateRate * 100).round()}% late arrivals',
        ),
      );
    }
    if (weekday != null) {
      patterns.add(weekday);
    }

    final scores = <AtRiskFactorScore>[];
    for (final factor in _policy.enabledFactors) {
      scores.add(
        _scoreFactor(
          factor: factor,
          className: className,
          studentName: studentName,
          studentId: studentId,
          gradeAverage: gradeAvg,
          hasGrades: hasGrades,
          attendancePercent: sessions == 0 ? null : snap.rate * 100,
          sessions: sessions,
          consecutiveAbsences: consecutive,
          gradeReport: gradeReport,
          assessment: assessment,
        ),
      );
    }

    return StudentRiskProfile(
      studentName: studentName,
      className: className,
      studentId: studentId,
      level: _policy.classify(scores),
      present: snap.present,
      late: snap.late,
      absent: snap.absent,
      sessions: sessions,
      absenceRate: absenceRate,
      lateRate: lateRate,
      attendanceRate: snap.rate,
      consecutiveAbsences: consecutive,
      gradeAverage: gradeAvg,
      hasGrades: hasGrades,
      patterns: patterns,
      factorScores: scores,
      standing: _policy.compositeStanding(scores),
      failingWeightShare: _policy.failingWeightShare(scores),
      assessment: assessment,
    );
  }

  AtRiskFactorScore _scoreFactor({
    required AtRiskFactor factor,
    required String className,
    required String studentName,
    required String? studentId,
    required double? gradeAverage,
    required bool hasGrades,
    required double? attendancePercent,
    required int sessions,
    required int consecutiveAbsences,
    required StudentGradeReport? gradeReport,
    required AtRiskAssessment? assessment,
  }) {
    final override = assessment?.scores[factor.id];
    if (override != null) {
      return AtRiskFactorScore(
        id: factor.id,
        label: factor.label,
        weight: factor.weight,
        threshold: factor.threshold,
        score: override.clamp(0, 100),
        detail: 'Entered by staff',
        overridden: true,
      );
    }

    switch (factor.id) {
      case AtRiskFactorIds.grade:
        return AtRiskFactorScore(
          id: factor.id,
          label: factor.label,
          weight: factor.weight,
          threshold: factor.threshold,
          score: hasGrades ? gradeAverage : null,
          detail: hasGrades
              ? 'Markbook average vs ${factor.threshold.toStringAsFixed(0)}%'
              : 'No marks yet',
        );
      case AtRiskFactorIds.attendance:
        final enough =
            sessions >= AttendanceIntelligenceThresholds.minSessionsForRate;
        final rateFail =
            enough &&
            attendancePercent != null &&
            attendancePercent < factor.threshold;
        final streakFail =
            consecutiveAbsences >=
            AttendanceIntelligenceThresholds.consecutiveAbsenceThreshold;
        return AtRiskFactorScore(
          id: factor.id,
          label: factor.label,
          weight: factor.weight,
          threshold: factor.threshold,
          score: attendancePercent,
          detail: attendancePercent == null
              ? 'No attendance sessions yet'
              : streakFail
              ? '$consecutiveAbsences consecutive absences'
              : 'Present ${attendancePercent.toStringAsFixed(0)}% vs ${factor.threshold.toStringAsFixed(0)}%',
          failOverride: (rateFail || streakFail)
              ? true
              : (attendancePercent == null ? false : null),
        );
      case AtRiskFactorIds.participation:
        final participation = _participationScore(gradeReport);
        return AtRiskFactorScore(
          id: factor.id,
          label: factor.label,
          weight: factor.weight,
          threshold: factor.threshold,
          score: participation,
          detail: participation == null
              ? 'No classwork, homework, or participation marks yet'
              : 'Classwork / homework / participation average',
        );
      case AtRiskFactorIds.behaviour:
        final behaviour = _behaviourScore(
          className: className,
          studentName: studentName,
          studentId: studentId,
        );
        return AtRiskFactorScore(
          id: factor.id,
          label: factor.label,
          weight: factor.weight,
          threshold: factor.threshold,
          score: behaviour?.$1,
          detail: behaviour?.$2 ?? 'No conduct rating or open cases yet',
        );
      default:
        return AtRiskFactorScore(
          id: factor.id,
          label: factor.label,
          weight: factor.weight,
          threshold: factor.threshold,
          detail: 'Enter a staff score to include this factor',
        );
    }
  }

  double? _participationScore(StudentGradeReport? report) {
    if (report == null) return null;
    final marks = <double>[];
    for (final subject in report.subjects) {
      for (final mark in subject.assessments) {
        if (!mark.isEntered) continue;
        final id = mark.categoryId.toLowerCase();
        final label = mark.label.toLowerCase();
        if (_isParticipationMark(id, label)) {
          marks.add(mark.percentage);
        }
      }
    }
    if (marks.isEmpty) return null;
    return marks.reduce((a, b) => a + b) / marks.length;
  }

  bool _isParticipationMark(String id, String label) {
    bool hit(String value) =>
        value.contains('classwork') ||
        value.contains('homework') ||
        value.contains('participat') ||
        value.contains('engagement') ||
        value.contains('effort');
    return hit(id) || hit(label);
  }

  (double, String)? _behaviourScore({
    required String className,
    required String studentName,
    required String? studentId,
  }) {
    final id =
        (studentId ??
                _data
                    .findStudentInClass(
                      className: className,
                      studentName: studentName,
                    )
                    ?.id)
            ?.trim();
    StudentConductRating? conduct;
    if (id != null && id.isNotEmpty) {
      conduct = _data.getStudentConduct(className: className, studentId: id);
    }
    final openCases = DisciplineService.instance.allCases.where((c) {
      if (c.isClosed) return false;
      if (id != null &&
          id.isNotEmpty &&
          c.studentId.trim().toUpperCase() == id.toUpperCase()) {
        return true;
      }
      return c.studentName == studentName && c.className == className;
    }).toList();

    if (conduct == null && openCases.isEmpty) return null;

    final base = switch (conduct) {
      StudentConductRating.excellent => 100.0,
      StudentConductRating.satisfactory => 80.0,
      StudentConductRating.needsAttention => 40.0,
      null => 80.0,
    };
    final penalty = openCases.length * 15.0;
    final score = (base - penalty).clamp(0.0, 100.0);
    final parts = <String>[];
    if (conduct != null) {
      parts.add(switch (conduct) {
        StudentConductRating.excellent => 'Conduct: excellent',
        StudentConductRating.satisfactory => 'Conduct: satisfactory',
        StudentConductRating.needsAttention => 'Conduct: needs attention',
      });
    }
    if (openCases.isNotEmpty) {
      parts.add(
        '${openCases.length} open ${openCases.length == 1 ? 'case' : 'cases'}',
      );
    }
    return (score, parts.join(' · '));
  }

  TeacherClassInsight _insightForClass(
    String className,
    List<StudentRiskProfile> students,
  ) {
    final withSessions = students.where((s) => s.sessions > 0).toList();
    final present = students.fold<int>(0, (n, s) => n + s.present);
    final late = students.fold<int>(0, (n, s) => n + s.late);
    final absent = students.fold<int>(0, (n, s) => n + s.absent);
    final sessionMarks = present + late + absent;
    final attendanceRate = sessionMarks == 0 ? 0.0 : present / sessionMarks;
    final absenceRate = sessionMarks == 0 ? 0.0 : absent / sessionMarks;
    final graded = students.where((s) => s.hasGrades).toList();
    final gradeAverage = graded.isEmpty
        ? null
        : graded.map((s) => s.gradeAverage!).reduce((a, b) => a + b) /
              graded.length;
    final highAbsence = students.where((s) => s.highAbsence).toList();
    final others = students
        .where((s) => s.hasGrades && !s.highAbsence)
        .toList();
    final highAbsenceGraded = highAbsence.where((s) => s.hasGrades).toList();
    final highAbsenceGradeAverage = highAbsenceGraded.isEmpty
        ? null
        : highAbsenceGraded
                  .map((s) => s.gradeAverage!)
                  .reduce((a, b) => a + b) /
              highAbsenceGraded.length;
    final othersGradeAverage = others.isEmpty
        ? null
        : others.map((s) => s.gradeAverage!).reduce((a, b) => a + b) /
              others.length;

    String note;
    if (students.isEmpty) {
      note = 'No attendance or grade rows for this class yet.';
    } else if (highAbsenceGradeAverage != null &&
        othersGradeAverage != null &&
        highAbsenceGradeAverage + 5 < othersGradeAverage) {
      note =
          'Students with high absence average ${highAbsenceGradeAverage.toStringAsFixed(0)}% '
          'versus ${othersGradeAverage.toStringAsFixed(0)}% for the rest of the class.';
    } else if ((gradeAverage ?? 100) <
            AttendanceIntelligenceThresholds.lowGradeThreshold &&
        absenceRate >= AttendanceIntelligenceThresholds.highAbsenceRate) {
      note = 'Class marks and attendance are both weak.';
    } else {
      final atRisk = students.where((s) => s.isAtRisk).length;
      if (withSessions.isEmpty) {
        note =
            'Grades are on file; take attendance so absence can be compared.';
      } else if (atRisk > 0) {
        note =
            'Weighted snapshot from grades, attendance, participation, and behaviour. '
            '$atRisk student${atRisk == 1 ? '' : 's'} currently at-risk.';
      } else {
        note =
            'Weighted snapshot from grades, attendance, participation, and behaviour.';
      }
    }

    return TeacherClassInsight(
      className: className,
      studentCount: students.length,
      attendanceRate: attendanceRate,
      absenceRate: absenceRate,
      gradeAverage: gradeAverage,
      atRiskCount: students.where((s) => s.isAtRisk).length,
      highAbsenceCount: highAbsence.length,
      lowGradeCount: students.where((s) => s.lowGrades).length,
      highAbsenceGradeAverage: highAbsenceGradeAverage,
      othersGradeAverage: othersGradeAverage,
      note: note,
    );
  }

  int _maxConsecutiveAbsences(String className, String studentName) {
    final history = _data.getAttendanceHistory(className)
      ..sort((a, b) => a.date.compareTo(b.date));
    var maxStreak = 0;
    var streak = 0;
    for (final session in history) {
      AttendanceStatus? status;
      for (final entry in session.entries) {
        if (entry.studentName == studentName) {
          status = entry.status;
          break;
        }
      }
      if (status == AttendanceStatus.absent) {
        streak += 1;
        if (streak > maxStreak) maxStreak = streak;
      } else if (status != null) {
        streak = 0;
      }
    }
    return maxStreak;
  }

  AbsencePattern? _weekdayCluster(String className, String studentName) {
    final counts = <int, int>{};
    var total = 0;
    for (final session in _data.getAttendanceHistory(className)) {
      for (final entry in session.entries) {
        if (entry.studentName != studentName) continue;
        if (entry.status != AttendanceStatus.absent) continue;
        counts[session.date.weekday] = (counts[session.date.weekday] ?? 0) + 1;
        total += 1;
      }
    }
    if (total < AttendanceIntelligenceThresholds.minAbsencesForCluster) {
      return null;
    }
    var bestDay = 1;
    var best = 0;
    counts.forEach((day, n) {
      if (n > best) {
        best = n;
        bestDay = day;
      }
    });
    if (best / total < AttendanceIntelligenceThresholds.weekdayClusterShare) {
      return null;
    }
    const names = {
      DateTime.monday: 'Mondays',
      DateTime.tuesday: 'Tuesdays',
      DateTime.wednesday: 'Wednesdays',
      DateTime.thursday: 'Thursdays',
      DateTime.friday: 'Fridays',
      DateTime.saturday: 'Saturdays',
      DateTime.sunday: 'Sundays',
    };
    return AbsencePattern(
      kind: AbsencePatternKind.weekdayCluster,
      label:
          '${names[bestDay] ?? 'One weekday'} account for $best of $total absences',
    );
  }
}

class _StudentKey {
  const _StudentKey(this.className, this.studentName);
  final String className;
  final String studentName;
}
