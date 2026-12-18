import 'dart:async';

import 'package:flutter/foundation.dart';

import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/models/student_portal.dart';
import 'package:mayabela/models/transfer_models.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/driver_registry_service.dart';
import 'package:mayabela/services/persistence/student_persistence_service.dart';
import 'package:mayabela/services/staff_registry_notifier.dart';
import 'package:mayabela/utils/phone_utils.dart';
import 'package:mayabela/utils/short_registry_id.dart';
import 'package:mayabela/utils/student_id_utils.dart';

/// How the student is enrolled for fees: paying regularly or on scholarship.
enum StudentFundingType {
  regular,
  scholarship,
}

extension StudentFundingTypeX on StudentFundingType {
  String get label => switch (this) {
        StudentFundingType.regular => 'Regular student',
        StudentFundingType.scholarship => 'Scholarship student',
      };

  bool get isScholarship => this == StudentFundingType.scholarship;

  static StudentFundingType parse(Object? raw) {
    if (raw is bool) {
      return raw ? StudentFundingType.scholarship : StudentFundingType.regular;
    }
    final key = (raw?.toString() ?? '').trim().toLowerCase();
    if (key == 'scholarship' ||
        key == 'scholar' ||
        key == 'scholarship_student' ||
        key == 'scholarshipstudent') {
      return StudentFundingType.scholarship;
    }
    return StudentFundingType.regular;
  }
}

class AdminStudentRecord {
  AdminStudentRecord({
    required this.studentId,
    required this.fullName,
    required this.grade,
    required this.className,
    required this.schoolId,
    this.campus = 'Main Campus',
    required this.dateOfBirth,
    this.gender,
    this.emergencyContact,
    this.transportEnabled = false,
    this.transportId,
    this.isActive = true,
    this.lifecycleStatus = StudentLifecycleStatus.active,
    this.photoPath,
    this.fatherName,
    this.fatherPhone,
    this.motherName,
    this.motherPhone,
    this.guardianName,
    this.guardianPhone,
    this.emergencyPhone1,
    this.emergencyContact1Name,
    this.emergencyPhone2,
    this.emergencyContact2Name,
    this.homeroomTeacherId,
    this.academicYear,
    this.house,
    this.fundingType = StudentFundingType.regular,
    this.hasMedicalCondition = false,
    this.medicalConditionDetails,
    this.otherMedicalInfo,
    this.loginUsername,
    this.initialPassword,
    this.mustChangePassword = false,
    this.portalAccountStatus = StudentAccountStatus.inactive,
    this.portalAccountCreatedAt,
    this.portalAccountCreatedBy,
    this.firstLoginCompleted = false,
  });

  final String studentId;
  final String fullName;
  final String grade;
  final String className;
  final String schoolId;
  final String campus;
  final DateTime dateOfBirth;
  final String? gender;
  final String? emergencyContact;
  final bool transportEnabled;
  final String? transportId;
  final bool isActive;

  /// Enrollment lifecycle (active / transferred / left / graduated).
  /// Kept in sync with [isActive] so legacy filters keep working.
  final StudentLifecycleStatus lifecycleStatus;
  final String? photoPath;
  final String? fatherName;
  final String? fatherPhone;
  final String? motherName;
  final String? motherPhone;
  final String? guardianName;
  final String? guardianPhone;
  final String? emergencyPhone1;
  final String? emergencyContact1Name;
  final String? emergencyPhone2;
  final String? emergencyContact2Name;
  final String? homeroomTeacherId;
  final String? academicYear;
  /// Optional house / Gojo colour group. Not a second campus or class.
  final String? house;

  /// Regular (fee-paying) or scholarship. Existing records default to regular.
  final StudentFundingType fundingType;
  final bool hasMedicalCondition;
  final String? medicalConditionDetails;
  final String? otherMedicalInfo;
  final String? loginUsername;
  final String? initialPassword;
  final bool mustChangePassword;
  final StudentAccountStatus portalAccountStatus;
  final DateTime? portalAccountCreatedAt;
  final String? portalAccountCreatedBy;
  final bool firstLoginCompleted;

  String? get primaryContactPhone {
    for (final phone in [
      fatherPhone,
      motherPhone,
      guardianPhone,
      emergencyPhone1,
      emergencyPhone2,
    ]) {
      if (phone != null && phone.trim().isNotEmpty) return phone.trim();
    }
    return emergencyContact?.trim();
  }

  String? get primaryParentName {
    for (final name in [fatherName, motherName, guardianName]) {
      if (name != null && name.trim().isNotEmpty) return name.trim();
    }
    return null;
  }

  String? phoneForRelationship(ParentRelationship relationship) {
    final phone = switch (relationship) {
      ParentRelationship.father => fatherPhone,
      ParentRelationship.mother => motherPhone,
      ParentRelationship.guardian => guardianPhone,
    };
    return PhoneUtils.normalizeStoredPhone(phone);
  }

  String? nameForRelationship(ParentRelationship relationship) {
    final name = switch (relationship) {
      ParentRelationship.father => fatherName,
      ParentRelationship.mother => motherName,
      ParentRelationship.guardian => guardianName,
    };
    final trimmed = name?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }

  bool hasParentContactPhone(String phone) {
    final key = PhoneUtils.loginKey(phone);
    for (final contact in [fatherPhone, motherPhone, guardianPhone]) {
      if (contact != null && PhoneUtils.loginKey(contact) == key) {
        return true;
      }
    }
    return false;
  }

  List<String> get allContactPhones {
    final phones = <String>[];
    for (final phone in [
      fatherPhone,
      motherPhone,
      guardianPhone,
      emergencyPhone1,
      emergencyPhone2,
    ]) {
      if (phone == null) continue;
      final trimmed = phone.trim();
      if (trimmed.isEmpty) continue;
      if (!phones.contains(trimmed)) phones.add(trimmed);
    }
    return phones;
  }

