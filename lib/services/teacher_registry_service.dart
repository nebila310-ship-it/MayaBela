import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'package:mayabela/constants/school_subjects.dart';
import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/demo_content.dart';
import 'package:mayabela/services/persistence/teacher_persistence_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/staff_registry_notifier.dart';
import 'package:mayabela/services/student_registry_service.dart';

import 'package:mayabela/utils/phone_utils.dart';
import 'package:mayabela/utils/short_registry_id.dart';

class AdminTeacherRecord {
  AdminTeacherRecord({
    required this.teacherId,
    required this.fullName,
    String? subject,
    List<String>? subjects,
    required this.assignedClass,
    required this.schoolId,
    this.campus = 'Main Campus',
    this.email,
    this.phone,
    this.employeeId,
    this.roles = const [TeacherStaffRole.subjectTeacher],
    this.loginUsername,
    this.mustChangePassword = false,
    this.isActive = true,
    this.photoPath,
    this.initialPassword,
    this.classAssignments = const [],
    this.staffRoles = const [],
  }) : subjects = subjects != null
           ? List<String>.from(subjects)
           : (subject != null && subject.trim().isNotEmpty
                 ? [subject.trim()]
                 : const []);

  final String teacherId;
  final String fullName;
  final List<String> subjects;
  final String assignedClass;
  final String schoolId;
  final String campus;
  final String? email;
  final String? phone;
  final String? employeeId;
  final List<TeacherStaffRole> roles;
  final String? loginUsername;
  final bool mustChangePassword;
  final bool isActive;
  final String? photoPath;
  final String? initialPassword;
  final List<TeacherClassAssignment> classAssignments;

  /// RBAC staff role keys (StaffRoles.*) mirrored from the auth account for
  /// display in staff lists. The auth account is the source of truth.
  final List<String> staffRoles;

  String get subject => subjects.isEmpty ? '' : subjects.join(', ');

  List<String> get assignedClassNames {
    final names = <String>{};
    for (final part in assignedClass.split(',')) {
      final trimmed = part.trim();
      if (trimmed.isNotEmpty) names.add(trimmed);
    }
    for (final assignment in classAssignments) {
      final trimmed = assignment.className.trim();
      if (trimmed.isNotEmpty) names.add(trimmed);
    }
    return names.toList();
  }

  Map<String, dynamic> toMap() => {
    'teacherId': teacherId,
    'fullName': fullName,
    'subjects': subjects,
    'assignedClass': assignedClass,
    'assignedClassNames': assignedClassNames,
    'schoolId': schoolId,
    'campus': campus,
    if (email != null) 'email': email,
    if (phone != null) 'phone': phone,
    if (employeeId != null) 'employeeId': employeeId,
    'roles': roles.map((role) => role.name).toList(),
    if (loginUsername != null) 'loginUsername': loginUsername,
    'mustChangePassword': mustChangePassword,
    'isActive': isActive,
    if (photoPath != null) 'photoPath': photoPath,
    if (initialPassword != null) 'initialPassword': initialPassword,
    'classAssignments': classAssignments
        .map((assignment) => assignment.toMap())
        .toList(),
    if (staffRoles.isNotEmpty) 'staffRoles': staffRoles,
  };

  factory AdminTeacherRecord.fromMap(Map<String, dynamic> map) {
    final rawRoles = map['roles'] as List?;
    final roles = rawRoles == null
        ? const [TeacherStaffRole.subjectTeacher]
        : rawRoles
              .map((role) => role.toString())
              .map(
                (name) => TeacherStaffRole.values.firstWhere(
                  (role) => role.name == name,
                  orElse: () => TeacherStaffRole.subjectTeacher,
                ),
              )
              .toList();
    final rawSubjects = map['subjects'] as List?;
    final subjects = rawSubjects == null
        ? const <String>[]
        : rawSubjects.map((item) => item.toString()).toList();
    final assignedClass = assignedClassFromPersisted(map);
    final classAssignments = classAssignmentsFromPersisted(
      map,
      roles: roles,
      assignedClass: assignedClass,
    );

    return AdminTeacherRecord(
      teacherId: (map['teacherId'] as String? ?? '').trim().toUpperCase(),
      fullName: map['fullName'] as String? ?? '',
      subjects: subjects,
      assignedClass: assignedClass,
      schoolId: (map['schoolId'] as String? ?? '').trim().toUpperCase(),
      campus: map['campus'] as String? ?? 'Main Campus',
      email: map['email'] as String?,
      phone: map['phone'] as String?,
      employeeId: map['employeeId'] as String?,
      roles: roles,
      loginUsername: map['loginUsername'] as String?,
      mustChangePassword: map['mustChangePassword'] as bool? ?? false,
      isActive: map['isActive'] as bool? ?? true,
      photoPath: map['photoPath'] as String?,
      initialPassword: map['initialPassword'] as String?,
      classAssignments: classAssignments,
      staffRoles: StaffRoles.staffRolesFrom(map['staffRoles']),
    );
  }

