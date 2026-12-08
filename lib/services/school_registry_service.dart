import 'dart:math';

import 'package:flutter/foundation.dart';

import 'package:mayabela/models/academic_term.dart';
import 'package:mayabela/models/attendance_window.dart';
import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/models/school_lifecycle.dart';
import 'package:mayabela/models/school_logo_style.dart';
import 'package:mayabela/models/student_portal.dart';
import 'package:mayabela/models/grade_workflow.dart';
import 'package:mayabela/models/markbook.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/persistence/cloud_app_store.dart';
import 'package:mayabela/services/persistence/school_registry_persistence_service.dart';
import 'package:mayabela/services/persistence/teacher_persistence_service.dart';
import 'package:mayabela/services/login_prefs_service.dart';
import 'package:mayabela/platform/school_splash_brand.dart';
import 'package:mayabela/platform/web_attachment_cache.dart';
import 'package:mayabela/services/platform_audit_log_service.dart';
import 'package:mayabela/services/platform_owner_service.dart';
import 'package:mayabela/services/platform_schools_cloud_service.dart';
import 'package:mayabela/services/school_logo_service.dart';
import 'package:mayabela/services/school_mark_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

const _keepEnabledModules = Object();
const _keepAdminEmail = Object();

class SchoolRecord {
  SchoolRecord({
    required this.id,
    required this.name,
    this.city,
    this.academicYear,
    this.gradeLevels = const [],
    this.sections = const [],
    this.campuses = const [],
    this.registeredAt,
    this.status = SchoolLifecycleStatus.active,
    this.subscriptionExpiresAt,
    this.notes,
    this.adminContactPhone,
    this.address,
    this.officePhone,
    this.logoPath,
    this.logoUrl,
    this.identityLogoPath,
    this.identityLogoUrl,
    this.stampPath,
    this.stampUrl,
    this.principalSignaturePath,
    this.principalSignatureUrl,
    this.logoStyle = SchoolLogoStyle.rectangular,
    this.contractedSeats,
    this.ratePerStudentMonthEtb,
    this.minimumMonthlyEtb,
    this.adminInitialPassword,
    this.adminFullName,
    this.adminEmail,
    this.studentPortal = const StudentPortalSettings(),
    this.gradeWorkflow = const GradeWorkflowSettings(),
    this.markbookSettings = MarkbookSettings.liaDefaults,
    this.attendanceWindow = const AttendanceWindowSettings(),
    this.allowSelfApproval = false,
    this.enabledModules,
    this.academicTerms = const [],
  });

  final String id;
  String name;
  String? city;
  final String? academicYear;
  final List<String> gradeLevels;
  final List<String> sections;
  final List<String> campuses;
  final DateTime? registeredAt;
  SchoolLifecycleStatus status;
  DateTime? subscriptionExpiresAt;
  String? notes;
  String? adminContactPhone;
  String? address;
  String? officePhone;
  String? logoPath;
  String? logoUrl;
  String? identityLogoPath;
  String? identityLogoUrl;
  String? stampPath;
  String? stampUrl;
  String? principalSignaturePath;
  String? principalSignatureUrl;
  SchoolLogoStyle logoStyle;
  int? contractedSeats;
  int? ratePerStudentMonthEtb;
  int? minimumMonthlyEtb;
  String? adminInitialPassword;
  String? adminFullName;
  String? adminEmail;
  StudentPortalSettings studentPortal;
  GradeWorkflowSettings gradeWorkflow;
  MarkbookSettings markbookSettings;
  AttendanceWindowSettings attendanceWindow;

  /// Whether a requester may approve their own purchase / issue requests.
  /// Off by default (separation of duties); only the owner can enable it.
  /// Mirrored to `data.settings.allowSelfApproval`, which the SQL
  /// write-guard reads via school_setting_bool().
  bool allowSelfApproval;

  /// Nav module ids this school may use. `null` = all modules on.
  /// Owned by the platform owner console; school JWT updates cannot change it.
  Set<String>? enabledModules;
  final List<AcademicTerm> academicTerms;

  /// Cloud URL for login / splash for the last-saved style.
  String? get displayLogoUrl {
    final primary = logoStyle == SchoolLogoStyle.circular
        ? identityLogoUrl
        : logoUrl;
    final fallback = logoStyle == SchoolLogoStyle.circular
        ? logoUrl
        : identityLogoUrl;
    final a = primary?.trim();
    if (a != null && a.startsWith('http')) return a;
    final b = fallback?.trim();
    if (b != null && b.startsWith('http')) return b;
    return null;
  }

  String? get displayLogoPath {
    final primary = logoStyle == SchoolLogoStyle.circular
        ? identityLogoPath
        : logoPath;
    final fallback = logoStyle == SchoolLogoStyle.circular
        ? logoPath
        : identityLogoPath;
    final a = primary?.trim();
    if (a != null && a.isNotEmpty) return a;
    final b = fallback?.trim();
    if (b != null && b.isNotEmpty) return b;
    return null;
  }

  SchoolAccessBlock? get accessBlock {
    if (status == SchoolLifecycleStatus.inactive) {
      return SchoolAccessBlock.inactive;
    }
    if (status == SchoolLifecycleStatus.suspended) {
      return SchoolAccessBlock.suspended;
    }
    final expiry = subscriptionExpiresAt;
    if (expiry != null && DateTime.now().isAfter(expiry)) {
      return SchoolAccessBlock.expired;
    }
    return null;
  }

  bool get isAccessible => accessBlock == null;