  AdminStudentRecord copyWith({
    String? fullName,
    String? photoPath,
    String? className,
    String? grade,
    DateTime? dateOfBirth,
    String? homeroomTeacherId,
    String? academicYear,
    String? house,
    StudentFundingType? fundingType,
    String? campus,
    String? gender,
    String? fatherName,
    String? fatherPhone,
    String? motherName,
    String? motherPhone,
    String? guardianName,
    String? guardianPhone,
    String? emergencyPhone1,
    String? emergencyContact1Name,
    String? emergencyPhone2,
    String? emergencyContact2Name,
    bool? transportEnabled,
    String? transportId,
    bool? isActive,
    StudentLifecycleStatus? lifecycleStatus,
    bool clearTransportId = false,
    bool? hasMedicalCondition,
    String? medicalConditionDetails,
    String? otherMedicalInfo,
    String? loginUsername,
    String? initialPassword,
    bool? mustChangePassword,
    StudentAccountStatus? portalAccountStatus,
    DateTime? portalAccountCreatedAt,
    String? portalAccountCreatedBy,
    bool? firstLoginCompleted,
  }) {
    return AdminStudentRecord(
      studentId: studentId,
      fullName: fullName ?? this.fullName,
      grade: grade ?? this.grade,
      className: className ?? this.className,
      schoolId: schoolId,
      campus: campus ?? this.campus,
      dateOfBirth: dateOfBirth ?? this.dateOfBirth,
      gender: gender ?? this.gender,
      emergencyContact: emergencyContact,
      transportEnabled: transportEnabled ?? this.transportEnabled,
      transportId: clearTransportId ? null : (transportId ?? this.transportId),
      isActive: isActive ?? this.isActive,
      lifecycleStatus: lifecycleStatus ?? this.lifecycleStatus,
      photoPath: photoPath ?? this.photoPath,
      fatherName: fatherName ?? this.fatherName,
      fatherPhone: fatherPhone ?? this.fatherPhone,
      motherName: motherName ?? this.motherName,
      motherPhone: motherPhone ?? this.motherPhone,
      guardianName: guardianName ?? this.guardianName,
      guardianPhone: guardianPhone ?? this.guardianPhone,
      emergencyPhone1: emergencyPhone1 ?? this.emergencyPhone1,
      emergencyContact1Name: emergencyContact1Name ?? this.emergencyContact1Name,
      emergencyPhone2: emergencyPhone2 ?? this.emergencyPhone2,
      emergencyContact2Name: emergencyContact2Name ?? this.emergencyContact2Name,
      homeroomTeacherId: homeroomTeacherId ?? this.homeroomTeacherId,
      academicYear: academicYear ?? this.academicYear,
      house: house ?? this.house,
      fundingType: fundingType ?? this.fundingType,
      hasMedicalCondition: hasMedicalCondition ?? this.hasMedicalCondition,
      medicalConditionDetails:
          medicalConditionDetails ?? this.medicalConditionDetails,
      otherMedicalInfo: otherMedicalInfo ?? this.otherMedicalInfo,
      loginUsername: loginUsername ?? this.loginUsername,
      initialPassword: initialPassword ?? this.initialPassword,
      mustChangePassword: mustChangePassword ?? this.mustChangePassword,
      portalAccountStatus: portalAccountStatus ?? this.portalAccountStatus,
      portalAccountCreatedAt:
          portalAccountCreatedAt ?? this.portalAccountCreatedAt,
      portalAccountCreatedBy:
          portalAccountCreatedBy ?? this.portalAccountCreatedBy,
      firstLoginCompleted: firstLoginCompleted ?? this.firstLoginCompleted,
    );
  }

  Map<String, dynamic> toMap() => {
        'studentId': studentId,
        'fullName': fullName,
        'grade': grade,
        'className': className,
        'schoolId': schoolId,
        'campus': campus,
        'dateOfBirth': dateOfBirth.toIso8601String(),
        if (gender != null) 'gender': gender,
        if (emergencyContact != null) 'emergencyContact': emergencyContact,
        'transportEnabled': transportEnabled,
        if (transportId != null) 'transportId': transportId,
        'isActive': isActive,
        'lifecycleStatus': lifecycleStatus.name,
        if (photoPath != null) 'photoPath': photoPath,
        if (fatherName != null) 'fatherName': fatherName,
        if (fatherPhone != null) 'fatherPhone': fatherPhone,
        if (motherName != null) 'motherName': motherName,
        if (motherPhone != null) 'motherPhone': motherPhone,
        if (guardianName != null) 'guardianName': guardianName,
        if (guardianPhone != null) 'guardianPhone': guardianPhone,
        if (emergencyPhone1 != null) 'emergencyPhone1': emergencyPhone1,
        if (emergencyContact1Name != null)
          'emergencyContact1Name': emergencyContact1Name,
        if (emergencyPhone2 != null) 'emergencyPhone2': emergencyPhone2,
        if (emergencyContact2Name != null)
          'emergencyContact2Name': emergencyContact2Name,
        if (homeroomTeacherId != null) 'homeroomTeacherId': homeroomTeacherId,
        if (academicYear != null) 'academicYear': academicYear,
        if (house != null) 'house': house,
        'fundingType': fundingType.name,
        'hasMedicalCondition': hasMedicalCondition,
        if (medicalConditionDetails != null)
          'medicalConditionDetails': medicalConditionDetails,
        if (otherMedicalInfo != null) 'otherMedicalInfo': otherMedicalInfo,
        if (loginUsername != null) 'loginUsername': loginUsername,
        if (initialPassword != null) 'initialPassword': initialPassword,
        'mustChangePassword': mustChangePassword,
        'portalAccountStatus': portalAccountStatus.name,
        if (portalAccountCreatedAt != null)
          'portalAccountCreatedAt': portalAccountCreatedAt!.toIso8601String(),
        if (portalAccountCreatedBy != null)
          'portalAccountCreatedBy': portalAccountCreatedBy,
        'firstLoginCompleted': firstLoginCompleted,
      };