  /// `assignedClass` plus `assignedClassNames` from a cloud/local row.
  static String assignedClassFromPersisted(Map<String, dynamic> map) {
    final fromField = (map['assignedClass'] ?? map['assigned_class'])
        ?.toString()
        .trim();
    if (fromField != null && fromField.isNotEmpty) return fromField;
    final rawNames = map['assignedClassNames'] ?? map['assigned_class_names'];
    if (rawNames is! List) return '';
    return rawNames
        .map((item) => item.toString().trim())
        .where((item) => item.isNotEmpty)
        .join(', ');
  }

  /// Nested `classAssignments` from JSONB, unioned with legacy class-name strings.
  static List<TeacherClassAssignment> classAssignmentsFromPersisted(
    Map<String, dynamic> map, {
    List<TeacherStaffRole> roles = const [],
    String? assignedClass,
  }) {
    final parsed = <TeacherClassAssignment>[];
    for (final item in _assignmentItems(
      map['classAssignments'] ?? map['class_assignments'],
    )) {
      if (item is! Map) continue;
      final assignment = TeacherClassAssignment.fromMap(
        Map<String, dynamic>.from(item),
      );
      if (assignment.className.trim().isEmpty) continue;
      parsed.add(
        assignment.copyWith(
          className: StudentRegistryService.canonicalClassName(
            assignment.className,
          ),
        ),
      );
    }
    final fromNames = legacyAssignmentsFromClassString(
      assignedClass ?? assignedClassFromPersisted(map),
      roles,
    );
    return unionClassAssignments(parsed, fromNames);
  }

  static List<TeacherClassAssignment> unionClassAssignments(
    List<TeacherClassAssignment> incoming,
    List<TeacherClassAssignment> previous,
  ) {
    final result = <TeacherClassAssignment>[];
    void add(TeacherClassAssignment assignment) {
      final name = StudentRegistryService.canonicalClassName(
        assignment.className,
      );
      if (name.isEmpty) return;
      final index = result.indexWhere(
        (existing) =>
            StudentRegistryService.classNamesMatch(existing.className, name),
      );
      final next = assignment.copyWith(className: name);
      if (index < 0) {
        result.add(next);
      } else if (next.teachingSlots.isNotEmpty &&
          result[index].teachingSlots.isEmpty) {
        result[index] = next;
      }
    }

    for (final assignment in incoming) {
      add(assignment);
    }
    for (final assignment in previous) {
      add(assignment);
    }
    return result;
  }

  static int uniqueClassCount(List<TeacherClassAssignment> assignments) {
    final names = <String>{};
    for (final assignment in assignments) {
      final name = StudentRegistryService.canonicalClassName(
        assignment.className,
      );
      if (name.isNotEmpty) names.add(name.toLowerCase());
    }
    return names.length;
  }

