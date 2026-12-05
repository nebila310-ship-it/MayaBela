/// LIA Phase F — attendance intelligence and rule-based at-risk flags.
/// Computed from existing attendance_sessions + Phase B grade reports,
/// plus participation (markbook classwork/homework) and behaviour
/// (conduct rating + open discipline cases). Not a grade store.

enum RiskLevel { clear, academicWatch, attendanceWatch, supportWatch, atRisk }

/// Four-factor average color for admins and other permitted staff.
/// Red below 75%, orange 75%–85%, green above 85%. Pending until a teacher
/// scores participation and behaviour.
enum StandingBand { pending, green, orange, red }

extension StandingBandX on StandingBand {
  String get label => switch (this) {
        StandingBand.pending => 'Needs teacher scores',
        StandingBand.green => 'Green (above 85%)',
        StandingBand.orange => 'Orange (75%–85%)',
        StandingBand.red => 'Red (below 75%)',
      };

  String get shortLabel => switch (this) {
        StandingBand.pending => 'Pending',
        StandingBand.green => 'Green',
        StandingBand.orange => 'Orange',
        StandingBand.red => 'Red',
      };

  /// Higher rank sorts first so reds stay at the top.
  int get sortRank => switch (this) {
        StandingBand.pending => 0,
        StandingBand.green => 1,
        StandingBand.orange => 2,
        StandingBand.red => 3,
      };

  static StandingBand fromAverage(double? average) {
    if (average == null) return StandingBand.pending;
    if (average < AttendanceIntelligenceThresholds.standingRedBelow) {
      return StandingBand.red;
    }
    if (average <= AttendanceIntelligenceThresholds.standingGreenAbove) {
      return StandingBand.orange;
    }
    return StandingBand.green;
  }
}

extension RiskLevelX on RiskLevel {
  String get label => switch (this) {
        RiskLevel.atRisk => 'Red (below 75%)',
        RiskLevel.attendanceWatch => 'Attendance watch',
        RiskLevel.academicWatch => 'Academic watch',
        RiskLevel.supportWatch => 'Orange (75%–85%)',
        RiskLevel.clear => 'Green (above 85%)',
      };

  String get detail => switch (this) {
        RiskLevel.atRisk =>
          'Red: four-factor average below 75%',
        RiskLevel.attendanceWatch => 'Attendance from the live register is weak',
        RiskLevel.academicWatch => 'Markbook average is below 75%',
        RiskLevel.supportWatch => 'Orange: four-factor average 75%–85%',
        RiskLevel.clear => 'Green: four-factor average above 85%',
      };
}

enum AbsencePatternKind {
  consecutiveAbsences,
  chronicAbsence,
  frequentLate,
  weekdayCluster,
}

enum AtRiskAssessmentStatus { none, watching, intervention, cleared }

abstract final class AtRiskFactorIds {
  static const grade = 'grade';
  static const attendance = 'attendance';
  static const participation = 'participation';
  static const behaviour = 'behaviour';

  static const builtIn = {grade, attendance, participation, behaviour};
}

class AbsencePattern {
  const AbsencePattern({
    required this.kind,
    required this.label,
    this.detail,
  });

  final AbsencePatternKind kind;
  final String label;
  final String? detail;

  Map<String, dynamic> toMap() => {
        'kind': kind.name,
        'label': label,
        if (detail != null) 'detail': detail,
      };

  factory AbsencePattern.fromMap(Map<String, dynamic> map) {
    return AbsencePattern(
      kind: AbsencePatternKind.values.firstWhere(
        (v) => v.name == map['kind'],
        orElse: () => AbsencePatternKind.chronicAbsence,
      ),
      label: map['label'] as String? ?? '',
      detail: map['detail'] as String?,
    );
  }
}

class BehaviourIncident {
  const BehaviourIncident({
    required this.id,
    required this.title,
    required this.kindLabel,
    required this.statusLabel,
    required this.createdAt,
    this.description = '',
    this.open = true,
  });

  final String id;
  final String title;
  final String kindLabel;
  final String statusLabel;
  final DateTime createdAt;
  final String description;
  final bool open;

  Map<String, dynamic> toMap() => {
        'id': id,
        'title': title,
        'kindLabel': kindLabel,
        'statusLabel': statusLabel,
        'createdAt': createdAt.toIso8601String(),
        'description': description,
        'open': open,
      };