  factory AdminStudentRecord.fromMap(Map<String, dynamic> map) {
    return AdminStudentRecord(
      studentId: (map['studentId'] as String).trim().toUpperCase(),
      fullName: map['fullName'] as String,
      grade: map['grade'] as String,
      className: map['className'] as String,
      schoolId: (map['schoolId'] as String).trim().toUpperCase(),
      campus: map['campus'] as String? ?? 'Main Campus',
      dateOfBirth: DateTime.parse(map['dateOfBirth'] as String),
      gender: map['gender'] as String?,
      emergencyContact: map['emergencyContact'] as String?,
      transportEnabled: map['transportEnabled'] as bool? ?? false,
      transportId: map['transportId'] as String?,
      lifecycleStatus: StudentLifecycleStatusX.parse(
        map['lifecycleStatus'] as String?,
        isActiveFallback: map['isActive'] as bool?,
      ),
      isActive: StudentLifecycleStatusX.parse(
        map['lifecycleStatus'] as String?,
        isActiveFallback: map['isActive'] as bool?,
      ).countsAsEnrolled,
      photoPath: map['photoPath'] as String?,
      fatherName: map['fatherName'] as String?,
      fatherPhone: map['fatherPhone'] as String?,
      motherName: map['motherName'] as String?,
      motherPhone: map['motherPhone'] as String?,
      guardianName: map['guardianName'] as String?,
      guardianPhone: map['guardianPhone'] as String?,
      emergencyPhone1: map['emergencyPhone1'] as String?,
      emergencyContact1Name: map['emergencyContact1Name'] as String?,
      emergencyPhone2: map['emergencyPhone2'] as String?,
      emergencyContact2Name: map['emergencyContact2Name'] as String?,
      homeroomTeacherId: map['homeroomTeacherId'] as String?,
      academicYear: map['academicYear'] as String?,
      house: map['house'] as String?,
      fundingType: StudentFundingTypeX.parse(
        map['fundingType'] ?? map['studentType'] ?? map['isScholarship'],
      ),
      hasMedicalCondition: map['hasMedicalCondition'] as bool? ?? false,
      medicalConditionDetails: map['medicalConditionDetails'] as String?,
      otherMedicalInfo: map['otherMedicalInfo'] as String?,
      loginUsername: map['loginUsername'] as String?,
      initialPassword: map['initialPassword'] as String?,
      mustChangePassword: map['mustChangePassword'] as bool? ?? false,
      portalAccountStatus: StudentAccountStatus.parse(
        map['portalAccountStatus'] as String?,
      ),
      portalAccountCreatedAt: map['portalAccountCreatedAt'] != null
          ? DateTime.tryParse(map['portalAccountCreatedAt'] as String)
          : null,
      portalAccountCreatedBy: map['portalAccountCreatedBy'] as String?,
      firstLoginCompleted: map['firstLoginCompleted'] as bool? ?? false,
    );
  }
}

class StudentRegistryService {
  StudentRegistryService._();
  static final instance = StudentRegistryService._();

  int _nextId = 1006;

  final List<AdminStudentRecord> _students = kDebugMode ? [
    AdminStudentRecord(
      studentId: 'STU-1001',
      fullName: 'Sara Bekele',
      grade: 'Grade 4',
      className: 'Grade 4A',
      schoolId: 'TB-001',
      dateOfBirth: DateTime(2016, 3, 15),
      gender: 'Female',
      emergencyContact: '0911000002',
      fatherName: 'Bekele Tadesse',
      fatherPhone: '0911000002',
      motherName: 'Almaz Bekele',
      motherPhone: '0911000099',
      homeroomTeacherId: 'TCH-1001',
      transportEnabled: true,
      transportId: 'BUS-1001',
      loginUsername: 'student',
      portalAccountStatus: StudentAccountStatus.active,
      firstLoginCompleted: true,
    ),
    AdminStudentRecord(
      studentId: 'STU-1002',
      fullName: 'Kidus Bekele',
      grade: 'Grade 2',
      className: 'Grade 2C',
      schoolId: 'TB-001',
      dateOfBirth: DateTime(2018, 7, 22),
      gender: 'Male',
      emergencyContact: '0911000002',
      fatherName: 'Bekele Tadesse',
      fatherPhone: '0911000002',
      motherName: 'Almaz Bekele',
      homeroomTeacherId: 'TCH-1002',
    ),
    AdminStudentRecord(
      studentId: 'STU-1003',
      fullName: 'Daniel Tesfaye',
      grade: 'Grade 4',
      className: 'Grade 4A',
      schoolId: 'TB-001',
      dateOfBirth: DateTime(2016, 1, 8),
      gender: 'Male',
      emergencyContact: '0911555666',
      fatherName: 'Tesfaye Alemu',
      fatherPhone: '0911555666',
      homeroomTeacherId: 'TCH-1001',
    ),
    AdminStudentRecord(
      studentId: 'STU-1004',
      fullName: 'Hanna Girma',
      grade: 'Grade 4',
      className: 'Grade 4A',
      schoolId: 'TB-001',
      dateOfBirth: DateTime(2016, 11, 30),
      gender: 'Female',
      emergencyContact: '0911666777',
      motherName: 'Girma Worku',
      motherPhone: '0911666777',
      homeroomTeacherId: 'TCH-1001',
    ),
    AdminStudentRecord(
      studentId: 'STU-1005',
      fullName: 'Liya Solomon',
      grade: 'Grade 5',
      className: 'Grade 5B',
      schoolId: 'TB-001',
      dateOfBirth: DateTime(2015, 5, 12),
      gender: 'Female',
      emergencyContact: '0911777888',
      guardianName: 'Solomon Hailu',
      guardianPhone: '0911777888',
      homeroomTeacherId: 'TCH-1004',
    ),
  ] : [];