  static Iterable<dynamic> _assignmentItems(Object? raw) {
    if (raw is List) return raw;
    if (raw is Map) return raw.values;
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) return decoded;
        if (decoded is Map) return decoded.values;
      } catch (_) {}
    }
    return const [];
  }

  static List<TeacherClassAssignment> legacyAssignmentsFromClassString(
    String assignedClass,
    List<TeacherStaffRole> roles,
  ) {
    final classes = assignedClass
        .split(',')
        .map((part) => part.trim())
        .where((part) => part.isNotEmpty)
        .toList();
    if (classes.isEmpty) return const [];
    final hasHomeroom = roles.contains(TeacherStaffRole.homeroomTeacher);
    final assignments = <TeacherClassAssignment>[];
    for (final className in classes) {
      assignments.add(
        TeacherClassAssignment(
          className: className,
          role: hasHomeroom
              ? TeacherStaffRole.homeroomTeacher
              : TeacherStaffRole.subjectTeacher,
        ),
      );
    }
    return assignments;
  }

  /// Cloud rows sometimes omit nested assignments or staff roles.
  /// Keep the local copy when the incoming row is poorer.
  static AdminTeacherRecord mergePersisted(
    AdminTeacherRecord incoming,
    AdminTeacherRecord previous,
  ) {
    var next = incoming;
    if (next.staffRoles.isEmpty && previous.staffRoles.isNotEmpty) {
      next = next.copyWith(staffRoles: previous.staffRoles);
    }
    if (previous.classAssignments.isNotEmpty) {
      if (next.classAssignments.isEmpty ||
          uniqueClassCount(next.classAssignments) <
              uniqueClassCount(previous.classAssignments)) {
        next = next.copyWith(
          classAssignments: unionClassAssignments(
            next.classAssignments,
            previous.classAssignments,
          ),
        );
      }
    }
    if (next.assignedClass.trim().isEmpty &&
        previous.assignedClass.trim().isNotEmpty) {
      next = next.copyWith(assignedClass: previous.assignedClass);
    } else if (next.classAssignments.isNotEmpty) {
      final derived = next.classAssignments
          .map((a) => a.className.trim())
          .where((name) => name.isNotEmpty)
          .toSet()
          .join(', ');
      if (derived.isNotEmpty &&
          (next.assignedClass.trim().isEmpty ||
              next.assignedClass.split(',').length <
                  derived.split(',').length)) {
        next = next.copyWith(assignedClass: derived);
      }
    }
    if (next.schoolId.trim().isEmpty && previous.schoolId.trim().isNotEmpty) {
      next = next.copyWith(schoolId: previous.schoolId);
    }
    final incomingPass = incoming.initialPassword?.trim() ?? '';
    final previousPass = previous.initialPassword?.trim() ?? '';
    if (incomingPass.isEmpty && previousPass.isNotEmpty) {
      next = next.copyWith(initialPassword: previous.initialPassword);
    }
    return next;
  }

  AdminTeacherRecord copyWith({
    String? fullName,
    String? subject,
    List<String>? subjects,
    String? assignedClass,
    String? schoolId,
    String? email,
    String? phone,
    String? employeeId,
    String? photoPath,
    String? initialPassword,
    String? loginUsername,
    List<TeacherStaffRole>? roles,
    List<TeacherClassAssignment>? classAssignments,
    bool? isActive,
    String? campus,
    List<String>? staffRoles,
  }) {
    return AdminTeacherRecord(
      teacherId: teacherId,
      fullName: fullName ?? this.fullName,
      subjects:
          subjects ??
          (subject != null
              ? [subject.trim()]
              : List<String>.from(this.subjects)),
      assignedClass: assignedClass ?? this.assignedClass,
      schoolId: schoolId ?? this.schoolId,
      campus: campus ?? this.campus,
      email: email ?? this.email,
      phone: phone ?? this.phone,
      employeeId: employeeId ?? this.employeeId,
      roles: roles ?? this.roles,
      loginUsername: loginUsername ?? this.loginUsername,
      mustChangePassword: mustChangePassword,
      isActive: isActive ?? this.isActive,
      photoPath: photoPath ?? this.photoPath,
      initialPassword: initialPassword ?? this.initialPassword,
      classAssignments: classAssignments ?? this.classAssignments,
      staffRoles: staffRoles ?? List<String>.from(this.staffRoles),
    );
  }
}

class TeacherRegistryService {
  TeacherRegistryService._();
  static final instance = TeacherRegistryService._();

  static bool isRegisteredHomeroom(AdminTeacherRecord teacher) =>
      teacher.roles.contains(TeacherStaffRole.homeroomTeacher);

  static bool isAssignedToClass(AdminTeacherRecord teacher, String className) {
    for (final assignment in teacher.classAssignments) {
      if (StudentRegistryService.classNamesMatch(
        assignment.className,
        className,
      )) {
        return true;
      }
    }
    for (final name in teacher.assignedClassNames) {
      if (StudentRegistryService.classNamesMatch(name, className)) return true;
    }
    return false;
  }

