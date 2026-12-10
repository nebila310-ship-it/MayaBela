import 'package:mayabela/models/announcement.dart';
import 'package:mayabela/models/attendance_intelligence_models.dart';
import 'package:mayabela/models/markbook.dart';
import 'package:mayabela/models/teacher_features.dart';
import 'package:mayabela/services/attendance_intelligence_service.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/finance_service.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_access_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

/// Calculated answer from live school stores. Never invents counts.
class MayaAnalyticsAnswer {
  const MayaAnalyticsAnswer({
    required this.text,
    required this.intent,
  });

  final String text;
  final MayaMetricIntent intent;
}

enum MayaMetricIntent {
  overview,
  attendanceToday,
  attendanceWeek,
  grades,
  participation,
  matrix,
  enrollment,
  fees,
  child,
}

/// Turns school-data questions into arithmetic on attendance, grades,
/// and participation — class slice and whole-school — without sending
/// student names to the cloud model.
class MayaSchoolAnalyticsService {
  MayaSchoolAnalyticsService._();
  static final instance = MayaSchoolAnalyticsService._();

  final _data = SchoolDataService.instance;
  final _intel = AttendanceIntelligenceService.instance;
  final _students = StudentRegistryService.instance;
  final _teachers = TeacherRegistryService.instance;

  /// Aggregates only (no names) for the Gemini system prompt.
  Map<String, dynamic> cloudFacts({DateTime? now}) {
    final day = _day(now ?? _clock());
    final scope = _scope();
    if (scope.blocked || scope.childOnly) {
      return {
        'note': scope.blocked
            ? 'This role does not receive school-wide metrics.'
            : 'Parent/student answers stay on linked children only.',
      };
    }
    final tally = _tallyDay(day, allowed: scope.classes);
    final matrix = _matrix(scope.classes);
    final enrolled = _enrolledCount(scope.classes);
    return {
      'asOf': day.toIso8601String(),
      'enrolled': enrolled,
      'staff': _teacherCount(),
      'today': tally.toMap(),
      'classesToday': [
        for (final name in tally.classNames)
          {'className': name, ...tally.forClass(name).toMap()},
      ],
      'grades': {
        'average': _round1(matrix.gradeAverage),
        'scored': matrix.gradeCount,
      },
      'participation': {
        'average': _round1(matrix.participationAverage),
        'scored': matrix.participationCount,
      },
      'standing': {
        'average': _round1(matrix.standingAverage),
        'atRisk': matrix.atRisk,
        'watch': matrix.watch,
      },
    };
  }

  String? tryAnswer(
    String question, {
    String? roleKey,
    DateTime? now,
  }) {
    final q = _normalize(question);
    if (q.isEmpty) return null;
    if (_isHowTo(q) && !_hasCalcCue(q)) return null;
    if (!_hasCalcCue(q) &&
        !_hasOverviewCue(q) &&
        !_mentionsKnownClass(q)) {
      return null;
    }

    final role = roleKey ??
        AuthService.currentUser?.roleKey ??
        AuthService.roleAdmin;
    if (role == AuthService.roleDriver ||
        role == 'platform_owner') {
      return null;
    }

    final intent = _intentFor(q);
    if (intent == null) return null;

    final computed = answer(
      question,
      roleKey: role,
      now: now,
      intent: intent,
    );
    return computed?.text;
  }