  /// Built-in sample people. Release builds do not keep them.
  static bool isBuiltInDemoStudent(AdminStudentRecord student) {
    final id = student.studentId.trim().toUpperCase();
    const names = {
      'STU-1001': 'sara bekele',
      'STU-1002': 'kidus bekele',
      'STU-1003': 'daniel tesfaye',
      'STU-1004': 'hanna girma',
      'STU-1005': 'liya solomon',
    };
    final expected = names[id];
    if (expected == null) return false;
    final school = student.schoolId.trim().toUpperCase();
    if (school.isEmpty || school == 'TB-001') return true;
    return student.fullName.trim().toLowerCase() == expected;
  }

  /// Kindergarten / nursery labels that are not `Grade N`.
  /// Longest compact forms are matched first so `LKG` wins over `KG`.
  static const namedGradeNames = [
    'Pre-KG',
    'Pre KG',
    'PreKG',
    'Nursery',
    'PKG',
    'LKG',
    'UKG',
    'KG',
  ];

  static final _spaceOrDash = RegExp(r'[\s_\-]+');

  static String _compactGradeToken(String value) =>
      value.trim().replaceAll(_spaceOrDash, '');

  static List<String> get _namedGradesLongestFirst {
    final names = [...namedGradeNames];
    names.sort(
      (a, b) =>
          _compactGradeToken(b).length.compareTo(_compactGradeToken(a).length),
    );
    return names;
  }

  /// True for PreKG / PKG / LKG / UKG and the same labels with dashes/spaces.
  static bool isNamedGradeName(String grade) {
    final compact = _compactGradeToken(grade).toLowerCase();
    if (compact.isEmpty) return false;
    for (final name in namedGradeNames) {
      if (_compactGradeToken(name).toLowerCase() == compact) return true;
    }
    return false;
  }

  static bool gradesMatch(String a, String b) {
    final left = a.trim();
    final right = b.trim();
    if (left.isEmpty || right.isEmpty) return false;
    if (left.toLowerCase() == right.toLowerCase()) return true;
    return _compactGradeToken(left).toLowerCase() ==
        _compactGradeToken(right).toLowerCase();
  }

  /// Builds roster class name from grade + section, e.g. Grade 4 + A → Grade 4A.
  /// Named KG grades keep a space (`LKG` + `A` → `LKG A`) so the section
  /// survives reload; compact `LKGA` from older saves still parses.
  static String buildClassName(String grade, String section) {
    final g = grade.trim();
    final sec = section.trim();
    if (g.isEmpty) return sec;
    if (sec.isEmpty) return g;
    if (RegExp(r'^[A-Za-z0-9]{1,3}$').hasMatch(sec) && !sec.contains(' ')) {
      if (isNamedGradeName(g)) return '$g $sec';
      return '$g$sec';
    }
    return '$g $sec';
  }

  /// Splits a roster class name into grade + section when possible.
  static ({String grade, String section})? parseClassNameParts(String className) {
    final trimmed = className.trim();
    if (trimmed.isEmpty) return null;
    final normalized = trimmed.replaceAll(RegExp(r'\s+'), ' ');

    final compact = RegExp(
      r'^(Grade\s*\d+)([A-Za-z0-9]{1,3})$',
      caseSensitive: false,
    ).firstMatch(normalized);
    if (compact != null) {
      return (
        grade: compact.group(1)!.trim(),
        section: compact.group(2)!.trim(),
      );
    }

    final spaced = RegExp(r'^(Grade\s*\d+)\s+(.+)$', caseSensitive: false)
        .firstMatch(normalized);
    if (spaced != null) {
      return (
        grade: spaced.group(1)!.trim(),
        section: spaced.group(2)!.trim(),
      );
    }

    final namedSpaced = _splitNamedGradeSpaced(normalized);
    if (namedSpaced != null) return namedSpaced;

    final namedCompact = _splitNamedGradeCompact(trimmed);
    if (namedCompact != null) return namedCompact;

    final parts = normalized.split(' ');
    if (parts.length >= 2) {
      return (
        grade: parts.sublist(0, parts.length - 1).join(' '),
        section: parts.last,
      );
    }

    return (grade: trimmed, section: '');
  }

  static ({String grade, String section})? _splitNamedGradeSpaced(
    String normalized,
  ) {
    for (final name in _namedGradesLongestFirst) {
      final match = RegExp(
        '^(${RegExp.escape(name)})\\s+(.+)\$',
        caseSensitive: false,
      ).firstMatch(normalized);
      if (match != null) {
        return (
          grade: match.group(1)!.trim(),
          section: match.group(2)!.trim(),
        );
      }
    }
    return null;
  }

  static ({String grade, String section})? _splitNamedGradeCompact(String raw) {
    final compactInput = _compactGradeToken(raw);
    if (compactInput.isEmpty) return null;
    final lower = compactInput.toLowerCase();
    for (final name in _namedGradesLongestFirst) {
      final token = _compactGradeToken(name);
      if (token.isEmpty) continue;
      final tokenLower = token.toLowerCase();
      if (lower == tokenLower) {
        return (grade: token, section: '');
      }
      if (lower.startsWith(tokenLower) && compactInput.length > token.length) {
        final rest = compactInput.substring(token.length);
        if (RegExp(r'^[A-Za-z0-9]{1,4}$').hasMatch(rest)) {
          return (grade: token, section: rest);
        }
      }
    }
    return null;
  }