  /// True when this teacher is a homeroom teacher of [className].
  ///
  /// Two (or more) teachers may be homeroom on the same class. Subject-only
  /// rows stay subject even if the teacher is also homeroom elsewhere.
  static bool actsAsHomeroomFor(AdminTeacherRecord teacher, String className) {
    if (!teacher.isActive) return false;
    if (!isAssignedToClass(teacher, className)) return false;
    final matching = [
      for (final assignment in teacher.classAssignments)
        if (StudentRegistryService.classNamesMatch(
          assignment.className,
          className,
        ))
          assignment,
    ];
    if (matching.isNotEmpty) {
      return matching.any(
        (assignment) => assignment.role == TeacherStaffRole.homeroomTeacher,
      );
    }
    return isRegisteredHomeroom(teacher);
  }

  static Iterable<String> homeroomClassNamesFor(AdminTeacherRecord teacher) {
    if (!teacher.isActive) return const [];
    if (teacher.classAssignments.isNotEmpty) {
      return [
        for (final assignment in teacher.classAssignments)
          if (assignment.role == TeacherStaffRole.homeroomTeacher)
            assignment.className,
      ];
    }
    if (isRegisteredHomeroom(teacher)) return teacher.assignedClassNames;
    return const [];
  }

  int _nextId = 1005;
  int _nextSlotId = 1004;

  String generateTeachingSlotId() {
    final existing = [
      for (final t in _teachers)
        for (final a in t.classAssignments)
          for (final slot in a.teachingSlots) slot.slotId,
    ];
    final id = ShortRegistryId.allocate(
      prefix: 'STA',
      existingIds: existing,
      isTaken: existing.contains,
      persistedNext: _nextSlotId,
    );
    _nextSlotId = (ShortRegistryId.parseNumber(id) ?? _nextSlotId) + 1;
    return id;
  }

  /// Builds teaching slots with stable subject ids for a class row.
  List<SubjectTeachingSlot> buildTeachingSlots(
    Iterable<String> subjectNames, {
    List<SubjectTeachingSlot>? existing,
  }) {
    final preserved = <String, SubjectTeachingSlot>{
      for (final slot in existing ?? const <SubjectTeachingSlot>[])
        slot.subjectName.toLowerCase(): slot,
    };
    final slots = <SubjectTeachingSlot>[];
    for (final rawName in subjectNames) {
      final name = rawName.trim();
      if (name.isEmpty) continue;
      final kept = preserved[name.toLowerCase()];
      if (kept != null) {
        slots.add(kept);
        continue;
      }
      slots.add(
        SubjectTeachingSlot(
          slotId: generateTeachingSlotId(),
          subjectId: SchoolSubjects.resolveSubjectId(name),
          subjectName: name,
        ),
      );
    }
    return slots;
  }

  static List<String> subjectsFromAssignments(
    List<TeacherClassAssignment> assignments,
  ) {
    final names = <String>{};
    for (final assignment in assignments) {
      names.addAll(assignment.subjectNames);
    }
    return names.toList()..sort();
  }