  factory BehaviourIncident.fromMap(Map<String, dynamic> map) {
    return BehaviourIncident(
      id: map['id'] as String? ?? '',
      title: map['title'] as String? ?? '',
      kindLabel: map['kindLabel'] as String? ?? '',
      statusLabel: map['statusLabel'] as String? ?? '',
      createdAt: DateTime.tryParse(map['createdAt'] as String? ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      description: map['description'] as String? ?? '',
      open: map['open'] as bool? ?? true,
    );
  }
}

/// One weighted criterion in the at-risk policy. Built-in ids are grade,
/// attendance, participation, and behaviour; schools can add custom ones.
class AtRiskFactor {
  const AtRiskFactor({
    required this.id,
    required this.label,
    required this.weight,
    required this.threshold,
    this.enabled = true,
    this.custom = false,
  });

  final String id;
  final String label;
  final double weight;
  final double threshold;
  final bool enabled;
  final bool custom;

  bool get isBuiltIn => AtRiskFactorIds.builtIn.contains(id);

  AtRiskFactor copyWith({
    String? id,
    String? label,
    double? weight,
    double? threshold,
    bool? enabled,
    bool? custom,
  }) {
    return AtRiskFactor(
      id: id ?? this.id,
      label: label ?? this.label,
      weight: weight ?? this.weight,
      threshold: threshold ?? this.threshold,
      enabled: enabled ?? this.enabled,
      custom: custom ?? this.custom,
    );
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'label': label,
        'weight': weight,
        'threshold': threshold,
        'enabled': enabled,
        'custom': custom,
      };

  factory AtRiskFactor.fromMap(Map<String, dynamic> map) {
    return AtRiskFactor(
      id: (map['id'] as String? ?? '').trim(),
      label: (map['label'] as String? ?? '').trim(),
      weight: (map['weight'] as num?)?.toDouble() ?? 0,
      threshold: (map['threshold'] as num?)?.toDouble() ??
          AttendanceIntelligenceThresholds.lowGradeThreshold,
      enabled: map['enabled'] as bool? ?? true,
      custom: map['custom'] as bool? ?? false,
    );
  }
}

/// School-owned weights and cutoffs. Admins can add factors without a
/// code change; scoring renormalizes to the enabled weight total.
class AtRiskPolicy {
  const AtRiskPolicy({
    required this.factors,
    this.standingThreshold = 75,
    this.atRiskFailingShare = 0.5,
  });

  final List<AtRiskFactor> factors;
  final double standingThreshold;

  /// Flag at-risk when the share of enabled weight on failing factors
  /// reaches this value (default 50%). Two failing factors also flag.
  final double atRiskFailingShare;

  static AtRiskPolicy get defaults => AtRiskPolicy(
        factors: const [
          AtRiskFactor(
            id: AtRiskFactorIds.grade,
            label: 'Grades',
            weight: 25,
            threshold: AttendanceIntelligenceThresholds.lowGradeThreshold,
          ),
          AtRiskFactor(
            id: AtRiskFactorIds.attendance,
            label: 'Attendance',
            weight: 25,
            threshold: AttendanceIntelligenceThresholds.attendancePresentThreshold,
          ),
          AtRiskFactor(
            id: AtRiskFactorIds.participation,
            label: 'Participation',
            weight: 25,
            threshold: AttendanceIntelligenceThresholds.lowGradeThreshold,
          ),
          AtRiskFactor(
            id: AtRiskFactorIds.behaviour,
            label: 'Behaviour',
            weight: 25,
            threshold: AttendanceIntelligenceThresholds.lowGradeThreshold,
          ),
        ],
      );

  List<AtRiskFactor> get enabledFactors =>
      factors.where((f) => f.enabled && f.weight > 0).toList();

  double get enabledWeightTotal =>
      enabledFactors.fold(0, (sum, f) => sum + f.weight);

  AtRiskFactor? factor(String id) {
    for (final item in factors) {
      if (item.id == id) return item;
    }
    return null;
  }

  double failingWeightShare(List<AtRiskFactorScore> scores) {
    final total = enabledWeightTotal;
    if (total <= 0) return 0;
    final failing = scores.where((s) => s.fails).fold<double>(
          0,
          (sum, s) => sum + s.weight,
        );
    return failing / total;
  }

  double? compositeStanding(List<AtRiskFactorScore> scores) {
    return fourFactorAverage(scores);
  }

  /// Equal average of grades, attendance, participation, and behaviour.
  /// Null until a teacher has scored the two teacher-owned factors and the
  /// live register has both attendance and a markbook average.
  double? fourFactorAverage(List<AtRiskFactorScore> scores) {
    final byId = {for (final item in scores) item.id: item};
    const needed = AtRiskFactorIds.builtIn;
    final values = <double>[];
    for (final id in needed) {
      final score = byId[id]?.score;
      if (score == null) return null;
      values.add(score);
    }
    if (values.length != 4) return null;
    return values.reduce((a, b) => a + b) / 4;
  }