  static String canonicalClassName(String className) {
    final parts = parseClassNameParts(className);
    if (parts != null) {
      return buildClassName(parts.grade, parts.section);
    }
    return className.trim().replaceAll(RegExp(r'\s+'), ' ');
  }

  /// Compact `"5B"` and roster `"Grade 5B"` must hit the same cloud rows.
  static const int maxClassNameQueryValues = 10;

  /// Distinct spellings of one class for `whereIn` / local alias matching.
  static List<String> classNameQueryValues(String className) {
    final raw = className.trim();
    if (raw.isEmpty) return const [];
    final seen = <String>{};

    void add(String value) {
      final t = value.trim().replaceAll(RegExp(r'\s+'), ' ');
      if (t.isNotEmpty) seen.add(t);
    }

    add(raw);
    add(canonicalClassName(raw));

    final parts = parseClassNameParts(raw);
    if (parts != null && parts.section.isNotEmpty) {
      add(buildClassName(parts.grade, parts.section));
      add('${parts.grade} ${parts.section}');
      if (isNamedGradeName(parts.grade)) {
        add('${_compactGradeToken(parts.grade)}${parts.section}');
      }
      final digits = RegExp(r'(\d+)').firstMatch(parts.grade)?.group(1);
      if (digits != null) {
        add('$digits${parts.section}');
        add('$digits ${parts.section}');
        add('Grade $digits${parts.section}');
        add('Grade $digits ${parts.section}');
      }
    }

    final compact = RegExp(r'^(\d+)\s*([A-Za-z]{1,3})$').firstMatch(raw);
    if (compact != null) {
      final n = compact.group(1)!;
      final s = compact.group(2)!;
      add('$n$s');
      add('$n $s');
      add(buildClassName('Grade $n', s));
      add('Grade $n $s');
    }

    final gradeForm = RegExp(
      r'^Grade\s+(\d+)\s*([A-Za-z]{1,3})?$',
      caseSensitive: false,
    ).firstMatch(canonicalClassName(raw).replaceAll(RegExp(r'\s+'), ' '));
    if (gradeForm != null) {
      final n = gradeForm.group(1)!;
      final s = gradeForm.group(2);
      if (s != null && s.isNotEmpty) {
        add('$n$s');
        add('Grade $n$s');
        add('Grade $n $s');
      }
    }

    return seen.take(maxClassNameQueryValues).toList();
  }

  /// Expands several class names, keeping originals first, capped for `whereIn`.
  static List<String> expandClassNameQueryValues(
    Iterable<String> classNames, {
    int cap = maxClassNameQueryValues,
  }) {
    final seen = <String>{};
    final originals = <String>[];
    for (final name in classNames) {
      final t = name.trim();
      if (t.isEmpty) continue;
      originals.add(t);
      if (seen.add(t) && seen.length >= cap) return seen.toList();
    }
    for (final name in originals) {
      for (final alias in classNameQueryValues(name)) {
        if (seen.add(alias) && seen.length >= cap) return seen.toList();
      }
    }
    return seen.toList();
  }

  /// Section letter when [className] belongs to [grade]; otherwise null.
  static String? sectionLabelForGrade(String className, String grade) {
    final g = grade.trim();
    if (g.isEmpty) return null;
    final parts = parseClassNameParts(className);
    if (parts != null) {
      if (gradesMatch(parts.grade, g)) {
        final section = parts.section.trim();
        return section.isEmpty ? null : section;
      }
      // Parsed as a different grade — do not treat Grade 10A as Grade 1.
      return null;
    }
    final raw = className.trim();
    if (raw.toLowerCase().startsWith(g.toLowerCase()) &&
        raw.length > g.length) {
      final rest = raw.substring(g.length).trim();
      return rest.isEmpty ? null : rest;
    }
    return null;
  }

  static bool classNamesMatch(String a, String b) {
    final left = a.trim();
    final right = b.trim();
    if (left.isEmpty || right.isEmpty) return false;
    if (left.toLowerCase() == right.toLowerCase()) return true;
    if (canonicalClassName(left).toLowerCase() ==
        canonicalClassName(right).toLowerCase()) {
      return true;
    }
    final aliasesA =
        classNameQueryValues(left).map((e) => e.toLowerCase()).toSet();
    final aliasesB =
        classNameQueryValues(right).map((e) => e.toLowerCase()).toSet();
    return aliasesA.intersection(aliasesB).isNotEmpty;
  }

  AdminStudentRecord? lookupById(String studentId, {String? schoolId}) {
    return _lookupById(studentId, schoolId: schoolId, activeOnly: true);
  }

  AdminStudentRecord? lookupAnyById(String studentId, {String? schoolId}) {
    return _lookupById(studentId, schoolId: schoolId, activeOnly: false);
  }

  AdminStudentRecord? _lookupById(
    String studentId, {
    String? schoolId,
    required bool activeOnly,
  }) {
    final id = studentId.trim().toUpperCase();
    final matches = _students
        .where(
          (s) =>
              studentIdsMatch(s.studentId, id) && (!activeOnly || s.isActive),
        )
        .toList();
    if (matches.isEmpty) return null;
    final sid = AuthService.scopedSchoolId(schoolId);
    if (sid != null) {
      for (final student in matches) {
        if (student.schoolId.toUpperCase() == sid) return student;
      }
      return null;
    }
    return matches.length == 1 ? matches.first : null;
  }

