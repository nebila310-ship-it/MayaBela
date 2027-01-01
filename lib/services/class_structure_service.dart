import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/persistence/teacher_persistence_service.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/services/timetable_service.dart';

class ClassTeacherInfo {
  const ClassTeacherInfo({required this.teacher, required this.isHomeroom});

  final AdminTeacherRecord teacher;
  final bool isHomeroom;
}

class ClassStructureService {
  ClassStructureService._();
  static final instance = ClassStructureService._();

  String? get _schoolId => AuthService.activeSchoolId;

  List<String> gradesForSchool() {
    final school = SchoolRegistryService.instance.lookup(_schoolId);
    if (school != null && school.gradeLevels.isNotEmpty) {
      return List.from(school.gradeLevels);
    }
    final students = _students();
    final grades = students
        .map((s) => s.grade.trim())
        .where((g) => g.isNotEmpty)
        .toSet()
        .toList();
    grades.sort();
    return grades;
  }

  List<String> sectionsForGrade(String grade) {
    final sections = <String>{};
    final schoolId = _schoolId;
    if (schoolId != null) {
      sections.addAll(
        SchoolRegistryService.instance.sectionLabelsForGrade(schoolId, grade),
      );
    }
    for (final student in _students().where((s) => s.grade == grade)) {
      sections.add(_sectionLabel(student.className, grade));
    }
    for (final className in SchoolDataService.instance.getAllClassNames()) {
      final label = StudentRegistryService.sectionLabelForGrade(
        className,
        grade,
      );
      if (label != null && label.isNotEmpty) sections.add(label);
    }
    for (final teacher in TeacherRegistryService.instance.teachersForSchool(
      schoolId ?? '',
    )) {
      for (final className in teacher.assignedClassNames) {
        final label = StudentRegistryService.sectionLabelForGrade(
          className,
          grade,
        );
        if (label != null && label.isNotEmpty) sections.add(label);
      }
    }
    final list = sections.toList()..sort();
    return list;
  }

  Future<bool> addSectionForGrade(String grade, String section) async {
    final schoolId = _schoolId;
    if (schoolId == null) return false;
    final ok = await SchoolRegistryService.instance.addSectionForGrade(
      schoolId: schoolId,
      grade: grade,
      section: section,
    );
    if (ok) {
      SchoolDataService.instance.ensureClassExists(
        classNameFor(grade, section),
      );
    }
    return ok;
  }

  /// Creates the section under [grade] when it is not registered yet.
  Future<void> ensureSectionForGrade(String grade, String section) async {
    final label = section.trim();
    if (grade.trim().isEmpty || label.isEmpty) return;
    final existing = sectionsForGrade(grade);
    if (existing.any((s) => s.toLowerCase() == label.toLowerCase())) return;
    await addSectionForGrade(grade, label);
  }

  /// True when [section] looks like two letters typed in one box (`A, B` / `A B`).
  /// Kindergarten class names (`LKG A`, `UKG B`) are not leftover combined lists.
  static bool looksLikeCombinedSectionList(String section) {
    final t = section.trim();
    if (t.isEmpty) return false;
    final parsed = StudentRegistryService.parseClassNameParts(t);
    if (parsed != null &&
        StudentRegistryService.isNamedGradeName(parsed.grade) &&
        parsed.section.trim().isNotEmpty) {
      final label = parsed.section.trim();
      if (!label.contains(',') && label.split(RegExp(r'\s+')).length == 1) {
        return false;
      }
      return looksLikeCombinedSectionList(label);
    }
    const token = r'[A-Za-z0-9]{1,3}';
    if (t.contains(',')) {
      final parts = t
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      return parts.length >= 2 &&
          parts.every((p) => RegExp('^$token\$').hasMatch(p));
    }
    final tokens = t.split(RegExp(r'\s+'));
    return tokens.length >= 2 &&
        tokens.every((p) => RegExp('^$token\$').hasMatch(p));
  }