  SchoolRecord copyWith({
    String? name,
    String? city,
    String? academicYear,
    List<String>? gradeLevels,
    List<String>? sections,
    List<String>? campuses,
    SchoolLifecycleStatus? status,
    DateTime? subscriptionExpiresAt,
    bool clearSubscriptionExpiresAt = false,
    String? notes,
    String? adminContactPhone,
    String? address,
    String? officePhone,
    String? logoPath,
    String? logoUrl,
    String? identityLogoPath,
    String? identityLogoUrl,
    String? stampPath,
    String? stampUrl,
    bool clearStamp = false,
    String? principalSignaturePath,
    String? principalSignatureUrl,
    bool clearPrincipalSignature = false,
    SchoolLogoStyle? logoStyle,
    int? contractedSeats,
    int? ratePerStudentMonthEtb,
    int? minimumMonthlyEtb,
    String? adminInitialPassword,
    String? adminFullName,
    Object? adminEmail = _keepAdminEmail,
    StudentPortalSettings? studentPortal,
    GradeWorkflowSettings? gradeWorkflow,
    MarkbookSettings? markbookSettings,
    AttendanceWindowSettings? attendanceWindow,
    bool? allowSelfApproval,
    Object? enabledModules = _keepEnabledModules,
    List<AcademicTerm>? academicTerms,
  }) {
    return SchoolRecord(
      id: id,
      name: name ?? this.name,
      city: city ?? this.city,
      academicYear: academicYear ?? this.academicYear,
      gradeLevels: gradeLevels ?? List.from(this.gradeLevels),
      sections: sections ?? List.from(this.sections),
      campuses: campuses ?? List.from(this.campuses),
      registeredAt: registeredAt,
      status: status ?? this.status,
      subscriptionExpiresAt: clearSubscriptionExpiresAt
          ? null
          : (subscriptionExpiresAt ?? this.subscriptionExpiresAt),
      notes: notes ?? this.notes,
      adminContactPhone: adminContactPhone ?? this.adminContactPhone,
      address: address ?? this.address,
      officePhone: officePhone ?? this.officePhone,
      logoPath: logoPath ?? this.logoPath,
      logoUrl: logoUrl ?? this.logoUrl,
      identityLogoPath: identityLogoPath ?? this.identityLogoPath,
      identityLogoUrl: identityLogoUrl ?? this.identityLogoUrl,
      stampPath: clearStamp ? null : (stampPath ?? this.stampPath),
      stampUrl: clearStamp ? null : (stampUrl ?? this.stampUrl),
      principalSignaturePath: clearPrincipalSignature
          ? null
          : (principalSignaturePath ?? this.principalSignaturePath),
      principalSignatureUrl: clearPrincipalSignature
          ? null
          : (principalSignatureUrl ?? this.principalSignatureUrl),
      logoStyle: logoStyle ?? this.logoStyle,
      contractedSeats: contractedSeats ?? this.contractedSeats,
      ratePerStudentMonthEtb:
          ratePerStudentMonthEtb ?? this.ratePerStudentMonthEtb,
      minimumMonthlyEtb: minimumMonthlyEtb ?? this.minimumMonthlyEtb,
      adminInitialPassword: adminInitialPassword ?? this.adminInitialPassword,
      adminFullName: adminFullName ?? this.adminFullName,
      adminEmail: identical(adminEmail, _keepAdminEmail)
          ? this.adminEmail
          : adminEmail as String?,
      studentPortal: studentPortal ?? this.studentPortal,
      gradeWorkflow: gradeWorkflow ?? this.gradeWorkflow,
      markbookSettings: markbookSettings ?? this.markbookSettings,
      attendanceWindow: attendanceWindow ?? this.attendanceWindow,
      allowSelfApproval: allowSelfApproval ?? this.allowSelfApproval,
      enabledModules: identical(enabledModules, _keepEnabledModules)
          ? (this.enabledModules == null
                ? null
                : Set<String>.from(this.enabledModules!))
          : (enabledModules as Set<String>?),
      academicTerms: academicTerms ?? List.from(this.academicTerms),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'city': city,
    'academicYear': academicYear,
    'gradeLevels': gradeLevels,
    'sections': sections,
    'campuses': campuses,
    'registeredAt': registeredAt?.toIso8601String(),
    'status': status.name,
    'subscriptionExpiresAt': subscriptionExpiresAt?.toIso8601String(),
    'notes': notes,
    'adminContactPhone': adminContactPhone,
    'address': address,
    'officePhone': officePhone,
    'logoPath': logoPath,
    'logoUrl': logoUrl,
    'identityLogoPath': identityLogoPath,
    'identityLogoUrl': identityLogoUrl,
    'stampPath': stampPath,
    'stampUrl': stampUrl,
    'principalSignaturePath': principalSignaturePath,
    'principalSignatureUrl': principalSignatureUrl,
    'logoStyle': logoStyle.name,
    'contractedSeats': contractedSeats,
    'ratePerStudentMonthEtb': ratePerStudentMonthEtb,
    'minimumMonthlyEtb': minimumMonthlyEtb,
    'adminInitialPassword': adminInitialPassword,
    'adminFullName': adminFullName,
    'adminEmail': adminEmail,
    'studentPortal': studentPortal.toMap(),
    'gradeWorkflow': gradeWorkflow.toMap(),
    'markbookSettings': markbookSettings.toMap(),
    'attendanceWindow': attendanceWindow.toMap(),
    'academicTerms': academicTerms.map((term) => term.toJson()).toList(),
    // The SQL write-guard reads data->settings->allowSelfApproval.
    // enabledModules: null means all on (key is sent so the owner can clear a pack).
    'settings': {
      'allowSelfApproval': allowSelfApproval,
      'enabledModules': enabledModules == null
          ? null
          : (enabledModules!.toList()..sort()),
    },
  };

  factory SchoolRecord.fromJson(Map<String, dynamic> json) {
    final settingsRaw = json['settings'];
    final settings = settingsRaw is Map
        ? Map<String, dynamic>.from(settingsRaw)
        : null;
    return SchoolRecord(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      city: json['city'] as String?,
      academicYear: json['academicYear'] as String?,
      gradeLevels:
          (json['gradeLevels'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      sections:
          (json['sections'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      campuses:
          (json['campuses'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const ['Main Campus'],
      registeredAt: json['registeredAt'] != null
          ? DateTime.tryParse(json['registeredAt'] as String)
          : null,
      status: SchoolLifecycleStatus.parse(json['status'] as String?),
      subscriptionExpiresAt: json['subscriptionExpiresAt'] != null
          ? DateTime.tryParse(json['subscriptionExpiresAt'] as String)
          : null,
      notes: json['notes'] as String?,
      adminContactPhone: json['adminContactPhone'] as String?,
      address: json['address'] as String?,
      officePhone: json['officePhone'] as String?,
      logoPath: json['logoPath'] as String?,
      logoUrl: json['logoUrl'] as String?,
      identityLogoPath: json['identityLogoPath'] as String?,
      identityLogoUrl: json['identityLogoUrl'] as String?,
      stampPath: json['stampPath'] as String?,
      stampUrl: json['stampUrl'] as String?,
      principalSignaturePath: json['principalSignaturePath'] as String?,
      principalSignatureUrl: json['principalSignatureUrl'] as String?,
      logoStyle: SchoolLogoStyle.parse(json['logoStyle'] as String?),
      contractedSeats: json['contractedSeats'] as int?,
      ratePerStudentMonthEtb: json['ratePerStudentMonthEtb'] as int?,
      minimumMonthlyEtb: json['minimumMonthlyEtb'] as int?,
      adminInitialPassword: json['adminInitialPassword'] as String?,
      adminFullName: json['adminFullName'] as String?,
      adminEmail: _optionalTrimmed(json['adminEmail']),
      studentPortal: StudentPortalSettings.fromMap(
        json['studentPortal'] as Map<String, dynamic>?,
      ),
      gradeWorkflow: GradeWorkflowSettings.fromMap(
        json['gradeWorkflow'] as Map<String, dynamic>?,
      ),
      markbookSettings: MarkbookSettings.fromMap(
        json['markbookSettings'] as Map<String, dynamic>?,
      ),
      attendanceWindow: AttendanceWindowSettings.fromMap(
        json['attendanceWindow'] is Map
            ? Map<String, dynamic>.from(json['attendanceWindow'] as Map)
            : null,
      ),
      allowSelfApproval: (settings?['allowSelfApproval'] as bool?) ?? false,
      enabledModules: _enabledModulesFromSettings(settings),
      academicTerms:
          (json['academicTerms'] as List<dynamic>?)
              ?.whereType<Map>()
              .map(
                (item) =>
                    AcademicTerm.fromJson(Map<String, dynamic>.from(item)),
              )
              .toList() ??
          const [],
    );
  }

  static String? _optionalTrimmed(dynamic raw) {
    if (raw == null) return null;
    final value = raw.toString().trim();
    return value.isEmpty ? null : value.toLowerCase();
  }

  static Set<String>? _enabledModulesFromSettings(
    Map<String, dynamic>? settings,
  ) {
    if (settings == null || !settings.containsKey('enabledModules')) {
      return null;
    }
    final raw = settings['enabledModules'];
    if (raw == null) return null;
    if (raw is! List) return null;
    return raw.map((item) => item.toString()).toSet();
  }
}

class SchoolRegistryService {
  SchoolRegistryService._();
  static final instance = SchoolRegistryService._();

  final List<SchoolRecord> _schools = [];

  bool _loaded = false;

  Future<void> load() async {
    if (_loaded) return;

    await SchoolRegistryPersistenceService.instance.loadIntoService();
    // Never seed the fake TB-001 school in release — it hides real cloud schools
    // on fresh phones/browsers. Debug may still seed for local UI work.
    if (_schools.isEmpty && kDebugMode) {
      _seedDemoSchool();
      await _persist(pushCloud: false);
    }
    _loaded = true;
  }

  /// Local sandbox school for the public student demo login. Never pushed.
  void ensureLocalDemoSchool() {
    if (lookup('TB-001') != null) return;
    _seedDemoSchool();
  }

  /// Used by platform console after a successful cloud list pull.
  /// Drops local schools that are no longer in cloud so a delete on one
  /// PC disappears on the next owner-console refresh.
  void removeSchoolsNotInCloud({required Set<String> cloudIds}) {
    final upper = cloudIds.map((e) => e.toUpperCase()).toSet();
    _schools.removeWhere((s) {
      final id = s.id.toUpperCase();
      if (id == 'TB-001' && s.name == 'Maya School' && !upper.contains('TB-001')) {
        return false;
      }
      return !upper.contains(id);
    });
  }

  /// Used by platform console after a cloud list pull.
  void removeDemoIfNotInCloud({required Set<String> cloudIds}) {
    final upper = cloudIds.map((e) => e.toUpperCase()).toSet();
    if (upper.isEmpty) return;
    if (upper.contains('TB-001')) return;
    final demo = lookup('TB-001');
    if (demo == null) return;
    if (demo.name == 'Maya School') {
      _schools.removeWhere((s) => s.id.toUpperCase() == 'TB-001');
    }
  }

  void _seedDemoSchool() {
    _schools.add(
      SchoolRecord(
        id: 'TB-001',
        name: 'Maya School',
        city: 'Addis Ababa',
        academicYear: '2025/2026',
        gradeLevels: [
          'Kindergarten',
          'Grade 1',
          'Grade 2',
          'Grade 4',
          'Grade 5',
        ],
        sections: ['Grade 1A', 'Grade 2C', 'Grade 4A', 'Grade 4B', 'Grade 5B'],
        campuses: ['Main Campus', 'Bole Campus'],
        registeredAt: DateTime(2024, 9, 1),
        status: SchoolLifecycleStatus.active,
        ratePerStudentMonthEtb: 8,
        minimumMonthlyEtb: 500,
        adminInitialPassword: AuthService.generateTempPassword(),
        adminContactPhone: '0911000003',
        adminFullName: 'School Admin',
      ),
    );
  }

  Future<void> _persist({bool pushCloud = true}) async {
    await SchoolRegistryPersistenceService.instance.saveFromService(
      pushCloud: pushCloud,
    );
  }

  void applyPersistedSchools(List<SchoolRecord> schools) {
    _schools
      ..clear()
      ..addAll(schools);
    _loaded = true;
  }

  /// Merge one school from cloud login so fresh browsers can pass the
  /// local registry gate without replacing the whole list.
  ///
  /// [keepLogosIfIncomingEmpty] keeps a just-saved local/cloud logo when the
  /// list payload has not caught up yet (owner console reopen).
  void upsertSchool(
    SchoolRecord school, {
    bool keepLogosIfIncomingEmpty = false,
  }) {
    final id = school.id.trim().toUpperCase();
    if (id.isEmpty) return;
    var record = id == school.id
        ? school
        : SchoolRecord.fromJson({...school.toJson(), 'id': id});
    final index = _schools.indexWhere((s) => s.id.toUpperCase() == id);
    if (index >= 0) {
      final prev = _schools[index];
      record = _withLiveClassSections(record, previous: prev);
      if (keepLogosIfIncomingEmpty) {
        record.logoUrl = _preferHttpLogo(record.logoUrl, prev.logoUrl);
        record.identityLogoUrl =
            _preferHttpLogo(record.identityLogoUrl, prev.identityLogoUrl);
        record.logoPath = _preferLogoPath(record.logoPath, prev.logoPath);
        record.identityLogoPath = _preferLogoPath(
          record.identityLogoPath,
          prev.identityLogoPath,
        );
        record.stampUrl = _preferStoredMark(record.stampUrl, prev.stampUrl);
        record.stampPath = _preferLogoPath(record.stampPath, prev.stampPath);
        record.principalSignatureUrl = _preferStoredMark(
          record.principalSignatureUrl,
          prev.principalSignatureUrl,
        );
        record.principalSignaturePath = _preferLogoPath(
          record.principalSignaturePath,
          prev.principalSignaturePath,
        );
      }
      _schools[index] = record;
    } else {
      _schools.add(_withLiveClassSections(record));
    }
    _loaded = true;
  }

  SchoolRecord _withLiveClassSections(
    SchoolRecord incoming, {
    SchoolRecord? previous,
  }) {
    final sections = <String>[];
    void add(String raw) {
      final name = raw.trim();
      if (name.isEmpty) return;
      if (sections.any(
        (stored) => StudentRegistryService.classNamesMatch(stored, name),
      )) {
        return;
      }
      sections.add(name);
    }

    for (final name in incoming.sections) {
      add(name);
    }
    if (previous != null) {
      for (final name in previous.sections) {
        if (_classNameIsLive(incoming.id, name)) add(name);
      }
    }
    for (final name in _liveClassNamesForSchool(incoming.id)) {
      add(name);
    }
    return incoming.copyWith(sections: sections);
  }

  List<String> _liveClassNamesForSchool(String schoolId) {
    final names = <String>[
      ...StudentRegistryService.instance.classNamesForSchool(schoolId),
    ];
    for (final teacher in TeacherRegistryService.instance.teachersForSchool(
      schoolId,
    )) {
      names.addAll(teacher.assignedClassNames);
    }
    return names;
  }

  bool _classNameIsLive(String schoolId, String className) {
    final target = className.trim();
    if (target.isEmpty) return false;
    if (StudentRegistryService.instance
        .studentsForClass(target, schoolId: schoolId)
        .isNotEmpty) {
      return true;
    }
    return TeacherRegistryService.instance
        .teachersForSchool(schoolId)
        .any(
          (teacher) => teacher.assignedClassNames.any(
            (name) => StudentRegistryService.classNamesMatch(name, target),
          ),
        );
  }

  static String? _preferHttpLogo(String? incoming, String? previous) {
    final next = incoming?.trim();
    if (next != null && next.startsWith('http')) return incoming;
    final prev = previous?.trim();
    if (prev != null && prev.startsWith('http')) return previous;
    return incoming ?? previous;
  }

  static String? _preferStoredMark(String? incoming, String? previous) {
    final next = incoming?.trim();
    if (next != null &&
        next.isNotEmpty &&
        (next.startsWith('http') || next.startsWith('data:'))) {
      return incoming;
    }
    final prev = previous?.trim();
    if (prev != null &&
        prev.isNotEmpty &&
        (prev.startsWith('http') || prev.startsWith('data:'))) {
      return previous;
    }
    if (next == null || next.isEmpty) return previous;
    return incoming;
  }

  static String? _preferLogoPath(String? incoming, String? previous) {
    final next = incoming?.trim();
    if (next != null && next.isNotEmpty) return incoming;
    final prev = previous?.trim();
    if (prev != null && prev.isNotEmpty) return previous;
    return incoming ?? previous;
  }

  List<SchoolRecord> allSchoolsSnapshot() => List.from(_schools);

  bool exists(String? schoolId) {
    if (schoolId == null || schoolId.trim().isEmpty) return false;
    final id = schoolId.trim().toUpperCase();
    return _schools.any((school) => school.id.toUpperCase() == id);
  }

  SchoolAccessBlock? accessBlockFor(String? schoolId) {
    final record = lookup(schoolId);
    if (record == null) return SchoolAccessBlock.notFound;
    return record.accessBlock;
  }

  /// Login gate — school must exist and be active with valid subscription.
  bool isValid(String? schoolId) => accessBlockFor(schoolId) == null;

  SchoolRecord? lookup(String? schoolId) {
    if (schoolId == null || schoolId.trim().isEmpty) return null;
    final id = schoolId.trim().toUpperCase();
    try {
      return _schools.firstWhere((school) => school.id.toUpperCase() == id);
    } catch (_) {
      return null;
    }
  }

  String displayName(String? schoolId) {
    final name = lookup(schoolId)?.name.trim() ?? '';
    if (name.isNotEmpty) return name;
    return 'Maya School Management';
  }

  List<String> campusesForSchool(String? schoolId) {
    final school = lookup(schoolId);
    if (school != null && school.campuses.isNotEmpty) {
      return List.unmodifiable(school.campuses);
    }
    return const ['Main Campus'];
  }

  // —— Campus management ——

  Future<bool> addCampus(String schoolId, String name) async {
    final school = lookup(schoolId);
    final trimmed = name.trim();
    if (school == null || trimmed.isEmpty) return false;
    final current = campusesForSchool(schoolId);
    if (current.any((c) => c.toLowerCase() == trimmed.toLowerCase())) {
      return false;
    }
    await updateSchool(school.copyWith(campuses: [...current, trimmed]));
    return true;
  }

  /// Renames a campus and reassigns every student/teacher on it.
  Future<bool> renameCampus(
    String schoolId, {
    required String from,
    required String to,
  }) async {
    final school = lookup(schoolId);
    final target = to.trim();
    if (school == null || target.isEmpty || target == from) return false;
    final current = campusesForSchool(schoolId).toList();
    final idx = current.indexOf(from);
    if (idx < 0) return false;
    if (current.any((c) => c.toLowerCase() == target.toLowerCase())) {
      return false;
    }
    current[idx] = target;
    await updateSchool(school.copyWith(campuses: current));

    StudentRegistryService.instance.reassignCampusForSchool(
      schoolId,
      from: from,
      to: target,
    );
    final teachersChanged = TeacherRegistryService.instance
        .reassignCampusForSchool(schoolId, from: from, to: target);
    if (teachersChanged > 0) {
      await TeacherPersistenceService.instance.saveRegistryFromService();
    }
    return true;
  }

  /// Removes an empty campus. Refuses if it is the last campus or if any
  /// student/teacher is still assigned to it.
  Future<bool> removeCampus(String schoolId, String name) async {
    final school = lookup(schoolId);
    if (school == null) return false;
    final current = campusesForSchool(schoolId).toList();
    if (current.length <= 1 || !current.contains(name)) return false;

    final hasStudents = StudentRegistryService.instance
        .studentsForSchool(schoolId)
        .any((s) => s.campus == name);
    final hasTeachers = TeacherRegistryService.instance
        .teachersForSchool(schoolId)
        .any((t) => t.campus == name);
    if (hasStudents || hasTeachers) return false;

    current.remove(name);
    await updateSchool(school.copyWith(campuses: current));
    return true;
  }

  List<SchoolRecord> getAllSchools() {
    final copy = List<SchoolRecord>.from(_schools);
    copy.sort((a, b) => a.name.compareTo(b.name));
    return List.unmodifiable(copy);
  }

  String generateSchoolId(String schoolName) {
    final letters = schoolName
        .replaceAll(RegExp(r'[^a-zA-Z]'), '')
        .toUpperCase();
    final prefix = letters.length >= 3
        ? letters.substring(0, 3)
        : (letters.padRight(3, 'X'));
    final suffix = 100 + Random().nextInt(900);
    var candidate = '$prefix$suffix';
    while (_schools.any((s) => s.id.toUpperCase() == candidate)) {
      candidate = '$prefix${100 + Random().nextInt(900)}';
    }
    return candidate;
  }

  /// Build a school record without persisting (used before cloud create).
  SchoolRecord draftSchool({
    required String name,
    required String city,
    required SchoolSetup setup,
    required String adminUsername,
    String? id,
    String? adminContactPhone,
    String? address,
    String? officePhone,
    DateTime? subscriptionExpiresAt,
    String? notes,
    int? ratePerStudentMonthEtb,
    int? minimumMonthlyEtb,
    String? adminInitialPassword,
    String? adminFullName,
    String? adminEmail,
  }) {
    final schoolId = (id ?? generateSchoolId(name)).trim().toUpperCase();
    return SchoolRecord(
      id: schoolId,
      name: name.trim(),
      city: city.trim(),
      academicYear: setup.academicYear,
      gradeLevels: List.from(setup.gradeLevels),
      sections: List.from(setup.sections),
      registeredAt: DateTime.now(),
      status: SchoolLifecycleStatus.active,
      subscriptionExpiresAt: subscriptionExpiresAt,
      notes: notes,
      adminContactPhone: adminContactPhone ?? adminUsername.trim(),
      address: address?.trim().isEmpty ?? true ? null : address!.trim(),
      officePhone: officePhone?.trim().isEmpty ?? true
          ? null
          : officePhone!.trim(),
      ratePerStudentMonthEtb: ratePerStudentMonthEtb ?? 8,
      minimumMonthlyEtb: minimumMonthlyEtb ?? 500,
      adminInitialPassword: adminInitialPassword,
      adminFullName: adminFullName?.trim().isEmpty ?? true
          ? null
          : adminFullName!.trim(),
      adminEmail: SchoolRecord._optionalTrimmed(adminEmail),
    );
  }

  /// Persist a school that was already created in cloud (or local-only draft).
  Future<SchoolRecord> commitSchool(
    SchoolRecord record, {
    bool pushCloud = false,
  }) async {
    upsertSchool(record);
    await _persist(pushCloud: false);
    if (pushCloud) {
      try {
        await CloudAppStore.instance.pushSchool(record);
      } catch (e) {
        if (kDebugMode) {
          debugPrint('[SchoolRegistry] cloud push after commit failed: $e');
        }
      }
    }
    try {
      await PlatformAuditLogService.instance.log(
        action: 'school_created',
        schoolId: record.id,
        schoolName: record.name,
        detail: record.city,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[SchoolRegistry] audit log after create failed: $e');
      }
    }
    return record;
  }

  Future<SchoolRecord> registerSchool({
    required String name,
    required String city,
    required SchoolSetup setup,
    required String adminUsername,
    String? adminContactPhone,
    String? address,
    String? officePhone,
    DateTime? subscriptionExpiresAt,
    String? notes,
    int? ratePerStudentMonthEtb,
    int? minimumMonthlyEtb,
    String? adminInitialPassword,
    String? adminFullName,
    String? adminEmail,
    String? id,
    bool pushCloud = true,
  }) async {
    final record = draftSchool(
      name: name,
      city: city,
      setup: setup,
      adminUsername: adminUsername,
      id: id,
      adminContactPhone: adminContactPhone,
      address: address,
      officePhone: officePhone,
      subscriptionExpiresAt: subscriptionExpiresAt,
      notes: notes,
      ratePerStudentMonthEtb: ratePerStudentMonthEtb,
      minimumMonthlyEtb: minimumMonthlyEtb,
      adminInitialPassword: adminInitialPassword,
      adminFullName: adminFullName,
      adminEmail: adminEmail,
    );
    return commitSchool(record, pushCloud: pushCloud);
  }

  /// Sync one school_registry row to cloud.
  /// Owner console uses [platform-update-school] (PIN); school sessions use JWT push.
  Future<PlatformSchoolCloudResult> syncSchoolToCloud(
    SchoolRecord school, {
    String? adminPassword,
    String? adminEmail,
    bool updateAdminEmail = false,
    bool preferPlatformEdge = false,
  }) async {
    final pin = PlatformOwnerService.instance.sessionOwnerPin;
    final usePlatform =
        preferPlatformEdge ||
        (pin != null && pin.trim().length >= PlatformOwnerService.minPinLength);
    if (usePlatform) {
      return PlatformSchoolsCloudService.instance.updateSchoolInCloud(
        school: school,
        adminPassword: adminPassword,
        adminUsername: school.adminContactPhone,
        adminEmail: adminEmail,
        updateAdminEmail: updateAdminEmail,
      );
    }
    try {
      await CloudAppStore.instance.pushSchool(school);
      return PlatformSchoolCloudResult(
        ok: true,
        schoolId: school.id.trim().toUpperCase(),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[SchoolRegistry] pushSchool failed: $e');
      }
      return PlatformSchoolCloudResult(
        ok: false,
        errorCode: 'invalid',
        errorMessage: e.toString(),
      );
    }
  }

  Future<PlatformSchoolCloudResult> updateSchool(
    SchoolRecord updated, {
    bool preferPlatformCloud = false,
    bool syncCloud = true,
    String? adminPassword,
    String? adminEmail,
    bool updateAdminEmail = false,
  }) async {
    final index = _schools.indexWhere(
      (s) => s.id.toUpperCase() == updated.id.toUpperCase(),
    );
    if (index < 0) {
      return const PlatformSchoolCloudResult(
        ok: false,
        errorCode: 'not_found',
        errorMessage: 'School not found locally.',
      );
    }
    _schools[index] = updated;
    await _persist(pushCloud: false);
    if (!syncCloud) {
      return PlatformSchoolCloudResult(
        ok: true,
        schoolId: updated.id.trim().toUpperCase(),
      );
    }
    final cloud = await syncSchoolToCloud(
      updated,
      adminPassword: adminPassword,
      adminEmail: adminEmail,
      updateAdminEmail: updateAdminEmail,
      preferPlatformEdge: preferPlatformCloud,
    );
    try {
      await PlatformAuditLogService.instance.log(
        action: 'school_updated',
        schoolId: updated.id,
        schoolName: updated.name,
      );
    } catch (_) {}
    return cloud;
  }

  /// Platform-owner module pack for one school. `null` turns every module on.
  Future<PlatformSchoolCloudResult> setEnabledModules(
    String schoolId,
    Set<String>? modules, {
    bool preferPlatformCloud = false,
  }) async {
    final record = lookup(schoolId);
    if (record == null) {
      return const PlatformSchoolCloudResult(
        ok: false,
        errorCode: 'not_found',
        errorMessage: 'School not found locally.',
      );
    }
    final updated = record.copyWith(enabledModules: modules);
    final cloud = await updateSchool(
      updated,
      preferPlatformCloud: preferPlatformCloud,
    );
    try {
      await PlatformAuditLogService.instance.log(
        action: 'module_pack_changed',
        schoolId: record.id,
        schoolName: record.name,
        detail: modules == null
            ? 'all modules on'
            : modules.isEmpty
            ? 'no optional modules'
            : '${modules.length} modules on',
      );
    } catch (_) {}
    return cloud;
  }

  /// Owner-only toggle: may a requester approve their own purchase / issue
  /// requests? The value syncs into school_registry so the SQL write-guard
  /// enforces the same rule server-side.
  Future<PlatformSchoolCloudResult> setAllowSelfApproval(
    String schoolId,
    bool value, {
    bool preferPlatformCloud = false,
  }) async {
    final record = lookup(schoolId);
    if (record == null) {
      return const PlatformSchoolCloudResult(
        ok: false,
        errorCode: 'not_found',
        errorMessage: 'School not found locally.',
      );
    }
    if (record.allowSelfApproval == value) {
      return PlatformSchoolCloudResult(ok: true, schoolId: record.id);
    }
    record.allowSelfApproval = value;
    final cloud = await updateSchool(
      record,
      preferPlatformCloud: preferPlatformCloud,
    );
    try {
      await PlatformAuditLogService.instance.log(
        action: 'self_approval_setting_changed',
        schoolId: record.id,
        schoolName: record.name,
        detail: value ? 'enabled' : 'disabled',
      );
    } catch (_) {}
    return cloud;
  }

  Future<PlatformSchoolCloudResult> setStatus(
    String schoolId,
    SchoolLifecycleStatus status, {
    bool preferPlatformCloud = false,
  }) async {
    final record = lookup(schoolId);
    if (record == null) {
      return const PlatformSchoolCloudResult(
        ok: false,
        errorCode: 'not_found',
        errorMessage: 'School not found locally.',
      );
    }
    record.status = status;
    final cloud = await updateSchool(
      record,
      preferPlatformCloud: preferPlatformCloud,
    );
    try {
      await PlatformAuditLogService.instance.log(
        action: 'status_changed',
        schoolId: record.id,
        schoolName: record.name,
        detail: status.name,
      );
    } catch (_) {}
    return cloud;
  }

  Future<PlatformSchoolCloudResult> setSubscriptionExpiry(
    String schoolId,
    DateTime? expiry, {
    bool preferPlatformCloud = false,
  }) async {
    final record = lookup(schoolId);
    if (record == null) {
      return const PlatformSchoolCloudResult(
        ok: false,
        errorCode: 'not_found',
        errorMessage: 'School not found locally.',
      );
    }
    record.subscriptionExpiresAt = expiry;
    final cloud = await updateSchool(
      record,
      preferPlatformCloud: preferPlatformCloud,
    );
    try {
      await PlatformAuditLogService.instance.log(
        action: 'subscription_set',
        schoolId: record.id,
        schoolName: record.name,
        detail: expiry?.toIso8601String(),
      );
    } catch (_) {}
    return cloud;
  }

  Future<PlatformSchoolCloudResult> renewSubscription(
    String schoolId, {
    required int days,
    bool preferPlatformCloud = false,
  }) async {
    final record = lookup(schoolId);
    if (record == null) {
      return const PlatformSchoolCloudResult(
        ok: false,
        errorCode: 'not_found',
        errorMessage: 'School not found locally.',
      );
    }
    final base = record.subscriptionExpiresAt;
    final now = DateTime.now();
    final start = (base != null && base.isAfter(now)) ? base : now;
    record.subscriptionExpiresAt = start.add(Duration(days: days));
    record.status = SchoolLifecycleStatus.active;
    final cloud = await updateSchool(
      record,
      preferPlatformCloud: preferPlatformCloud,
    );
    try {
      await PlatformAuditLogService.instance.log(
        action: 'subscription_renewed',
        schoolId: record.id,
        schoolName: record.name,
        detail: '+$days days',
      );
    } catch (_) {}
    return cloud;
  }

  Future<PlatformSchoolCloudResult> removeSchool(String schoolId) async {
    final id = schoolId.trim().toUpperCase();
    final record = lookup(id);
    final cloud =
        await PlatformSchoolsCloudService.instance.deleteSchoolInCloud(id);
    if (!cloud.ok) return cloud;
    await SchoolLogoService.instance.deleteLogo(id);
    _schools.removeWhere((s) => s.id.toUpperCase() == id);
    await _persist(pushCloud: false);
    if (record != null) {
      await PlatformAuditLogService.instance.log(
        action: 'school_deleted',
        schoolId: record.id,
        schoolName: record.name,
      );
    }
    return cloud;
  }

  Future<PlatformSchoolCloudResult> setSchoolLogo(
    String schoolId, {
    String? localPath,
    String? remoteUrl,
    SchoolLogoStyle? style,
  }) async {
    final record = lookup(schoolId);
    if (record == null) {
      return const PlatformSchoolCloudResult(
        ok: false,
        errorCode: 'not_found',
        errorMessage: 'School not found locally.',
      );
    }
    final resolvedStyle = style ?? record.logoStyle;
    if (resolvedStyle == SchoolLogoStyle.circular) {
      if (localPath != null) record.identityLogoPath = localPath;
      if (remoteUrl != null) record.identityLogoUrl = remoteUrl;
    } else {
      if (localPath != null) record.logoPath = localPath;
      if (remoteUrl != null) record.logoUrl = remoteUrl;
    }
    record.logoStyle = resolvedStyle;
    try {
      SchoolSplashBrand.remember(
        schoolId: record.id,
        name: record.name,
        style: record.logoStyle,
        jpegBytes: WebAttachmentCache.instance.read(
              SchoolLogoService.cacheKey(record.id, record.logoStyle),
            ) ??
            WebAttachmentCache.instance.read(record.displayLogoPath),
        logoUrl: SchoolLogoService.displayUrlFor(
          record.id,
          storedUrl: record.displayLogoUrl,
          style: record.logoStyle,
        ),
      );
    } catch (_) {}
    final cloud = await updateSchool(record, preferPlatformCloud: true);
    try {
      await LoginPrefsService.instance.rememberSchoolBrand(
        schoolId: record.id,
        name: record.name,
        logoUrl: SchoolLogoService.displayUrlFor(
          record.id,
          storedUrl: record.displayLogoUrl,
          style: record.logoStyle,
        ),
        logoPath: record.displayLogoPath,
        logoStyle: record.logoStyle,
      );
    } catch (_) {}
    try {
      await PlatformAuditLogService.instance.log(
        action: 'logo_updated',
        schoolId: record.id,
        schoolName: record.name,
        detail: resolvedStyle.label,
      );
    } catch (_) {}
    return cloud;
  }

  Future<PlatformSchoolCloudResult> clearSchoolLogo(String schoolId) async {
    await SchoolLogoService.instance.deleteLogo(schoolId);
    final record = lookup(schoolId);
    if (record == null) {
      return const PlatformSchoolCloudResult(
        ok: false,
        errorCode: 'not_found',
        errorMessage: 'School not found locally.',
      );
    }
    record.logoPath = null;
    record.logoUrl = null;
    record.identityLogoPath = null;
    record.identityLogoUrl = null;
    final cloud = await updateSchool(record, preferPlatformCloud: true);
    try {
      await PlatformAuditLogService.instance.log(
        action: 'logo_removed',
        schoolId: record.id,
        schoolName: record.name,
      );
    } catch (_) {}
    return cloud;
  }

  Future<PlatformSchoolCloudResult> setSchoolMark(
    String schoolId, {
    required SchoolMarkKind kind,
    String? localPath,
    required String storedUrl,
  }) async {
    final record = lookup(schoolId);
    if (record == null) {
      return const PlatformSchoolCloudResult(
        ok: false,
        errorCode: 'not_found',
        errorMessage: 'School not found locally.',
      );
    }
    final next = kind == SchoolMarkKind.stamp
        ? record.copyWith(stampPath: localPath, stampUrl: storedUrl)
        : record.copyWith(
            principalSignaturePath: localPath,
            principalSignatureUrl: storedUrl,
          );
    final cloud = await updateSchool(next, preferPlatformCloud: true);
    try {
      await PlatformAuditLogService.instance.log(
        action: kind == SchoolMarkKind.stamp
            ? 'stamp_updated'
            : 'signature_updated',
        schoolId: record.id,
        schoolName: record.name,
        detail: kind.fileName,
      );
    } catch (_) {}
    return cloud;
  }

  Future<PlatformSchoolCloudResult> clearSchoolMark(
    String schoolId,
    SchoolMarkKind kind,
  ) async {
    final record = lookup(schoolId);
    if (record == null) {
      return const PlatformSchoolCloudResult(
        ok: false,
        errorCode: 'not_found',
        errorMessage: 'School not found locally.',
      );
    }
    SchoolMarkService.instance.forget(schoolId, kind);
    final next = kind == SchoolMarkKind.stamp
        ? record.copyWith(clearStamp: true)
        : record.copyWith(clearPrincipalSignature: true);
    final cloud = await updateSchool(next, preferPlatformCloud: true);
    try {
      await PlatformAuditLogService.instance.log(
        action: kind == SchoolMarkKind.stamp
            ? 'stamp_removed'
            : 'signature_removed',
        schoolId: record.id,
        schoolName: record.name,
      );
    } catch (_) {}
    return cloud;
  }

  Future<void> setContractedSeats(String schoolId, int? seats) async {
    final record = lookup(schoolId);
    if (record == null) return;
    record.contractedSeats = seats;
    await updateSchool(record);
  }

  List<String> sectionsForSchool(String? schoolId) {
    return lookup(schoolId)?.sections ?? [];
  }

  List<String> sectionLabelsForGrade(String? schoolId, String grade) {
    if (schoolId == null) return [];
    final g = grade.trim();
    if (g.isEmpty) return [];
    final labels = <String>{};
    for (final className in lookup(schoolId)?.sections ?? const <String>[]) {
      final label = StudentRegistryService.sectionLabelForGrade(className, g);
      if (label != null && label.isNotEmpty) labels.add(label);
    }
    return labels.toList();
  }

  Future<bool> addSectionForGrade({
    required String schoolId,
    required String grade,
    required String section,
  }) async {
    final record = lookup(schoolId);
    if (record == null) return false;
    final className = StudentRegistryService.buildClassName(grade, section);
    final sections = List<String>.from(record.sections);
    if (sections.any(
      (stored) => StudentRegistryService.classNamesMatch(stored, className),
    )) {
      return true;
    }
    sections.add(className);
    await updateSchool(record.copyWith(sections: sections));
    return true;
  }

  Future<bool> removeSectionForGrade({
    required String schoolId,
    required String grade,
    required String section,
  }) async {
    final record = lookup(schoolId);
    if (record == null) return false;
    final className = StudentRegistryService.buildClassName(grade, section);
    final g = grade.trim();
    final label = section.trim();
    final sections = List<String>.from(record.sections);
    final before = sections.length;
    sections.removeWhere((stored) {
      final raw = stored.trim();
      if (raw.isEmpty) return false;
      if (StudentRegistryService.classNamesMatch(raw, className)) return true;
      if (raw.toLowerCase() == label.toLowerCase()) return true;
      final storedLabel = StudentRegistryService.sectionLabelForGrade(raw, g);
      return storedLabel != null &&
          storedLabel.toLowerCase() == label.toLowerCase();
    });
    if (sections.length == before) return false;
    await updateSchool(record.copyWith(sections: sections));
    return true;
  }
}