  final List<AdminTeacherRecord> _teachers = kDebugMode
      ? [
          AdminTeacherRecord(
            teacherId: 'TCH-1001',
            fullName: 'Miss Belen',
            subject: 'Mathematics',
            assignedClass: 'Grade 4A, Grade 5B',
            schoolId: 'TB-001',
            email: 'belen@mayaschool.et',
            phone: '0911223344',
            employeeId: 'EMP-001',
            roles: [
              TeacherStaffRole.homeroomTeacher,
              TeacherStaffRole.subjectTeacher,
            ],
            loginUsername: 'teacher',
            classAssignments: const [
              TeacherClassAssignment(
                className: 'Grade 4A',
                role: TeacherStaffRole.homeroomTeacher,
              ),
              TeacherClassAssignment(
                className: 'Grade 5B',
                role: TeacherStaffRole.subjectTeacher,
                teachingSlots: [
                  SubjectTeachingSlot(
                    slotId: 'STA-1001',
                    subjectId: 'SUB-MATH',
                    subjectName: 'Mathematics',
                  ),
                ],
              ),
            ],
          ),
          AdminTeacherRecord(
            teacherId: 'TCH-1002',
            fullName: 'Mr. Samuel',
            subject: 'English',
            assignedClass: 'Grade 2C',
            schoolId: 'TB-001',
            email: 'samuel@mayaschool.et',
            phone: '0911334455',
            employeeId: 'EMP-002',
            roles: [TeacherStaffRole.homeroomTeacher],
            loginUsername: 'samuel',
            classAssignments: const [
              TeacherClassAssignment(
                className: 'Grade 2C',
                role: TeacherStaffRole.homeroomTeacher,
              ),
            ],
          ),
          AdminTeacherRecord(
            teacherId: 'TCH-1003',
            fullName: 'Miss Hana',
            subject: 'Science',
            assignedClass: 'Grade 4A',
            schoolId: 'TB-001',
            email: 'hana@mayaschool.et',
            phone: '0911445566',
            employeeId: 'EMP-003',
            roles: [TeacherStaffRole.subjectTeacher],
            classAssignments: const [
              TeacherClassAssignment(
                className: 'Grade 4A',
                role: TeacherStaffRole.subjectTeacher,
                teachingSlots: [
                  SubjectTeachingSlot(
                    slotId: 'STA-1002',
                    subjectId: 'SUB-SCI',
                    subjectName: 'Science',
                  ),
                ],
              ),
            ],
          ),
          AdminTeacherRecord(
            teacherId: 'TCH-1004',
            fullName: 'Mr. Tadesse',
            subject: 'Amharic',
            assignedClass: 'Grade 5B',
            schoolId: 'TB-001',
            employeeId: 'EMP-004',
            roles: [TeacherStaffRole.subjectTeacher],
            classAssignments: const [
              TeacherClassAssignment(
                className: 'Grade 5B',
                role: TeacherStaffRole.subjectTeacher,
                teachingSlots: [
                  SubjectTeachingSlot(
                    slotId: 'STA-1003',
                    subjectId: 'SUB-AMH',
                    subjectName: 'Amharic',
                  ),
                ],
              ),
            ],
          ),
        ]
      : [];

  /// Built-in sample staff, including a copy that was saved onto a real school.
  static bool isBuiltInDemoTeacher(AdminTeacherRecord teacher) {
    return DemoContent.isSampleTeacher(
      teacherId: teacher.teacherId,
      fullName: teacher.fullName,
      schoolId: teacher.schoolId,
      email: teacher.email,
      phone: teacher.phone,
      loginUsername: teacher.loginUsername,
    );
  }

  AdminTeacherRecord? lookupByPhone(String phone, {String? schoolId}) {
    final matches = _teachers
        .where((t) => t.isActive && PhoneUtils.matches(t.phone, phone))
        .toList();
    return _preferSchool(matches, schoolId);
  }

  /// Resolves the staff record for a logged-in teacher account.
  AdminTeacherRecord? resolveForAuthUser({
    String? linkedTeacherId,
    String? username,
    String? phone,
    String? schoolId,
  }) {
    if (linkedTeacherId != null && linkedTeacherId.trim().isNotEmpty) {
      final byId = lookupById(linkedTeacherId, schoolId: schoolId);
      if (byId != null) return byId;
    }
    if (username != null && username.trim().isNotEmpty) {
      final byLogin = lookupByLoginUsername(username, schoolId: schoolId);
      if (byLogin != null) return byLogin;
    }
    if (phone != null && phone.trim().isNotEmpty) {
      return lookupByPhone(phone, schoolId: schoolId);
    }
    return null;
  }

  AdminTeacherRecord? lookupById(String teacherId, {String? schoolId}) {
    return _lookupById(teacherId, schoolId: schoolId, activeOnly: true);
  }

  /// Active or inactive — used when freeing a deleted staff phone.
  AdminTeacherRecord? lookupAnyById(String teacherId, {String? schoolId}) {
    return _lookupById(teacherId, schoolId: schoolId, activeOnly: false);
  }

  AdminTeacherRecord? lookupByName(String fullName, {String? schoolId}) {
    final name = fullName.trim().toLowerCase();
    if (name.isEmpty) return null;
    final matches = _teachers
        .where((t) => t.isActive && t.fullName.trim().toLowerCase() == name)
        .toList();
    return _preferSchool(matches, schoolId);
  }

  AdminTeacherRecord? lookupByLoginUsername(
    String username, {
    String? schoolId,
  }) {
    final lower = username.trim().toLowerCase();
    if (lower.isEmpty) return null;
    final matches = _teachers
        .where((t) => t.isActive && t.loginUsername?.toLowerCase() == lower)
        .toList();
    return _preferSchool(matches, schoolId);
  }

