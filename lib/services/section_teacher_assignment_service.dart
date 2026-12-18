import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/services/class_structure_service.dart';
import 'package:mayabela/services/persistence/cloud_save_honesty.dart';
import 'package:mayabela/services/persistence/teacher_persistence_service.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

/// Section-centric teacher assignment (Academic Management).
/// Does not replace the teacher-profile "Assign classes" editor — it writes
/// the same [TeacherClassAssignment] data from the section side.
class SectionTeacherAssignmentService {
  SectionTeacherAssignmentService._();
  static final instance = SectionTeacherAssignmentService._();

  AdminTeacherRecord? _withDerivedFields(
    AdminTeacherRecord teacher,
    List<TeacherClassAssignment> assignments,
  ) {
    final assignedClass =
        assignments.map((a) => a.className).toSet().join(', ');
    final roles = assignments.map((a) => a.role).toSet().toList();
    final derived =
        TeacherRegistryService.subjectsFromAssignments(assignments);
    return teacher.copyWith(
      classAssignments: assignments,
      assignedClass: assignedClass,
      roles: roles.isEmpty ? teacher.roles : roles,
      subjects: derived.isNotEmpty ? derived : teacher.subjects,
    );
  }

  Future<CloudSaveOutcome> _commit(
    AdminTeacherRecord updated, {
    Iterable<String> previousClassNames = const [],
  }) async {
    TeacherRegistryService.instance.updateTeacher(updated);
    SchoolDataService.instance.setTeacherAssignmentsFromRegistry(updated);
    final outcome = await TeacherPersistenceService.instance
        .saveClassAssignments(updated);
    await ClassStructureService.instance.syncAfterTeacherAssignments(
      previousClassNames: previousClassNames,
      nextClassNames: updated.classAssignments.map((a) => a.className),
    );
    return outcome;
  }

  /// Sets (or clears) the single homeroom teacher for [className].
  Future<CloudSaveOutcome> setHomeroomTeacher({
    required String className,
    required String? teacherId,
  }) async {
    final targetClass = StudentRegistryService.canonicalClassName(className);
    if (targetClass.isEmpty) return CloudSaveOutcome.synced;

    var outcome = CloudSaveOutcome.synced;
    // Clear existing HR rows for this class on every teacher.
    for (final teacher in TeacherRegistryService.instance.visibleTeachers()) {
      final before = teacher.classAssignments.length;
      final next = teacher.classAssignments
          .where(
            (a) =>
                !(_sameClass(a.className, targetClass) &&
                    a.role == TeacherStaffRole.homeroomTeacher),
          )
          .toList();
      if (next.length != before) {
        final updated = _withDerivedFields(teacher, next);
        if (updated != null) outcome = await _commit(updated);
      }
    }

    final id = teacherId?.trim().toUpperCase();
    if (id == null || id.isEmpty) {
      SchoolDataService.instance.syncEnrollmentFromRegistry();
      return outcome;
    }

    final teacher = TeacherRegistryService.instance.lookupById(id);
    if (teacher == null) return outcome;

    final assignments = List<TeacherClassAssignment>.from(
      teacher.classAssignments,
    )..removeWhere(
        (a) =>
            _sameClass(a.className, targetClass) &&
            a.role == TeacherStaffRole.homeroomTeacher,
      );
    // Keep any existing subject row for this class; add HR row.
    final existingSubjects = assignments
        .where((a) => _sameClass(a.className, targetClass))
        .expand((a) => a.teachingSlots)
        .toList();
    assignments.add(
      TeacherClassAssignment(
        className: targetClass,
        role: TeacherStaffRole.homeroomTeacher,
        teachingSlots: existingSubjects,
      ),
    );
    // If there was a separate ST row, drop duplicate className ST when HR
    // already carries subjects — keep both HR + ST if ST has distinct slots.
    // Prefer one HR row; leave ST rows for other subject teachers only.
    final updated = _withDerivedFields(teacher, assignments);
    if (updated != null) outcome = await _commit(updated);

    SchoolDataService.instance.assignHomeroomTeacherForClass(
      className: targetClass,
      teacherId: id,
    );
    return outcome;
  }

  /// Adds or updates a subject-teacher assignment for [className].
  Future<CloudSaveOutcome> upsertSubjectTeacher({
    required String className,
    required String teacherId,
    required List<String> subjects,
  }) async {
    final targetClass = StudentRegistryService.canonicalClassName(className);
    final id = teacherId.trim().toUpperCase();
    if (targetClass.isEmpty || id.isEmpty) return CloudSaveOutcome.synced;

    final teacher = TeacherRegistryService.instance.lookupById(id);
    if (teacher == null) return CloudSaveOutcome.synced;

    final names = subjects.map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (names.isEmpty) {
      return removeTeacherFromClass(className: targetClass, teacherId: id);
    }

    final existing = teacher.classAssignments
        .where(
          (a) =>
              _sameClass(a.className, targetClass) &&
              a.role == TeacherStaffRole.subjectTeacher,
        )
        .expand((a) => a.teachingSlots)
        .toList();

    final assignments = List<TeacherClassAssignment>.from(
      teacher.classAssignments,
    )..removeWhere(
        (a) =>
            _sameClass(a.className, targetClass) &&
            a.role == TeacherStaffRole.subjectTeacher,
      );

    assignments.add(
      TeacherClassAssignment(
        className: targetClass,
        role: TeacherStaffRole.subjectTeacher,
        teachingSlots: TeacherRegistryService.instance.buildTeachingSlots(
          names,
          existing: existing,
        ),
      ),
    );

    final updated = _withDerivedFields(teacher, assignments);
    if (updated != null) return _commit(updated);
    return CloudSaveOutcome.synced;
  }

  /// Removes this teacher's assignment(s) for [className] (HR and/or ST).
  Future<CloudSaveOutcome> removeTeacherFromClass({
    required String className,
    required String teacherId,
  }) async {
    final targetClass = StudentRegistryService.canonicalClassName(className);
    final id = teacherId.trim().toUpperCase();
    if (targetClass.isEmpty || id.isEmpty) return CloudSaveOutcome.synced;

    final teacher = TeacherRegistryService.instance.lookupById(id);
    if (teacher == null) return CloudSaveOutcome.synced;

    final wasHomeroom = teacher.classAssignments.any(
      (a) =>
          _sameClass(a.className, targetClass) &&
          a.role == TeacherStaffRole.homeroomTeacher,
    );

    final assignments = teacher.classAssignments
        .where((a) => !_sameClass(a.className, targetClass))
        .toList();
    final updated = _withDerivedFields(teacher, assignments);
    var outcome = CloudSaveOutcome.synced;
    if (updated != null) {
      outcome = await _commit(
        updated,
        previousClassNames: teacher.classAssignments.map((a) => a.className),
      );
    }

    if (wasHomeroom) {
      SchoolDataService.instance.syncEnrollmentFromRegistry();
    }
    return outcome;
  }

  static bool _sameClass(String a, String b) =>
      StudentRegistryService.classNamesMatch(a, b);
}