  MayaAnalyticsAnswer? answer(
    String question, {
    String? roleKey,
    DateTime? now,
    MayaMetricIntent? intent,
  }) {
    final q = _normalize(question);
    final resolved = intent ?? _intentFor(q);
    if (resolved == null) return null;

    final day = _day(now ?? _clock());
    final scope = _scope();
    if (scope.blocked) {
      return MayaAnalyticsAnswer(
        text: 'School-wide numbers are for staff. I can still help with '
            'how to use the app — ask about a screen by name.',
        intent: resolved,
      );
    }
    if (scope.childOnly) {
      return MayaAnalyticsAnswer(
        text: _childBrief(q, day),
        intent: MayaMetricIntent.child,
      );
    }

    final wanted = _classesFromQuestion(q, scope.classes);
    final slice = wanted.isEmpty ? scope.classes : wanted;
    final namedSlice = wanted.isNotEmpty;
    final schoolLabel = AuthService.mayReadAllSchoolData ||
            AuthService.currentUser?.roleKey == AuthService.roleAdmin
        ? 'whole school'
        : 'your classes';
    final schoolTally = _tallyDay(day, allowed: scope.classes);
    final sliceTally = namedSlice
        ? _tallyDay(day, allowed: slice)
        : schoolTally;
    final weekTally = _tallyRange(
      from: day.subtract(const Duration(days: 6)),
      to: day,
      allowed: slice,
    );
    final matrix = _matrix(slice);
    final schoolMatrix = namedSlice ? _matrix(scope.classes) : matrix;
    final scopedEnrolled = _enrolledCount(scope.classes);
    final sliceEnrolled = _enrolledCount(slice);

    final text = switch (resolved) {
      MayaMetricIntent.attendanceToday ||
      MayaMetricIntent.attendanceWeek =>
        _formatAttendance(
          day: day,
          intent: resolved,
          namedSlice: namedSlice,
          sliceNames: slice,
          sliceTally: resolved == MayaMetricIntent.attendanceWeek
              ? weekTally
              : sliceTally,
          schoolTally: schoolTally,
          schoolLabel: schoolLabel,
          sliceEnrolled: sliceEnrolled,
          scopedEnrolled: scopedEnrolled,
          wantNames: _wantsNames(q),
        ),
      MayaMetricIntent.grades => _formatGrades(
          namedSlice: namedSlice,
          sliceNames: slice,
          matrix: matrix,
          schoolMatrix: schoolMatrix,
        ),
      MayaMetricIntent.participation => _formatParticipation(
          namedSlice: namedSlice,
          sliceNames: slice,
          matrix: matrix,
          schoolMatrix: schoolMatrix,
        ),
      MayaMetricIntent.matrix => _formatMatrix(
          namedSlice: namedSlice,
          sliceNames: slice,
          matrix: matrix,
          schoolMatrix: schoolMatrix,
        ),
      MayaMetricIntent.enrollment => _formatEnrollment(
          namedSlice: namedSlice,
          sliceNames: slice,
          schoolClasses: scope.classes,
        ),
      MayaMetricIntent.fees => _formatFees(),
      MayaMetricIntent.overview || MayaMetricIntent.child => _formatOverview(
          day: day,
          namedSlice: namedSlice,
          sliceNames: slice,
          schoolLabel: schoolLabel,
          tally: sliceTally,
          schoolTally: schoolTally,
          sliceEnrolled: sliceEnrolled,
          scopedEnrolled: scopedEnrolled,
          matrix: matrix,
          schoolMatrix: schoolMatrix,
        ),
    };
    return MayaAnalyticsAnswer(text: text, intent: resolved);
  }

  MayaMetricIntent? _intentFor(String q) {
    if (_opsOnly(q)) return null;
    if (_matches(q, const [
          'matrix',
          'at-risk',
          'at risk',
          'atrisk',
          'combined standing',
          'risk profile',
        ]) ||
        (_matches(q, const ['grade', 'mark', 'score', 'average']) &&
            _matches(q, const ['attendance']) &&
            _matches(q, const [
              'participat',
              'classwork',
              'engagement',
            ]))) {
      return MayaMetricIntent.matrix;
    }
    if (_matches(q, const [
      'fee',
      'outstanding',
      'revenue',
      'collected',
      'billed',
    ])) {
      return MayaMetricIntent.fees;
    }
    if (_matches(q, const [
          'participat',
          'classwork',
          'engagement',
          'effort mark',
        ]) &&
        !_matches(q, const ['late', 'absent', 'attendance'])) {
      return MayaMetricIntent.participation;
    }
    if (_matches(q, const [
          'underperform',
          'top scor',
          'grade average',
          'average mark',
          'average grade',
          'mean score',
        ]) ||
        (_matches(q, const ['grade', 'mark', 'score']) &&
            _matches(q, const [
              'average',
              'percent',
              '%',
              'how many',
              'below',
            ]) &&
            !_matches(q, const ['late', 'absent', 'attendance']))) {
      return MayaMetricIntent.grades;
    }
    if (_matches(q, const [
      'this week',
      'last 7',
      'past week',
      'weekly attendance',
    ])) {
      return MayaMetricIntent.attendanceWeek;
    }
    if (_matches(q, const [
          'late',
          'tardy',
          'absent',
          'absence',
          'present',
          'attendance',
          'on time',
          'ዘገይ',
          'ቀሪ',
        ]) ||
        (_matches(q, const ['today', 'this morning']) &&
            _matches(q, const ['class', 'school']))) {
      return MayaMetricIntent.attendanceToday;
    }
    if (_matches(q, const [
      'how many student',
      'how many teacher',
      'how many staff',
      'enrolled',
      'enrollment',
      'headcount',
      'roster size',
    ])) {
      return MayaMetricIntent.enrollment;
    }
    if (_matches(q, const [
      'overview',
      'dashboard',
      'school status',
      'current status',
      'analyze',
      'analysis',
      'metrics',
      'metric',
      'report',
      'snapshot',
      'live numbers',
      'how is the school',
      'school data',
    ])) {
      return MayaMetricIntent.overview;
    }
    if (_mentionsKnownClass(q)) return MayaMetricIntent.overview;
    return null;
  }