  AdminTeacherRecord? _lookupById(
    String teacherId, {
    String? schoolId,
    required bool activeOnly,
  }) {
    final id = teacherId.trim().toUpperCase();
    final matches = _teachers
        .where((t) => t.teacherId == id && (!activeOnly || t.isActive))
        .toList();
    return _preferSchool(matches, schoolId);
  }

  AdminTeacherRecord? _preferSchool(
    List<AdminTeacherRecord> matches,
    String? schoolId,
  ) {
    if (matches.isEmpty) return null;
    final sid = AuthService.scopedSchoolId(schoolId);
    if (sid != null) {
      for (final teacher in matches) {
        if (teacher.schoolId.toUpperCase() == sid) return teacher;
      }
      return null;
    }
    return matches.length == 1 ? matches.first : null;
  }

  List<AdminTeacherRecord> getAllTeachers() =>
      List.unmodifiable(_teachers.where((t) => t.isActive));

  /// Active and inactive — used when freeing phones / auditing deletions.
  List<AdminTeacherRecord> allTeachersIncludingInactive() =>
      List.unmodifiable(_teachers);

  List<AdminTeacherRecord> teachersForSchool(
    String schoolId, {
    bool includeInactive = false,
  }) {
    final id = schoolId.trim().toUpperCase();
    return _teachers
        .where(
          (t) =>
              t.schoolId.toUpperCase() == id &&
              (includeInactive || t.isActive) &&
              !(id != DemoContent.schoolId && isBuiltInDemoTeacher(t)),
        )
        .toList();
  }

  void _replace(AdminTeacherRecord updated) {
    final idx = _indexOfPersistedTeacher(updated);
    if (idx >= 0) _teachers[idx] = updated;
  }

  void updatePhoto(String teacherId, String photoPath, {bool persist = true}) {
    final existing = lookupById(teacherId);
    if (existing == null) return;
    if (existing.photoPath == photoPath) return;
    _replace(existing.copyWith(photoPath: photoPath));
    StaffRegistryNotifier.instance.notifyChanged();
    if (persist) {
      unawaited(
        TeacherPersistenceService.instance.saveRegistryFromService(
          syncTeacherId: teacherId,
          pushCloud: true,
        ),
      );
    }
  }

  void saveCredentials({
    required String teacherId,
    required String initialPassword,
    String? loginUsername,
  }) {
    final existing = lookupById(teacherId);
    if (existing == null) return;
    final pass = initialPassword.trim();
    if (pass.isEmpty) return;
    _replace(
      existing.copyWith(
        initialPassword: pass,
        loginUsername: loginUsername ?? existing.loginUsername,
      ),
    );
  }

  void updateTeacher(AdminTeacherRecord updated) {
    _replace(updated);
  }

  void transferTeacherClass({
    required String teacherId,
    required String fromClassName,
    required String toClassName,
  }) {
    final teacher = lookupById(teacherId);
    if (teacher == null) return;
    final from = fromClassName.trim();
    final to = toClassName.trim();
    if (from.isEmpty || to.isEmpty || from == to) return;

    final assignments = teacher.classAssignments
        .map(
          (a) => a.className == from
              ? TeacherClassAssignment(className: to, role: a.role)
              : a,
        )
        .toList();

    final classNames = teacher.assignedClass
        .split(',')
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .map((c) => c == from ? to : c)
        .toSet()
        .toList();

    _replace(
      teacher.copyWith(
        assignedClass: classNames.join(', '),
        classAssignments: assignments,
      ),
    );
  }

  void transferTeacherCampus({
    required String teacherId,
    required String toCampus,
  }) {
    final teacher = lookupById(teacherId);
    if (teacher == null) return;
    _replace(teacher.copyWith(campus: toCampus.trim()));
  }

  /// Bulk campus rename for a school. Caller persists the registry.
  int reassignCampusForSchool(
    String schoolId, {
    required String from,
    required String to,
  }) {
    final sid = schoolId.trim().toUpperCase();
    var count = 0;
    for (var i = 0; i < _teachers.length; i++) {
      final teacher = _teachers[i];
      if (teacher.schoolId.toUpperCase() == sid && teacher.campus == from) {
        _teachers[i] = teacher.copyWith(campus: to);
        count++;
      }
    }
    return count;
  }