  AdminStudentRecord? lookupByLoginUsername(
    String username, {
    String? schoolId,
  }) {
    final key = username.trim().toLowerCase();
    if (key.isEmpty) return null;
    final matches = _students
        .where((s) => (s.loginUsername?.trim().toLowerCase() ?? '') == key)
        .toList();
    if (matches.isEmpty) return null;
    final sid = AuthService.scopedSchoolId(schoolId);
    if (sid != null) {
      for (final student in matches) {
        if (student.schoolId.toUpperCase() == sid) return student;
      }
      return null;
    }
    return matches.length == 1 ? matches.first : null;
  }

  /// Sara Bekele portal row for the public student demo. In-memory only.
  void ensureLocalDemoStudent() {
    if (!kDebugMode) return;
    const id = 'STU-1001';
    final existing = lookupAnyById(id);
    if (existing != null) {
      final idx = _students.indexWhere((s) => s.studentId == id);
      if (idx < 0) return;
      _students[idx] = existing.copyWith(
        loginUsername: existing.loginUsername ?? 'demo.student',
        portalAccountStatus: StudentAccountStatus.active,
        firstLoginCompleted: true,
        isActive: true,
        lifecycleStatus: StudentLifecycleStatus.active,
      );
      return;
    }
    _students.insert(
      0,
      AdminStudentRecord(
        studentId: id,
        fullName: 'Sara Bekele',
        grade: 'Grade 4',
        className: 'Grade 4A',
        schoolId: 'TB-001',
        dateOfBirth: DateTime(2016, 3, 15),
        gender: 'Female',
        emergencyContact: '0911000002',
        fatherName: 'Bekele Tadesse',
        fatherPhone: '0911000002',
        motherName: 'Almaz Bekele',
        motherPhone: '0911000099',
        homeroomTeacherId: 'TCH-1001',
        transportEnabled: true,
        transportId: 'BUS-1001',
        loginUsername: 'demo.student',
        portalAccountStatus: StudentAccountStatus.active,
        firstLoginCompleted: true,
      ),
    );
  }

  void replaceStudent(AdminStudentRecord updated) => updateStudent(updated);

  AdminStudentRecord? lookupByName(String fullName, {String? schoolId}) {
    return _lookupByName(fullName, schoolId: schoolId, activeOnly: true);
  }

  AdminStudentRecord? lookupAnyByName(String fullName, {String? schoolId}) {
    return _lookupByName(fullName, schoolId: schoolId, activeOnly: false);
  }

  AdminStudentRecord? _lookupByName(
    String fullName, {
    String? schoolId,
    required bool activeOnly,
  }) {
    final name = fullName.trim().toLowerCase();
    if (name.isEmpty) return null;
    final sid = AuthService.scopedSchoolId(schoolId);
    final matches = _students.where((s) {
      if (activeOnly && !s.isActive) return false;
      if (s.fullName.trim().toLowerCase() != name) return false;
      if (sid == null) return true;
      return s.schoolId.toUpperCase() == sid;
    }).toList();
    if (sid == null && matches.length != 1) return null;
    return matches.isEmpty ? null : matches.first;
  }

  /// Resolve a saved student for photo display by STU-id, slug, or name.
  AdminStudentRecord? resolveForPhoto({
    String? studentId,
    String? name,
    String? schoolId,
  }) {
    if (studentId != null && studentId.trim().isNotEmpty) {
      final byId = lookupAnyById(studentId, schoolId: schoolId);
      if (byId != null) return byId;
    }
    if (name != null && name.trim().isNotEmpty) {
      final byName = lookupAnyByName(name, schoolId: schoolId);
      if (byName != null) return byName;
    }
    if (studentId != null && studentId.trim().isNotEmpty) {
      final slug = studentId.trim().toLowerCase();
      final sid = AuthService.scopedSchoolId(schoolId);
      for (final student in _students) {
        if (sid != null && student.schoolId.toUpperCase() != sid) continue;
        final generated = student.fullName
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
            .replaceAll(RegExp(r'^-|-$'), '');
        if (generated == slug) return student;
      }
    }
    return null;
  }

  bool verifyStudent({
    required String schoolId,
    required String studentId,
    required DateTime dateOfBirth,
  }) {
    final student = lookupById(studentId, schoolId: schoolId);
    if (student == null) return false;
    if (student.schoolId.toUpperCase() != schoolId.trim().toUpperCase()) {
      return false;
    }
    return _sameDay(student.dateOfBirth, dateOfBirth);
  }

  /// Cache a cloud-verified child so signup/link works on a fresh phone.
  void rememberVerifiedStudent(AdminStudentRecord record) {
    if (record.studentId.trim().isEmpty || record.schoolId.trim().isEmpty) {
      return;
    }
    applyPersistedStudents([record]);
  }

  bool _sameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  List<AdminStudentRecord> getAllStudents() =>
      List.unmodifiable(_students.where((s) => s.isActive));

  /// Distinct class names with enrolled students, scoped to [schoolId]
  /// when it is set.
  List<String> classNamesForSchool(String? schoolId) {
    final sid = AuthService.scopedSchoolId(schoolId);
    final students = sid == null ? const <AdminStudentRecord>[] : studentsForSchool(sid);
    final names = <String>[];
    for (final student in students) {
      final className = student.className.trim();
      if (className.isEmpty) continue;
      if (names.any((existing) => classNamesMatch(existing, className))) {
        continue;
      }
      names.add(className);
    }
    names.sort();
    return names;
  }

  List<AdminStudentRecord> registrySnapshot() =>
      List.unmodifiable(_students);

  int get nextStudentIdCounter => _nextId;

  /// Short sequential id (`STU-0001` … `STU-9999`).
  ///
  /// The next number is the highest existing 4-digit STU id in the
  /// cloud-merged registry + 1. Timestamp leftovers are ignored.
  String _allocateStudentId() {
    final id = ShortRegistryId.allocate(
      prefix: 'STU',
      existingIds: _students.map((s) => s.studentId),
      isTaken: _studentIdTakenAnywhere,
      persistedNext: _nextId,
    );
    _nextId = (ShortRegistryId.parseNumber(id) ?? 0) + 1;
    return id;
  }