  StandingBand bandFor(List<AtRiskFactorScore> scores) =>
      StandingBandX.fromAverage(fourFactorAverage(scores));

  RiskLevel classify(List<AtRiskFactorScore> scores) {
    final band = bandFor(scores);
    switch (band) {
      case StandingBand.red:
        return RiskLevel.atRisk;
      case StandingBand.orange:
        return RiskLevel.supportWatch;
      case StandingBand.green:
        return RiskLevel.clear;
      case StandingBand.pending:
        final gradeFails =
            scores.any((s) => s.id == AtRiskFactorIds.grade && s.fails);
        final attendanceFails =
            scores.any((s) => s.id == AtRiskFactorIds.attendance && s.fails);
        if (attendanceFails) return RiskLevel.attendanceWatch;
        if (gradeFails) return RiskLevel.academicWatch;
        return RiskLevel.clear;
    }
  }

  AtRiskPolicy copyWith({
    List<AtRiskFactor>? factors,
    double? standingThreshold,
    double? atRiskFailingShare,
  }) {
    return AtRiskPolicy(
      factors: factors ?? this.factors,
      standingThreshold: standingThreshold ?? this.standingThreshold,
      atRiskFailingShare: atRiskFailingShare ?? this.atRiskFailingShare,
    );
  }

  AtRiskPolicy withFactor(AtRiskFactor next) {
    final list = [...factors];
    final index = list.indexWhere((f) => f.id == next.id);
    if (index >= 0) {
      list[index] = next;
    } else {
      list.add(next);
    }
    return copyWith(factors: list);
  }

  AtRiskPolicy withoutFactor(String id) {
    return copyWith(
      factors: factors.where((f) => f.id != id).toList(),
    );
  }

  Map<String, dynamic> toMap() => {
        'factors': factors.map((f) => f.toMap()).toList(),
        'standingThreshold': standingThreshold,
        'atRiskFailingShare': atRiskFailingShare,
      };

  factory AtRiskPolicy.fromMap(Map<String, dynamic> map) {
    final raw = (map['factors'] as List?)
            ?.whereType<Map>()
            .map((e) => AtRiskFactor.fromMap(Map<String, dynamic>.from(e)))
            .where((f) => f.id.isNotEmpty)
            .toList() ??
        const <AtRiskFactor>[];
    return AtRiskPolicy(
      factors: raw.isEmpty ? AtRiskPolicy.defaults.factors : raw,
      standingThreshold: (map['standingThreshold'] as num?)?.toDouble() ?? 75,
      atRiskFailingShare:
          (map['atRiskFailingShare'] as num?)?.toDouble() ?? 0.5,
    );
  }
}

class AtRiskFactorScore {
  const AtRiskFactorScore({
    required this.id,
    required this.label,
    required this.weight,
    required this.threshold,
    this.score,
    this.detail,
    this.overridden = false,
    this.failOverride,
  });

  final String id;
  final String label;
  final double weight;
  final double threshold;
  final double? score;
  final String? detail;
  final bool overridden;
  final bool? failOverride;

  bool get hasScore => score != null;

  bool get fails {
    if (failOverride != null) return failOverride!;
    return hasScore && score! < threshold;
  }

  Map<String, dynamic> toMap() => {
        'id': id,
        'label': label,
        'weight': weight,
        'threshold': threshold,
        if (score != null) 'score': score,
        if (detail != null) 'detail': detail,
        'overridden': overridden,
        if (failOverride != null) 'failOverride': failOverride,
      };

  factory AtRiskFactorScore.fromMap(Map<String, dynamic> map) {
    return AtRiskFactorScore(
      id: map['id'] as String? ?? '',
      label: map['label'] as String? ?? '',
      weight: (map['weight'] as num?)?.toDouble() ?? 0,
      threshold: (map['threshold'] as num?)?.toDouble() ?? 0,
      score: (map['score'] as num?)?.toDouble(),
      detail: map['detail'] as String?,
      overridden: map['overridden'] as bool? ?? false,
      failOverride: map['failOverride'] as bool?,
    );
  }
}

/// Staff evaluation overlay: notes, watch/intervention status, and optional
/// scores for factors the live registers do not yet cover.
class AtRiskAssessment {
  const AtRiskAssessment({
    required this.studentName,
    required this.className,
    this.status = AtRiskAssessmentStatus.none,
    this.notes = '',
    this.scores = const {},
    this.updatedBy,
    this.updatedAt,
  });

  final String studentName;
  final String className;
  final AtRiskAssessmentStatus status;
  final String notes;
  final Map<String, double> scores;
  final String? updatedBy;
  final DateTime? updatedAt;