  List<String> homeroomClassesFor(String teacherId) {
    final id = teacherId.trim().toUpperCase();
    final classes = <String>{};
    final teacher = lookupById(id);
    if (teacher != null) {
      classes.addAll(homeroomClassNamesFor(teacher));
    }
    classes.addAll(SchoolDataService.instance.homeroomClassNamesForTeacher(id));
    final list = classes.toList()..sort();
    return list;
  }

  /// Same teacher list as Staff → Teachers tab. Empty when no school is set.
  List<AdminTeacherRecord> staffTeachersForSchool(String? schoolId) {
    return visibleTeachers(schoolId: schoolId);
  }

  /// Teachers the signed-in school may see. Empty when no school is in session.
  List<AdminTeacherRecord> visibleTeachers({
    String? schoolId,
    bool includeInactive = false,
  }) {
    final sid = AuthService.scopedSchoolId(schoolId);
    if (sid == null) return const [];
    return teachersForSchool(sid, includeInactive: includeInactive);
  }

  /// Classroom teachers only. Administration staff with a role are listed on
  /// the staff directory, so the Teachers count must leave them out.
  List<AdminTeacherRecord> visibleClassroomTeachers({String? schoolId}) {
    return visibleTeachers(
      schoolId: schoolId,
    ).where((t) => recoveredStaffRolesFor(t).isEmpty).toList();
  }

  /// Staff holding an administration role, as listed on the staff directory.
  List<AdminTeacherRecord> visibleAdministrationStaff({String? schoolId}) {
    return visibleTeachers(
      schoolId: schoolId,
    ).where((t) => recoveredStaffRolesFor(t).isNotEmpty).toList();
  }

  /// Put staffRoles back when a cloud pull arrived without them.
  ///
  /// Login used to overwrite the directory with rows that omitted roles, so
  /// every Principal / GM showed up as a classroom teacher. Recover from the
  /// login account or from the role prefix on the staff id (`GM-10001`).
  bool restoreMissingStaffRoles({String? schoolId}) {
    final sid = (schoolId ?? AuthService.scopedSchoolId(schoolId) ?? '')
        .trim()
        .toUpperCase();
    var changed = false;
    for (var i = 0; i < _teachers.length; i++) {
      final teacher = _teachers[i];
      if (sid.isNotEmpty && teacher.schoolId.toUpperCase() != sid) continue;
      if (teacher.staffRoles.isNotEmpty) continue;
      final recovered = recoveredStaffRolesFor(teacher);
      if (recovered.isEmpty) continue;
      _teachers[i] = teacher.copyWith(staffRoles: recovered);
      final account = AuthService.findUserForTeacher(teacher);
      if (account != null && account.staffRoles.isEmpty) {
        account.staffRoles = List<String>.from(recovered);
        AuthService.mergePersistedUser(account);
      }
      changed = true;
    }
    return changed;
  }

  static List<String> recoveredStaffRolesFor(AdminTeacherRecord teacher) {
    if (teacher.staffRoles.isNotEmpty) {
      return List<String>.from(teacher.staffRoles);
    }
    final account = AuthService.findUserForTeacher(teacher);
    if (account != null && account.staffRoles.isNotEmpty) {
      return List<String>.from(account.staffRoles);
    }
    final inferred = StaffRoles.roleKeyFromTeacherId(teacher.teacherId);
    if (inferred == null) return const [];
    return [inferred];
  }

  void assignHomeroomClass(String teacherId, String className) {
    final teacher = lookupById(teacherId);
    if (teacher == null) return;
    final assignments = List<TeacherClassAssignment>.from(
      teacher.classAssignments,
    );
    assignments.removeWhere(
      (a) =>
          StudentRegistryService.classNamesMatch(a.className, className) &&
          a.role == TeacherStaffRole.homeroomTeacher,
    );
    assignments.add(
      TeacherClassAssignment(
        className: className,
        role: TeacherStaffRole.homeroomTeacher,
      ),
    );
    _replace(teacher.copyWith(classAssignments: assignments));
  }

  bool deactivateTeacher(String teacherId) {
    final existing = lookupAnyById(teacherId);
    if (existing == null) return false;
    _replace(existing.copyWith(isActive: false));
    return true;
  }

  void removeTeacher(String teacherId, {String? schoolId}) {
    final existing = lookupAnyById(teacherId, schoolId: schoolId);
    if (existing == null) return;
    final idx = _indexOfPersistedTeacher(existing);
    if (idx >= 0) _teachers.removeAt(idx);
  }