  /// Merge saved students over in-memory seed (new students, edits, deactivations).
  void applyPersistedStudents(
    List<AdminStudentRecord> students, {
    int? nextId,
    bool replace = false,
  }) {
    final incoming = kDebugMode
        ? students
        : students.where((s) => !isBuiltInDemoStudent(s)).toList();
    if (replace) {
      _students
        ..clear()
        ..addAll(incoming);
    } else {
      for (final record in incoming) {
        final idx = _indexOfPersistedStudent(record);
        if (idx >= 0) {
          final previous = _students[idx];
          final incomingPass = record.initialPassword?.trim() ?? '';
          final previousPass = previous.initialPassword?.trim() ?? '';
          _students[idx] = incomingPass.isEmpty && previousPass.isNotEmpty
              ? record.copyWith(initialPassword: previous.initialPassword)
              : record;
        } else {
          _students.add(record);
        }
      }
    }
    final clamped = ShortRegistryId.clampCounter(nextId, fallback: _nextId);
    if (clamped > _nextId) {
      _nextId = clamped;
    }
    StaffRegistryNotifier.instance.notifyChanged();
  }

  /// Students the signed-in school may see. Empty when no school is in session.
  List<AdminStudentRecord> visibleStudents({
    String? schoolId,
    bool includeInactive = false,
  }) {
    final sid = AuthService.scopedSchoolId(schoolId);
    if (sid == null) return const [];
    if (includeInactive) {
      return _students
          .where((s) => s.schoolId.toUpperCase() == sid)
          .toList();
    }
    return studentsForSchool(sid);
  }

  List<AdminStudentRecord> studentsForSchool(String schoolId) {
    final id = schoolId.trim().toUpperCase();
    return _students
        .where((s) => s.isActive && s.schoolId.toUpperCase() == id)
        .toList();
  }

  List<AdminStudentRecord> inactiveStudentsForSchool(String schoolId) {
    final id = schoolId.trim().toUpperCase();
    return _students
        .where((s) => !s.isActive && s.schoolId.toUpperCase() == id)
        .toList();
  }

  int billableCountForSchool(String? schoolId) {
    if (schoolId == null || schoolId.trim().isEmpty) return 0;
    return studentsForSchool(schoolId).length;
  }

  List<AdminStudentRecord> studentsForClass(
    String className, {
    String? schoolId,
  }) {
    final normalizedClass = className.trim();
    final sid = AuthService.scopedSchoolId(schoolId);
    if (sid == null) return const [];
    return _students.where((student) {
      if (!student.isActive ||
          !classNamesMatch(student.className, normalizedClass)) {
        return false;
      }
      return student.schoolId.toUpperCase() == sid;
    }).toList();
  }

  List<AdminStudentRecord> studentsForHomeroomTeacher(
    String teacherId, {
    String? schoolId,
  }) {
    final id = teacherId.trim().toUpperCase();
    final sid = AuthService.scopedSchoolId(schoolId);
    return _students
        .where((s) {
          if (!s.isActive || s.homeroomTeacherId?.toUpperCase() != id) {
            return false;
          }
          if (sid == null) return false;
          return s.schoolId.toUpperCase() == sid;
        })
        .toList();
  }

  void updatePhoto(String studentId, String photoPath, {bool persist = true}) {
    final existing = lookupAnyById(studentId) ?? lookupById(studentId);
    if (existing == null) return;
    if (existing.photoPath == photoPath) return;
    final idx = _indexOfPersistedStudent(existing);
    if (idx >= 0) _students[idx] = existing.copyWith(photoPath: photoPath);
    StaffRegistryNotifier.instance.notifyChanged();
    if (persist) _persistRegistry(syncStudentId: existing.studentId);
  }

  void updateStudentPlacement({
    required String studentId,
    required String grade,
    required String className,
    String? homeroomTeacherId,
  }) {
    final existing = lookupById(studentId);
    if (existing == null) return;
    final idx = _indexOfPersistedStudent(existing);
    if (idx >= 0) {
      _students[idx] = existing.copyWith(
        grade: grade,
        className: className,
        homeroomTeacherId: homeroomTeacherId ?? existing.homeroomTeacherId,
      );
    }
    _persistRegistry(syncStudentId: studentId);
  }

  void updateStudent(AdminStudentRecord updated) {
    final idx = _indexOfPersistedStudent(updated);
    if (idx >= 0) {
      _students[idx] = updated;
      _persistRegistry(syncStudentId: updated.studentId);
    }
  }

  void _persistRegistry({String? syncStudentId}) {
    unawaited(
      StudentPersistenceService.instance.saveRegistryFromService(
        syncStudentId: syncStudentId,
      ),
    );
  }

  bool deactivateStudent(String studentId) {
    return setLifecycleStatus(studentId, StudentLifecycleStatus.left);
  }

  /// Updates enrollment lifecycle and keeps [isActive] in sync.
  bool setLifecycleStatus(String studentId, StudentLifecycleStatus status) {
    final existing = lookupAnyById(studentId);
    if (existing == null) return false;
    final idx = _indexOfPersistedStudent(existing);
    if (idx < 0) return false;
    _students[idx] = existing.copyWith(
      lifecycleStatus: status,
      isActive: status.countsAsEnrolled,
    );
    _persistRegistry(syncStudentId: studentId);
    return true;
  }