  bool get hasContent =>
      status != AtRiskAssessmentStatus.none ||
      notes.trim().isNotEmpty ||
      scores.isNotEmpty;

  AtRiskAssessment copyWith({
    AtRiskAssessmentStatus? status,
    String? notes,
    Map<String, double>? scores,
    String? updatedBy,
    DateTime? updatedAt,
  }) {
    return AtRiskAssessment(
      studentName: studentName,
      className: className,
      status: status ?? this.status,
      notes: notes ?? this.notes,
      scores: scores ?? this.scores,
      updatedBy: updatedBy ?? this.updatedBy,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  Map<String, dynamic> toMap() => {
        'studentName': studentName,
        'className': className,
        'status': status.name,
        'notes': notes,
        'scores': scores,
        if (updatedBy != null) 'updatedBy': updatedBy,
        if (updatedAt != null) 'updatedAt': updatedAt!.toIso8601String(),
      };

  factory AtRiskAssessment.fromMap(Map<String, dynamic> map) {
    final rawScores = map['scores'];
    final scores = <String, double>{};
    if (rawScores is Map) {
      rawScores.forEach((key, value) {
        if (value is num) scores['$key'] = value.toDouble();
      });
    }
    return AtRiskAssessment(
      studentName: map['studentName'] as String? ?? '',
      className: map['className'] as String? ?? '',
      status: AtRiskAssessmentStatus.values.firstWhere(
        (v) => v.name == map['status'],
        orElse: () => AtRiskAssessmentStatus.none,
      ),
      notes: map['notes'] as String? ?? '',
      scores: scores,
      updatedBy: map['updatedBy'] as String?,
      updatedAt: map['updatedAt'] != null
          ? DateTime.tryParse(map['updatedAt'] as String)
          : null,
    );
  }
}

class StudentRiskProfile {
  const StudentRiskProfile({
    required this.studentName,
    required this.className,
    required this.level,
    required this.present,
    required this.late,
    required this.absent,
    required this.sessions,
    required this.absenceRate,
    required this.lateRate,
    required this.attendanceRate,
    required this.consecutiveAbsences,
    required this.patterns,
    this.studentId,
    this.gradeAverage,
    this.hasGrades = false,
    this.factorScores = const [],
    this.standing,
    this.failingWeightShare = 0,
    this.assessment,
    this.band = StandingBand.pending,
    this.incidents = const [],
  });

  final String studentName;
  final String className;
  final String? studentId;
  final RiskLevel level;
  final int present;
  final int late;
  final int absent;
  final int sessions;
  final double absenceRate;
  final double lateRate;
  final double attendanceRate;
  final int consecutiveAbsences;
  final double? gradeAverage;
  final bool hasGrades;
  final List<AbsencePattern> patterns;
  final List<AtRiskFactorScore> factorScores;
  final double? standing;
  final double failingWeightShare;
  final AtRiskAssessment? assessment;
  final StandingBand band;
  final List<BehaviourIncident> incidents;

  bool get isAtRisk => band == StandingBand.red;

  bool get isScored => band != StandingBand.pending && standing != null;

  AtRiskFactorScore? factor(String id) {
    for (final item in factorScores) {
      if (item.id == id) return item;
    }
    return null;
  }

  bool get highAbsence {
    final attendance = factor(AtRiskFactorIds.attendance);
    if (attendance != null) return attendance.fails;
    final enough =
        sessions >= AttendanceIntelligenceThresholds.minSessionsForRate;
    return (enough &&
            absenceRate >= AttendanceIntelligenceThresholds.highAbsenceRate) ||
        consecutiveAbsences >=
            AttendanceIntelligenceThresholds.consecutiveAbsenceThreshold;
  }

  bool get lowGrades {
    final grades = factor(AtRiskFactorIds.grade);
    if (grades != null) return grades.fails;
    return hasGrades &&
        (gradeAverage ?? 100) < AttendanceIntelligenceThresholds.lowGradeThreshold;
  }

  Map<String, dynamic> toMap() => {
        'studentName': studentName,
        'className': className,
        if (studentId != null) 'studentId': studentId,
        'level': level.name,
        'present': present,
        'late': late,
        'absent': absent,
        'sessions': sessions,
        'absenceRate': absenceRate,
        'lateRate': lateRate,
        'attendanceRate': attendanceRate,
        'consecutiveAbsences': consecutiveAbsences,
        if (gradeAverage != null) 'gradeAverage': gradeAverage,
        'hasGrades': hasGrades,
        'patterns': patterns.map((p) => p.toMap()).toList(),
        'factorScores': factorScores.map((s) => s.toMap()).toList(),
        if (standing != null) 'standing': standing,
        'failingWeightShare': failingWeightShare,
        if (assessment != null) 'assessment': assessment!.toMap(),
        'band': band.name,
        'incidents': incidents.map((i) => i.toMap()).toList(),
      };

  factory StudentRiskProfile.fromMap(Map<String, dynamic> map) {
    return StudentRiskProfile(
      studentName: map['studentName'] as String? ?? '',
      className: map['className'] as String? ?? '',
      studentId: map['studentId'] as String?,
      level: RiskLevel.values.firstWhere(
        (v) => v.name == map['level'],
        orElse: () => RiskLevel.clear,
      ),
      present: (map['present'] as num?)?.toInt() ?? 0,
      late: (map['late'] as num?)?.toInt() ?? 0,
      absent: (map['absent'] as num?)?.toInt() ?? 0,
      sessions: (map['sessions'] as num?)?.toInt() ?? 0,
      absenceRate: (map['absenceRate'] as num?)?.toDouble() ?? 0,
      lateRate: (map['lateRate'] as num?)?.toDouble() ?? 0,
      attendanceRate: (map['attendanceRate'] as num?)?.toDouble() ?? 0,
      consecutiveAbsences: (map['consecutiveAbsences'] as num?)?.toInt() ?? 0,
      gradeAverage: (map['gradeAverage'] as num?)?.toDouble(),
      hasGrades: map['hasGrades'] as bool? ?? false,
      patterns: (map['patterns'] as List?)
              ?.whereType<Map>()
              .map((e) => AbsencePattern.fromMap(Map<String, dynamic>.from(e)))
              .toList() ??
          const [],
      factorScores: (map['factorScores'] as List?)
              ?.whereType<Map>()
              .map(
                (e) => AtRiskFactorScore.fromMap(Map<String, dynamic>.from(e)),
              )
              .toList() ??
          const [],
      standing: (map['standing'] as num?)?.toDouble(),
      failingWeightShare: (map['failingWeightShare'] as num?)?.toDouble() ?? 0,
      assessment: map['assessment'] is Map
          ? AtRiskAssessment.fromMap(
              Map<String, dynamic>.from(map['assessment'] as Map),
            )
          : null,
      band: StandingBand.values.firstWhere(
        (v) => v.name == map['band'],
        orElse: () => StandingBand.pending,
      ),
      incidents: (map['incidents'] as List?)
              ?.whereType<Map>()
              .map(
                (e) => BehaviourIncident.fromMap(Map<String, dynamic>.from(e)),
              )
              .toList() ??
          const [],
    );
  }
}

class TeacherClassInsight {
  const TeacherClassInsight({
    required this.className,
    required this.studentCount,
    required this.attendanceRate,
    required this.absenceRate,
    required this.atRiskCount,
    required this.highAbsenceCount,
    required this.lowGradeCount,
    required this.note,
    this.gradeAverage,
    this.highAbsenceGradeAverage,
    this.othersGradeAverage,
  });

  final String className;
  final int studentCount;
  final double attendanceRate;
  final double absenceRate;
  final double? gradeAverage;
  final int atRiskCount;
  final int highAbsenceCount;
  final int lowGradeCount;
  final double? highAbsenceGradeAverage;
  final double? othersGradeAverage;
  final String note;

  Map<String, dynamic> toMap() => {
        'className': className,
        'studentCount': studentCount,
        'attendanceRate': attendanceRate,
        'absenceRate': absenceRate,
        if (gradeAverage != null) 'gradeAverage': gradeAverage,
        'atRiskCount': atRiskCount,
        'highAbsenceCount': highAbsenceCount,
        'lowGradeCount': lowGradeCount,
        if (highAbsenceGradeAverage != null)
          'highAbsenceGradeAverage': highAbsenceGradeAverage,
        if (othersGradeAverage != null) 'othersGradeAverage': othersGradeAverage,
        'note': note,
      };
}

/// Shared default cutoffs. Live scoring uses [AtRiskPolicy] so admins can
/// raise or lower each factor without a release.
abstract final class AttendanceIntelligenceThresholds {
  static const lowGradeThreshold = 75.0;
  static const standingRedBelow = 75.0;
  static const standingGreenAbove = 85.0;
  static const attendancePresentThreshold = 85.0;
  static const highAbsenceRate = 0.15;
  static const consecutiveAbsenceThreshold = 3;
  static const frequentLateRate = 0.25;
  static const minSessionsForRate = 3;
  static const weekdayClusterShare = 0.6;
  static const minAbsencesForCluster = 3;
}