  AdminTeacherRecord addTeacher({
    required String schoolId,
    required String fullName,
    required String email,
    required String phone,
    String? employeeId,
    String? subject,
    List<String>? subjects,
    required String assignedClass,
    required List<TeacherStaffRole> roles,
    required String loginUsername,
    String? initialPassword,
    String? photoPath,
    List<TeacherClassAssignment> classAssignments = const [],
    String? campus,
    List<String> staffRoles = const [],
  }) {
    final record = AdminTeacherRecord(
      teacherId: _allocateTeacherId(staffRoles: staffRoles),
      fullName: fullName.trim(),
      subject: subject?.trim(),
      subjects: subjects,
      assignedClass: assignedClass.trim(),
      schoolId: schoolId.trim().toUpperCase(),
      email: email.trim().isEmpty ? null : email.trim(),
      phone: phone.trim(),
      employeeId: employeeId?.trim().isEmpty ?? true
          ? null
          : employeeId!.trim(),
      roles: roles,
      loginUsername: loginUsername.trim().toLowerCase(),
      mustChangePassword: true,
      initialPassword: initialPassword,
      photoPath: photoPath,
      classAssignments: classAssignments,
      campus: campus == null || campus.trim().isEmpty
          ? 'Main Campus'
          : campus.trim(),
      staffRoles: staffRoles,
    );
    _teachers.add(record);
    return record;
  }

  List<AdminTeacherRecord> registrySnapshot() => List.unmodifiable(_teachers);

  int get nextTeacherIdCounter => _nextId;

  /// Role-based ids: `TCH-0001` (classroom) or `QA-0001` / `HR-0001` …
  /// (administration staff). Always four digits.
  String _allocateTeacherId({List<String> staffRoles = const []}) {
    final prefix = staffRoles.isEmpty
        ? 'TCH'
        : StaffRoles.idPrefixFor(staffRoles.first);
    final id = ShortRegistryId.allocate(
      prefix: prefix,
      existingIds: _teachers.map((t) => t.teacherId),
      isTaken: _teacherIdTakenAnywhere,
    );
    _nextId = (ShortRegistryId.parseNumber(id) ?? 0) + 1;
    return id;
  }

  /// Returns true when a cloud/local row was poorer than the in-memory copy
  /// and assignments or roles were kept from the previous record.
  bool applyPersistedTeachers(
    List<AdminTeacherRecord> teachers, {
    int? nextId,
  }) {
    final incoming = teachers.where((t) {
      if (!isBuiltInDemoTeacher(t)) return true;
      final school = t.schoolId.trim().toUpperCase();
      return school.isEmpty || school == DemoContent.schoolId;
    }).toList();
    var healed = false;
    for (final teacher in incoming) {
      final index = _indexOfPersistedTeacher(teacher);
      if (index >= 0) {
        final previous = _teachers[index];
        final merged = AdminTeacherRecord.mergePersisted(teacher, previous);
        _teachers[index] = merged;
        if (merged.classAssignments.length != teacher.classAssignments.length ||
            merged.assignedClass != teacher.assignedClass ||
            merged.staffRoles.length != teacher.staffRoles.length) {
          healed = true;
        }
      } else {
        _teachers.add(teacher);
      }
    }
    final clamped = ShortRegistryId.clampCounter(nextId, fallback: _nextId);
    if (clamped > _nextId) {
      _nextId = clamped;
    }
    StaffRegistryNotifier.instance.notifyChanged();
    return healed;
  }

  /// Merge key is teacher id + school — same `TCH-0001` at two schools
  /// stays two records.
  int _indexOfPersistedTeacher(AdminTeacherRecord record) {
    final id = record.teacherId.trim().toUpperCase();
    final sid = record.schoolId.trim().toUpperCase();
    if (id.isEmpty || sid.isEmpty) return -1;
    for (var i = 0; i < _teachers.length; i++) {
      final teacher = _teachers[i];
      if (teacher.teacherId.trim().toUpperCase() == id &&
          teacher.schoolId.toUpperCase() == sid) {
        return i;
      }
    }
    return -1;
  }

  bool _teacherIdTakenAnywhere(String teacherId) {
    final id = teacherId.trim().toUpperCase();
    return _teachers.any((t) => t.teacherId.trim().toUpperCase() == id);
  }
}