  void transferStudentTransport({
    required String studentId,
    required String toDriverId,
  }) {
    final existing = lookupById(studentId);
    if (existing == null) return;
    final idx = _indexOfPersistedStudent(existing);
    if (idx < 0) return;
    _students[idx] = existing.copyWith(
      transportEnabled: true,
      transportId: DriverRegistryService.instance
          .transportLinkIdForDriver(toDriverId.trim()),
    );
    _persistRegistry();
  }

  void transferStudentCampus({
    required String studentId,
    required String toCampus,
  }) {
    final existing = lookupById(studentId);
    if (existing == null) return;
    final idx = _indexOfPersistedStudent(existing);
    if (idx < 0) return;
    _students[idx] = existing.copyWith(campus: toCampus.trim());
    _persistRegistry();
  }

  /// Bulk campus rename for a school (single persist).
  int reassignCampusForSchool(
    String schoolId, {
    required String from,
    required String to,
  }) {
    final sid = schoolId.trim().toUpperCase();
    var count = 0;
    for (var i = 0; i < _students.length; i++) {
      final student = _students[i];
      if (student.schoolId.toUpperCase() == sid && student.campus == from) {
        _students[i] = student.copyWith(campus: to);
        count++;
      }
    }
    if (count > 0) _persistRegistry();
    return count;
  }

  void transferStudent({
    required String studentId,
    required String grade,
    required String section,
    String? homeroomTeacherId,
  }) {
    final className = buildClassName(grade, section);
    updateStudentPlacement(
      studentId: studentId,
      grade: grade.trim(),
      className: className,
      homeroomTeacherId: homeroomTeacherId,
    );
  }

  AdminStudentRecord addStudent({
    required String schoolId,
    required String fullName,
    required String grade,
    required String className,
    required DateTime dateOfBirth,
    String? gender,
    String? emergencyContact,
    bool transportEnabled = false,
    String? transportId,
    String? photoPath,
    String? fatherName,
    String? fatherPhone,
    String? motherName,
    String? motherPhone,
    String? guardianName,
    String? guardianPhone,
    String? emergencyPhone1,
    String? emergencyContact1Name,
    String? emergencyPhone2,
    String? emergencyContact2Name,
    String? homeroomTeacherId,
    String? academicYear,
    String? house,
    StudentFundingType fundingType = StudentFundingType.regular,
    String? campus,
    bool hasMedicalCondition = false,
    String? medicalConditionDetails,
    String? otherMedicalInfo,
  }) {
    final contact = _trimOrNull(emergencyContact) ??
        _phoneOrNull(fatherPhone) ??
        _phoneOrNull(motherPhone) ??
        _phoneOrNull(guardianPhone) ??
        _phoneOrNull(emergencyPhone1) ??
        _phoneOrNull(emergencyPhone2);

    final record = AdminStudentRecord(
      studentId: _allocateStudentId(),
      fullName: fullName.trim(),
      grade: grade.trim(),
      className: className.trim(),
      schoolId: schoolId.trim().toUpperCase(),
      dateOfBirth: dateOfBirth,
      gender: gender?.trim(),
      emergencyContact: contact,
      transportEnabled: transportEnabled,
      transportId: _normalizeTransportId(transportId),
      photoPath: photoPath,
      fatherName: _trimOrNull(fatherName),
      fatherPhone: _phoneOrNull(fatherPhone),
      motherName: _trimOrNull(motherName),
      motherPhone: _phoneOrNull(motherPhone),
      guardianName: _trimOrNull(guardianName),
      guardianPhone: _phoneOrNull(guardianPhone),
      emergencyPhone1: _phoneOrNull(emergencyPhone1),
      emergencyContact1Name: _trimOrNull(emergencyContact1Name),
      emergencyPhone2: _phoneOrNull(emergencyPhone2),
      emergencyContact2Name: _trimOrNull(emergencyContact2Name),
      homeroomTeacherId: _trimOrNull(homeroomTeacherId)?.toUpperCase(),
      academicYear: _trimOrNull(academicYear),
      house: _trimOrNull(house),
      fundingType: fundingType,
      campus: _trimOrNull(campus) ?? 'Main Campus',
      hasMedicalCondition: hasMedicalCondition,
      medicalConditionDetails: hasMedicalCondition
          ? _trimOrNull(medicalConditionDetails)
          : null,
      otherMedicalInfo: _trimOrNull(otherMedicalInfo),
    );
    _students.add(record);
    return record;
  }

  void removeStudent(String studentId, {String? schoolId}) {
    final existing = lookupAnyById(studentId, schoolId: schoolId);
    if (existing == null) return;
    final idx = _indexOfPersistedStudent(existing);
    if (idx >= 0) _students.removeAt(idx);
  }

  /// Merge key is student id + school — same `STU-0001` at two schools
  /// stays two records.
  int _indexOfPersistedStudent(AdminStudentRecord record) {
    final id = record.studentId.trim().toUpperCase();
    final sid = record.schoolId.trim().toUpperCase();
    if (id.isEmpty || sid.isEmpty) return -1;
    for (var i = 0; i < _students.length; i++) {
      final student = _students[i];
      if (studentIdsMatch(student.studentId, id) &&
          student.schoolId.toUpperCase() == sid) {
        return i;
      }
    }
    return -1;
  }

  bool _studentIdTakenAnywhere(String studentId) {
    final id = studentId.trim().toUpperCase();
    return _students.any((s) => studentIdsMatch(s.studentId, id));
  }

  String? _trimOrNull(String? value) {
    if (value == null) return null;
    final trimmed = value.trim();
    return trimmed.isEmpty ? null : trimmed;
  }

  String? _phoneOrNull(String? value) => PhoneUtils.normalizeStoredPhone(value);

  String? _normalizeTransportId(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    final driver =
        DriverRegistryService.instance.resolveTransportReference(trimmed);
    if (driver != null) return driver.busId;
    return trimmed.toUpperCase();
  }
}