  bool isEmptyUnassignedClass(String className) {
    final parts = StudentRegistryService.parseClassNameParts(className);
    if (parts == null || parts.section.isEmpty) {
      return studentsInSection(className, '').isEmpty &&
          teachersForSection(className, '').isEmpty;
    }
    return studentsInSection(parts.grade, parts.section).isEmpty &&
        teachersForSection(parts.grade, parts.section).isEmpty;
  }

  /// Removes a class from Academics when it has no students and no teachers.
  Future<bool> removeEmptyUnassignedClass(String className) async {
    final target = className.trim();
    if (target.isEmpty) return false;
    if (!isEmptyUnassignedClass(target)) return false;
    final parts = StudentRegistryService.parseClassNameParts(target);
    final grade = parts?.grade.trim() ?? '';
    final section = (parts != null && parts.section.trim().isNotEmpty)
        ? parts.section.trim()
        : target;
    if (grade.isNotEmpty) {
      await SchoolRegistryService.instance.removeSectionForGrade(
        schoolId: _schoolId ?? '',
        grade: grade,
        section: section,
      );
    }
    SchoolDataService.instance.removeEmptyClassShell(target);
    return true;
  }

  /// Deletes a created class section from Academics.
  ///
  /// Refuses while students are enrolled. Assigned teachers are unassigned
  /// first so leftover assignments cannot keep the section listed.
  Future<bool> deleteSection(String className) async {
    final target = className.trim();
    if (target.isEmpty) return false;
    final parts = StudentRegistryService.parseClassNameParts(target);
    final grade = parts?.grade.trim() ?? '';
    final section = (parts != null && parts.section.trim().isNotEmpty)
        ? parts.section.trim()
        : target;
    if (studentsInSection(grade, section).isNotEmpty) return false;

    await _unassignTeachersFromClass(target, grade: grade, section: section);
    await TimetableService.instance.removeForClass(target);
    SchoolDataService.instance.removeEmptyClassShell(target, force: true);
    if (grade.isNotEmpty) {
      await SchoolRegistryService.instance.removeSectionForGrade(
        schoolId: _schoolId ?? '',
        grade: grade,
        section: section,
      );
    }
    SchoolDataService.instance.removeEmptyClassShell(target, force: true);
    return studentsInSection(grade, section).isEmpty &&
        !sectionsForGrade(grade).any(
          (label) => label.toLowerCase() == section.toLowerCase(),
        );
  }

  Future<void> _unassignTeachersFromClass(
    String className, {
    required String grade,
    required String section,
  }) async {
    final assigned = List<ClassTeacherInfo>.from(
      teachersForSection(grade, section),
    );
    if (assigned.isEmpty) return;

    var changed = false;
    for (final info in assigned) {
      final teacher = TeacherRegistryService.instance.lookupById(
        info.teacher.teacherId,
      );
      if (teacher == null) continue;
      final nextAssignments = teacher.classAssignments
          .where(
            (assignment) => !StudentRegistryService.classNamesMatch(
              assignment.className,
              className,
            ),
          )
          .toList();
      final nextAssignedClass = nextAssignments.isNotEmpty
          ? nextAssignments.map((a) => a.className).toSet().join(', ')
          : teacher.assignedClass
                .split(',')
                .map((part) => part.trim())
                .where(
                  (name) =>
                      name.isNotEmpty &&
                      !StudentRegistryService.classNamesMatch(name, className),
                )
                .join(', ');
      final updated = teacher.copyWith(
        classAssignments: nextAssignments,
        assignedClass: nextAssignedClass,
      );
      TeacherRegistryService.instance.updateTeacher(updated);
      SchoolDataService.instance.setTeacherAssignmentsFromRegistry(updated);
      changed = true;
    }
    if (!changed) return;
    try {
      await TeacherPersistenceService.instance.saveRegistryFromService();
    } catch (_) {}
  }