  _QueryScope _scope() {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleParent || role == AuthService.roleStudent) {
      return const _QueryScope(childOnly: true);
    }
    if (role == AuthService.roleDriver || role == 'platform_owner') {
      return const _QueryScope(blocked: true);
    }
    final all = _data.getAllClassNames();
    if (AuthService.mayReadAllSchoolData ||
        role == AuthService.roleAdmin) {
      return _QueryScope(classes: all);
    }
    if (role == AuthService.roleTeacher) {
      final staff = AuthService.currentUser?.staffRoles ?? const <String>[];
      if (staff.isNotEmpty) return _QueryScope(classes: all);
      final mine = TeacherAccessService.instance.myClasses
          .map((a) => a.className.trim())
          .where((n) => n.isNotEmpty)
          .toSet();
      if (mine.isEmpty) return _QueryScope(classes: const []);
      return _QueryScope(
        classes: [
          for (final name in all)
            if (mine.any(
              (m) => StudentRegistryService.classNamesMatch(m, name),
            ))
              name,
        ],
      );
    }
    return _QueryScope(classes: all);
  }

  _DayTally _tallyDay(DateTime day, {required List<String> allowed}) {
    final tally = _DayTally();
    final sessions = _data.getAttendanceSessionsForDate(day);
    for (final session in sessions) {
      if (!_classAllowed(session.className, allowed)) continue;
      for (final entry in session.entries) {
        final status = _data.effectiveAttendanceStatus(entry, session.date);
        tally.add(session.className, status, entry.studentName);
      }
    }
    return tally;
  }

  _DayTally _tallyRange({
    required DateTime from,
    required DateTime to,
    required List<String> allowed,
  }) {
    final tally = _DayTally();
    for (final session in _data.attendanceSnapshot()) {
      final day = _day(session.date);
      if (day.isBefore(from) || day.isAfter(to)) continue;
      if (!_classAllowed(session.className, allowed)) continue;
      for (final entry in session.entries) {
        final status = _data.effectiveAttendanceStatus(entry, session.date);
        tally.add(session.className, status, entry.studentName);
      }
    }
    return tally;
  }

  _MatrixSnap _matrix(List<String> allowed) {
    if (allowed.isEmpty && !AuthService.mayReadAllSchoolData) {
      return const _MatrixSnap();
    }
    final profiles = allowed.isEmpty
        ? _intel.profiles()
        : _intel.profiles(classNames: allowed);
    var attendSum = 0.0;
    var attendN = 0;
    var standSum = 0.0;
    var standN = 0;
    var atRisk = 0;
    var watch = 0;
    final byClass = <String, _ClassMatrix>{};

    for (final p in profiles) {
      final bucket = byClass.putIfAbsent(p.className, _ClassMatrix.new);
      bucket.students++;
      if (p.isAtRisk) {
        atRisk++;
        bucket.atRisk++;
      } else if (p.level != RiskLevel.clear) {
        watch++;
        bucket.watch++;
      }
      if (p.sessions > 0) {
        attendSum += p.attendanceRate * 100;
        attendN++;
        bucket.attendSum += p.attendanceRate * 100;
        bucket.attendN++;
      }
      if (p.standing != null) {
        standSum += p.standing!;
        standN++;
        bucket.standSum += p.standing!;
        bucket.standN++;
      }
    }

    _fillMatrixFromMarkbook(allowed, byClass);
    var gradeSum = 0.0;
    var gradeN = 0;
    var partSum = 0.0;
    var partN = 0;
    for (final row in byClass.values) {
      if (row.students < row.gradeN) row.students = row.gradeN;
      gradeSum += row.gradeSum;
      gradeN += row.gradeN;
      partSum += row.partSum;
      partN += row.partN;
    }

    return _MatrixSnap(
      gradeAverage: gradeN == 0 ? null : gradeSum / gradeN,
      gradeCount: gradeN,
      participationAverage: partN == 0 ? null : partSum / partN,
      participationCount: partN,
      attendanceAverage: attendN == 0 ? null : attendSum / attendN,
      attendanceCount: attendN,
      standingAverage: standN == 0 ? null : standSum / standN,
      atRisk: atRisk,
      watch: watch,
      students: profiles.isEmpty
          ? byClass.values.fold(0, (n, r) => n + r.students)
          : profiles.length,
      byClass: byClass,
    );
  }

  void _fillMatrixFromMarkbook(
    List<String> allowed,
    Map<String, _ClassMatrix> byClass,
  ) {
    final classes = allowed.isNotEmpty ? allowed : _data.getAllClassNames();
    for (final className in classes) {
      for (final student in _students.studentsForClass(
        className,
        schoolId: _schoolId,
      )) {
        final report =
            _data.getGradeReportForStudentId(student.studentId) ??
            _data.getGradeReportForStudent(student.fullName);
        if (report == null || report.subjects.isEmpty) continue;
        final bucket = byClass.putIfAbsent(className, _ClassMatrix.new);
        bucket.gradeSum += report.average;
        bucket.gradeN++;
        final part = _participationFromReport(report);
        if (part != null) {
          bucket.partSum += part;
          bucket.partN++;
        }
      }
    }
  }

  double? _participationFromReport(StudentGradeReport report) {
    final marks = <double>[];
    for (final subject in report.subjects) {
      for (final mark in subject.assessments) {
        if (!mark.isEntered) continue;
        if (_isParticipationMark(mark)) marks.add(mark.percentage);
      }
    }
    if (marks.isEmpty) return null;
    return marks.reduce((a, b) => a + b) / marks.length;
  }

  bool _isParticipationMark(AssessmentMark mark) {
    bool hit(String value) =>
        value.contains('classwork') ||
        value.contains('homework') ||
        value.contains('participat') ||
        value.contains('engagement') ||
        value.contains('effort');
    return hit(mark.categoryId.toLowerCase()) ||
        hit(mark.label.toLowerCase());
  }

  String _formatAttendance({
    required DateTime day,
    required MayaMetricIntent intent,
    required bool namedSlice,
    required List<String> sliceNames,
    required _DayTally sliceTally,
    required _DayTally schoolTally,
    required String schoolLabel,
    required int sliceEnrolled,
    required int scopedEnrolled,
    required bool wantNames,
  }) {
    final label = intent == MayaMetricIntent.attendanceWeek
        ? 'Last 7 days through ${_prettyDay(day)}'
        : 'Today (${_prettyDay(day)})';
    final buf = StringBuffer();
    if (namedSlice) {
      buf.writeln('$label — ${sliceNames.join(', ')}');
      buf.writeln(_tallyLines(sliceTally, enrolled: sliceEnrolled));
      if (wantNames) {
        buf.writeln(_nameLines(sliceTally));
      }
      buf.writeln();
      buf.writeln('${_titleCase(schoolLabel)} (same period)');
      buf.write(_tallyLines(schoolTally, enrolled: scopedEnrolled));
    } else {
      buf.writeln('$label — $schoolLabel');
      buf.writeln(_tallyLines(schoolTally, enrolled: scopedEnrolled));
      buf.writeln();
      buf.writeln('By class');
      buf.write(_classTallyTable(schoolTally));
    }
    return buf.toString().trim();
  }

  String _formatGrades({
    required bool namedSlice,
    required List<String> sliceNames,
    required _MatrixSnap matrix,
    required _MatrixSnap schoolMatrix,
  }) {
    final buf = StringBuffer();
    final where = namedSlice ? sliceNames.join(', ') : 'whole school';
    buf.writeln('Grade analysis — $where');
    buf.writeln(
      'Average mark: ${_pctPoints(matrix.gradeAverage)} '
      '(${matrix.gradeCount} scored ${matrix.gradeCount == 1 ? 'student' : 'students'}).',
    );
    if (matrix.gradeCount == 0) {
      buf.writeln('No published marks in this slice yet.');
    }
    if (!namedSlice) {
      buf.writeln();
      buf.writeln('By class (grade average)');
      buf.write(_classGradeTable(matrix));
    } else {
      buf.writeln();
      buf.writeln(
        'Whole school average: ${_pctPoints(schoolMatrix.gradeAverage)} '
        'across ${schoolMatrix.gradeCount} scored students.',
      );
    }
    return buf.toString().trim();
  }

  String _formatParticipation({
    required bool namedSlice,
    required List<String> sliceNames,
    required _MatrixSnap matrix,
    required _MatrixSnap schoolMatrix,
  }) {
    final where = namedSlice ? sliceNames.join(', ') : 'whole school';
    final buf = StringBuffer();
    buf.writeln('Participation (classwork / homework / engagement) — $where');
    buf.writeln(
      'Average: ${_pctPoints(matrix.participationAverage)} '
      '(${matrix.participationCount} students with marks).',
    );
    if (!namedSlice) {
      buf.writeln();
      buf.writeln('By class');
      final names = matrix.byClass.keys.toList()..sort();
      for (final name in names) {
        final row = matrix.byClass[name]!;
        buf.writeln(
          '• $name — ${_pctPoints(row.participationAverage)} '
          '(${row.partN} marked)',
        );
      }
      if (names.isEmpty) {
        buf.writeln('No participation marks entered yet.');
      }
    } else {
      buf.writeln(
        'Whole school: ${_pctPoints(schoolMatrix.participationAverage)} '
        'across ${schoolMatrix.participationCount} students.',
      );
    }
    return buf.toString().trim();
  }

  String _formatMatrix({
    required bool namedSlice,
    required List<String> sliceNames,
    required _MatrixSnap matrix,
    required _MatrixSnap schoolMatrix,
  }) {
    final policy = _intel.policy;
    final gradeW = policy.factor(AtRiskFactorIds.grade)?.weight ?? 40;
    final attendW = policy.factor(AtRiskFactorIds.attendance)?.weight ?? 30;
    final partW = policy.factor(AtRiskFactorIds.participation)?.weight ?? 15;
    final where = namedSlice ? sliceNames.join(', ') : 'whole school';
    final buf = StringBuffer();
    buf.writeln('Matrix — grades × attendance × participation ($where)');
    buf.writeln(
      'Weighted standing uses school rules: grades ${gradeW.round()}%, '
      'attendance ${attendW.round()}%, participation ${partW.round()}% '
      '(plus behaviour / custom factors when scored).',
    );
    buf.writeln();
    buf.writeln(_matrixLines(matrix));
    if (!namedSlice) {
      buf.writeln();
      buf.writeln('By class (weakest combined standing first)');
      buf.write(_classMatrixTable(matrix));
    } else {
      buf.writeln();
      buf.writeln('Whole school');
      buf.write(_matrixLines(schoolMatrix));
    }
    return buf.toString().trim();
  }

  String _formatEnrollment({
    required bool namedSlice,
    required List<String> sliceNames,
    required List<String> schoolClasses,
  }) {
    final schoolId = _schoolId;
    final teachers = _teacherCount();
    final buf = StringBuffer();
    if (namedSlice) {
      final n = _enrolledCount(sliceNames);
      buf.writeln(
        '${sliceNames.join(', ')}: $n enrolled '
        '${n == 1 ? 'student' : 'students'}.',
      );
      buf.writeln(
        'Whole school: ${_enrolledCount()} students, $teachers staff.',
      );
    } else {
      buf.writeln(
        'Enrollment: ${_enrolledCount()} students, $teachers staff.',
      );
      buf.writeln();
      buf.writeln('By class');
      final names = schoolClasses.toList()..sort();
      for (final name in names) {
        final n = _students.studentsForClass(name, schoolId: schoolId).length;
        if (n == 0) continue;
        buf.writeln('• $name — $n');
      }
    }
    return buf.toString().trim();
  }

  String _formatFees() {
    if (!AuthService.mayReadAllSchoolData &&
        AuthService.currentUser?.roleKey != AuthService.roleAdmin) {
      final due = _data.getPaymentSummary(parentOnly: true);
      return 'Your linked fees: ${_money(due.totalDue)} due, '
          '${_money(due.totalPaid)} paid, ${due.overdueCount} overdue.';
    }
    final pay = _data.getPaymentSummary(parentOnly: false);
    final fin = FinanceService.instance.controlTotals(_schoolId);
    final outstanding = pay.totalDue + fin.outstanding;
    return 'Fees (school totals, not a forecast):\n'
        '• Collected (fee records): ${_money(pay.totalPaid)}\n'
        '• Outstanding (fees + invoices): ${_money(outstanding)}\n'
        '• Overdue fee rows: ${pay.overdueCount}\n'
        '• Overdue invoices: ${fin.overdueCount}';
  }

  String _formatOverview({
    required DateTime day,
    required bool namedSlice,
    required List<String> sliceNames,
    required String schoolLabel,
    required _DayTally tally,
    required _DayTally schoolTally,
    required int sliceEnrolled,
    required int scopedEnrolled,
    required _MatrixSnap matrix,
    required _MatrixSnap schoolMatrix,
  }) {
    final buf = StringBuffer();
    final where = namedSlice ? sliceNames.join(', ') : schoolLabel;
    buf.writeln('School data — $where (${_prettyDay(day)})');
    buf.writeln(
      'Enrollment: ${namedSlice ? sliceEnrolled : scopedEnrolled} students, '
      '${_teacherCount()} staff.',
    );
    buf.writeln();
    buf.writeln('Attendance today');
    buf.writeln(
      _tallyLines(
        tally,
        enrolled: namedSlice ? sliceEnrolled : scopedEnrolled,
      ),
    );
    if (!namedSlice) {
      buf.writeln();
      buf.writeln('By class (late / absent of marked)');
      buf.write(_classTallyTable(schoolTally, compact: true));
    }
    buf.writeln();
    buf.writeln('Matrix (grades × attendance × participation)');
    buf.write(_matrixLines(matrix));
    if (namedSlice) {
      buf.writeln();
      buf.writeln('Whole school standing: ${_pctPoints(schoolMatrix.standingAverage)}; '
          '${schoolMatrix.atRisk} at-risk.');
    }
    return buf.toString().trim();
  }

  String _childBrief(String q, DateTime day) {
    final ids = AuthService.activeLinkedStudentIds();
    if (ids.isEmpty) {
      return 'I can calculate your own child\'s attendance and marks after '
          'the parent link is approved. School-wide late/absent totals stay '
          'with teachers and admin.';
    }
    final buf = StringBuffer();
    buf.writeln(
      'Your children only — I do not share other classes\' names or totals.',
    );
    var any = false;
    for (final id in ids) {
      final student = _students.lookupById(id) ?? _students.lookupAnyById(id);
      if (student == null) continue;
      any = true;
      final className = student.className;
      final sessions = _data.getAttendanceSessionsForDate(day);
      AttendanceStatus? today;
      for (final session in sessions) {
        if (!StudentRegistryService.classNamesMatch(
          session.className,
          className,
        )) {
          continue;
        }
        for (final entry in session.entries) {
          if (entry.matches(studentId: student.studentId, studentName: student.fullName)) {
            today = _data.effectiveAttendanceStatus(entry, session.date);
            break;
          }
        }
      }
      final report = _data.getGradeReportForStudentId(student.studentId) ??
          _data.getGradeReportForStudent(student.fullName);
      final part = report == null ? null : _participationFromReport(report);
      buf.writeln();
      buf.writeln('${student.fullName} (${student.className})');
      buf.writeln(
        '• Today: ${today == null || today == AttendanceStatus.unmarked ? 'not marked yet' : today.name}',
      );
      if (report != null && report.subjects.isNotEmpty) {
        buf.writeln(
          '• Grade average: ${_pctPoints(report.average)} '
          'across ${report.subjects.length} subjects.',
        );
      } else {
        buf.writeln('• Grade average: no published marks yet.');
      }
      buf.writeln(
        '• Participation: ${_pctPoints(part)}',
      );
    }
    if (!any) {
      return 'I could not match a linked child on this school\'s register yet.';
    }
    if (_intentFor(q) == MayaMetricIntent.matrix ||
        _matches(q, const ['school', 'overall', 'whole', 'all class'])) {
      buf.writeln();
      buf.writeln(
        'School-wide late/absent and the class matrix are staff-only.',
      );
    }
    return buf.toString().trim();
  }

  String _tallyLines(_DayTally tally, {required int enrolled}) {
    final marked = tally.marked;
    final onCampus = tally.present + tally.late;
    return '• Enrolled: $enrolled\n'
        '• Marked: $marked${enrolled == 0 ? '' : ' (${_pct(marked, enrolled)} of enrolled)'}\n'
        '• Present on time: ${tally.present} (${_pct(tally.present, marked)} of marked)\n'
        '• Late: ${tally.late} (${_pct(tally.late, marked)} of marked)\n'
        '• Absent: ${tally.absent} (${_pct(tally.absent, marked)} of marked)\n'
        '• Excused: ${tally.excused}\n'
        '• On campus (present + late): $onCampus (${_pct(onCampus, marked)} of marked)';
  }

  String _classTallyTable(_DayTally tally, {bool compact = false}) {
    final names = tally.classNames;
    if (names.isEmpty) {
      return 'No attendance sessions saved for this period.';
    }
    final buf = StringBuffer();
    for (final name in names) {
      final row = tally.forClass(name);
      if (compact) {
        buf.writeln(
          '• $name — ${row.late} late, ${row.absent} absent of ${row.marked} marked',
        );
      } else {
        buf.writeln(
          '• $name — present ${row.present}, late ${row.late} '
          '(${_pct(row.late, row.marked)}), absent ${row.absent} '
          '(${_pct(row.absent, row.marked)}) of ${row.marked} marked',
        );
      }
    }
    return buf.toString().trimRight();
  }

  String _nameLines(_DayTally tally) {
    final buf = StringBuffer();
    if (tally.lateNames.isNotEmpty) {
      buf.writeln('Late: ${_joinNames(tally.lateNames)}');
    }
    if (tally.absentNames.isNotEmpty) {
      buf.writeln('Absent: ${_joinNames(tally.absentNames)}');
    }
    if (tally.lateNames.isEmpty && tally.absentNames.isEmpty) {
      buf.writeln('No late or absent names on the saved register.');
    }
    return buf.toString().trimRight();
  }

  String _joinNames(List<String> names) {
    const cap = 12;
    if (names.length <= cap) return names.join(', ');
    return '${names.take(cap).join(', ')} (+${names.length - cap} more)';
  }

  String _classGradeTable(_MatrixSnap matrix) {
    final names = matrix.byClass.keys.toList()..sort();
    if (names.isEmpty) return 'No scored classes yet.';
    final buf = StringBuffer();
    for (final name in names) {
      final row = matrix.byClass[name]!;
      if (row.gradeN == 0) continue;
      buf.writeln(
        '• $name — ${_pctPoints(row.gradeAverage)} (${row.gradeN} students)',
      );
    }
    return buf.toString().trimRight();
  }

  String _matrixLines(_MatrixSnap matrix) {
    return '• Students in slice: ${matrix.students}\n'
        '• Grade average: ${_pctPoints(matrix.gradeAverage)} '
        '(${matrix.gradeCount} scored)\n'
        '• Attendance rate: ${_pctPoints(matrix.attendanceAverage)} '
        '(${matrix.attendanceCount} with sessions)\n'
        '• Participation average: ${_pctPoints(matrix.participationAverage)} '
        '(${matrix.participationCount} marked)\n'
        '• Combined standing: ${_pctPoints(matrix.standingAverage)}\n'
        '• At-risk: ${matrix.atRisk}  ·  Watch: ${matrix.watch}';
  }

  String _classMatrixTable(_MatrixSnap matrix) {
    final rows = matrix.byClass.entries.toList()
      ..sort((a, b) {
        final sa = a.value.standingAverage ?? 101;
        final sb = b.value.standingAverage ?? 101;
        return sa.compareTo(sb);
      });
    if (rows.isEmpty) return 'No class matrix yet — save attendance and marks.';
    final buf = StringBuffer();
    for (final entry in rows) {
      final row = entry.value;
      buf.writeln(
        '• ${entry.key} — standing ${_pctPoints(row.standingAverage)}, '
        'grades ${_pctPoints(row.gradeAverage)}, '
        'attendance ${_pctPoints(row.attendanceAverage)}, '
        'participation ${_pctPoints(row.participationAverage)}; '
        '${row.atRisk} at-risk / ${row.students} students',
      );
    }
    return buf.toString().trimRight();
  }

  int _enrolledCount([List<String>? classes]) {
    final sid = _schoolId;
    if (classes == null || classes.isEmpty) {
      return _students.studentsForSchool(sid).length;
    }
    final seen = <String>{};
    var n = 0;
    for (final name in classes) {
      for (final student in _students.studentsForClass(name, schoolId: sid)) {
        if (seen.add(student.studentId.toUpperCase())) n++;
      }
    }
    return n;
  }

  int _teacherCount() =>
      _teachers.teachersForSchool(_schoolId).length;

  String get _schoolId =>
      (AuthService.activeSchoolId ??
              AuthService.currentUser?.schoolId ??
              '')
          .trim()
          .toUpperCase();

  List<String> _classesFromQuestion(String q, List<String> allowed) {
    if (allowed.isEmpty) return const [];
    final hits = <String>[];
    final ranked = [...allowed]
      ..sort((a, b) => b.trim().length.compareTo(a.trim().length));
    for (final name in ranked) {
      final canon = StudentRegistryService.canonicalClassName(name);
      final lower = canon.toLowerCase();
      final compact = lower.replaceAll(RegExp(r'\s+'), '');
      if (q.contains(lower) ||
          (compact.length >= 3 && q.contains(compact))) {
        hits.add(name);
      }
    }
    if (hits.isNotEmpty) return hits;

    final gradeHits = <String>[];
    for (final name in allowed) {
      final grade = _gradeHead(name);
      if (grade.length < 3) continue;
      final token = grade.toLowerCase();
      final compact = token.replaceAll(RegExp(r'\s+'), '');
      final pattern = RegExp(
        '(^|[^a-z0-9])${RegExp.escape(token)}([^a-z0-9]|\$)',
      );
      final compactPattern = RegExp(
        '(^|[^a-z0-9])${RegExp.escape(compact)}([^a-z0-9]|\$)',
      );
      if (pattern.hasMatch(q) || compactPattern.hasMatch(q)) {
        gradeHits.add(name);
      }
    }
    return gradeHits;
  }

  bool _mentionsKnownClass(String q) {
    return _classesFromQuestion(q, _data.getAllClassNames()).isNotEmpty;
  }

  String _gradeHead(String className) {
    final trimmed = StudentRegistryService.canonicalClassName(className).trim();
    final gradeNum = RegExp(
      r'^(Grade\s*\d+)',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (gradeNum != null) return gradeNum.group(1)!;
    final kg = RegExp(
      r'^(PKG|LKG|UKG|PreKG|Pre-KG|Nursery|KG\s*\d*)',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (kg != null) return kg.group(1)!;
    final space = trimmed.indexOf(' ');
    return space <= 0 ? trimmed : trimmed.substring(0, space);
  }

  bool _classAllowed(String className, List<String> allowed) {
    if (allowed.isEmpty) {
      return AuthService.mayReadAllSchoolData ||
          AuthService.currentUser?.roleKey == AuthService.roleAdmin;
    }
    return allowed.any(
      (name) => StudentRegistryService.classNamesMatch(name, className),
    );
  }

  bool _isHowTo(String q) {
    return q.startsWith('how do i') ||
        q.startsWith('how to') ||
        q.startsWith('how can i') ||
        q.startsWith('where do i') ||
        q.startsWith('where can i') ||
        q.startsWith('help me open') ||
        q.startsWith('help me add');
  }

  bool _hasCalcCue(String q) {
    return _matches(q, const [
      'late',
      'tardy',
      'absent',
      'absence',
      'how many',
      'count',
      'average',
      'percent',
      '%',
      'rate',
      'matrix',
      'at-risk',
      'at risk',
      'participat',
      'enrolled',
      'enrollment',
      'outstanding',
      'headcount',
      'metric',
      'metrics',
      'ዘገይ',
      'ቀሪ',
    ]);
  }

  bool _hasOverviewCue(String q) {
    return _matches(q, const [
      'school status',
      'current status',
      'live numbers',
      'school data',
      'overview',
      'dashboard',
      'analyze',
      'analysis',
      'snapshot',
      'this week',
      'today',
    ]);
  }

  bool _opsOnly(String q) {
    return _matches(q, const [
          'mfa',
          'backup',
          'open finding',
          'overdue finding',
          'qa finding',
        ]) &&
        !_matches(q, const [
          'late',
          'absent',
          'attendance',
          'grade',
          'participat',
        ]);
  }

  bool _wantsNames(String q) {
    return _matches(q, const [
      'who is',
      'who are',
      'which student',
      'list',
      'names',
    ]);
  }

  bool _matches(String q, List<String> keys) {
    for (final key in keys) {
      if (q.contains(key)) return true;
    }
    return false;
  }

  String _normalize(String raw) =>
      raw.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  DateTime _clock() => _data.attendanceClock();

  DateTime _day(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  String _titleCase(String value) {
    if (value.isEmpty) return value;
    return '${value[0].toUpperCase()}${value.substring(1)}';
  }

  String _prettyDay(DateTime day) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${day.day} ${months[day.month - 1]} ${day.year}';
  }

  String _pct(num part, int total) {
    if (total <= 0) return 'n/a';
    return _pctPoints(part * 100 / total);
  }

  String _pctPoints(double? value) {
    if (value == null) return 'n/a';
    final rounded = value.roundToDouble();
    if ((value - rounded).abs() < 0.05) return '${rounded.round()}%';
    return '${value.toStringAsFixed(1)}%';
  }

  double? _round1(double? value) {
    if (value == null) return null;
    return double.parse(value.toStringAsFixed(1));
  }

  String _money(double n) {
    final rounded = n.round();
    if ((n - rounded).abs() < 0.005) return '$rounded ETB';
    return '${n.toStringAsFixed(2)} ETB';
  }
}

class _QueryScope {
  const _QueryScope({
    this.classes = const [],
    this.childOnly = false,
    this.blocked = false,
  });

  final List<String> classes;
  final bool childOnly;
  final bool blocked;
}

class _Counts {
  int present = 0;
  int late = 0;
  int absent = 0;
  int excused = 0;
  final lateNames = <String>[];
  final absentNames = <String>[];

  int get marked => present + late + absent + excused;

  Map<String, dynamic> toMap() => {
        'present': present,
        'late': late,
        'absent': absent,
        'excused': excused,
        'marked': marked,
      };

  void add(AttendanceStatus status, String studentName) {
    switch (status) {
      case AttendanceStatus.present:
        present++;
      case AttendanceStatus.late:
        late++;
        if (studentName.trim().isNotEmpty) lateNames.add(studentName.trim());
      case AttendanceStatus.absent:
        absent++;
        if (studentName.trim().isNotEmpty) absentNames.add(studentName.trim());
      case AttendanceStatus.excused:
        excused++;
      case AttendanceStatus.unmarked:
        break;
    }
  }
}

class _DayTally {
  final school = _Counts();
  final _byClass = <String, _Counts>{};

  void add(String className, AttendanceStatus status, String studentName) {
    school.add(status, studentName);
    _byClass.putIfAbsent(className, _Counts.new).add(status, studentName);
  }

  int get present => school.present;
  int get late => school.late;
  int get absent => school.absent;
  int get excused => school.excused;
  int get marked => school.marked;
  List<String> get lateNames => school.lateNames;
  List<String> get absentNames => school.absentNames;
  List<String> get classNames => _byClass.keys.toList()..sort();

  _Counts forClass(String name) => _byClass[name] ?? _Counts();

  Map<String, dynamic> toMap() => school.toMap();
}

class _ClassMatrix {
  int students = 0;
  int atRisk = 0;
  int watch = 0;
  double gradeSum = 0;
  int gradeN = 0;
  double partSum = 0;
  int partN = 0;
  double attendSum = 0;
  int attendN = 0;
  double standSum = 0;
  int standN = 0;

  double? get gradeAverage => gradeN == 0 ? null : gradeSum / gradeN;
  double? get participationAverage => partN == 0 ? null : partSum / partN;
  double? get attendanceAverage => attendN == 0 ? null : attendSum / attendN;
  double? get standingAverage => standN == 0 ? null : standSum / standN;
}

class _MatrixSnap {
  const _MatrixSnap({
    this.gradeAverage,
    this.gradeCount = 0,
    this.participationAverage,
    this.participationCount = 0,
    this.attendanceAverage,
    this.attendanceCount = 0,
    this.standingAverage,
    this.atRisk = 0,
    this.watch = 0,
    this.students = 0,
    this.byClass = const {},
  });

  final double? gradeAverage;
  final int gradeCount;
  final double? participationAverage;
  final int participationCount;
  final double? attendanceAverage;
  final int attendanceCount;
  final double? standingAverage;
  final int atRisk;
  final int watch;
  final int students;
  final Map<String, _ClassMatrix> byClass;
}