  /// Deletes leftover `A, B` / `A B` sections that nobody uses.
  Future<int> pruneCombinedLeftoverEmptySections() async {
    final names = <String>{
      ...SchoolRegistryService.instance.sectionsForSchool(_schoolId),
    };
    var removed = 0;
    for (final className in names) {
      final parts = StudentRegistryService.parseClassNameParts(className);
      final label = parts?.section.trim().isNotEmpty == true
          ? parts!.section.trim()
          : className.trim();
      if (!looksLikeCombinedSectionList(label) &&
          !looksLikeCombinedSectionList(className)) {
        continue;
      }
      if (await removeEmptyUnassignedClass(className)) {
        removed++;
      }
    }
    return removed;
  }

  /// After a teacher save: keep the new classes, drop empty leftovers.
  Future<void> syncAfterTeacherAssignments({
    required Iterable<String> previousClassNames,
    required Iterable<String> nextClassNames,
  }) async {
    final next = nextClassNames
        .map((n) => n.trim())
        .where((n) => n.isNotEmpty)
        .toList();
    for (final name in next) {
      final parts = StudentRegistryService.parseClassNameParts(name);
      if (parts == null || parts.section.trim().isEmpty) continue;
      await ensureSectionForGrade(parts.grade, parts.section);
    }
    for (final name in previousClassNames) {
      final trimmed = name.trim();
      if (trimmed.isEmpty) continue;
      if (next.any((n) => StudentRegistryService.classNamesMatch(n, trimmed))) {
        continue;
      }
      await removeEmptyUnassignedClass(trimmed);
    }
    await pruneCombinedLeftoverEmptySections();
  }

  String classNameFor(String grade, String section) =>
      StudentRegistryService.buildClassName(grade, section);

  List<AdminStudentRecord> studentsInSection(String grade, String section) {
    final className = classNameFor(grade, section);
    return StudentRegistryService.instance.studentsForClass(
      className,
      schoolId: _schoolId,
    );
  }

  List<ClassTeacherInfo> teachersForSection(String grade, String section) {
    final className = classNameFor(grade, section);
    final homeroomIds = SchoolDataService.instance
        .homeroomTeacherIdsForClass(className)
        .map((id) => id.trim().toUpperCase())
        .toSet();
    final teachers = <ClassTeacherInfo>[];
    final seen = <String>{};

    for (final teacher in TeacherRegistryService.instance.teachersForSchool(
      _schoolId ?? '',
    )) {
      var assigned = false;
      var isHomeroom =
          homeroomIds.contains(teacher.teacherId.trim().toUpperCase()) ||
          TeacherRegistryService.actsAsHomeroomFor(teacher, className);
      for (final assignment in teacher.classAssignments) {
        if (!StudentRegistryService.classNamesMatch(
          assignment.className,
          className,
        )) {
          continue;
        }
        assigned = true;
      }
      if (assigned && seen.add(teacher.teacherId)) {
        teachers.add(
          ClassTeacherInfo(teacher: teacher, isHomeroom: isHomeroom),
        );
      }
      if (teacher.classAssignments.isEmpty &&
          teacher.assignedClass
              .split(',')
              .map((e) => e.trim())
              .any(
                (name) =>
                    StudentRegistryService.classNamesMatch(name, className),
              ) &&
          seen.add(teacher.teacherId)) {
        teachers.add(
          ClassTeacherInfo(teacher: teacher, isHomeroom: isHomeroom),
        );
      }
    }

    teachers.sort((a, b) {
      if (a.isHomeroom && !b.isHomeroom) return -1;
      if (b.isHomeroom && !a.isHomeroom) return 1;
      return a.teacher.fullName.compareTo(b.teacher.fullName);
    });
    return teachers;
  }

  List<AdminStudentRecord> _students() {
    return StudentRegistryService.instance.visibleStudents(schoolId: _schoolId);
  }

  String _sectionLabel(String className, String grade) {
    return StudentRegistryService.sectionLabelForGrade(className, grade) ??
        (className.length > grade.length
            ? className.substring(grade.length).trim()
            : className);
  }
}
