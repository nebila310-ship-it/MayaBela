import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/services/persistence/teacher_persistence_service.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

/// Bulk remove students or staff from the signed-in school.
class RosterBulkDeleteService {
  RosterBulkDeleteService._();
  static final instance = RosterBulkDeleteService._();

  /// Marks students withdrawn and drops them from class lists.
  Future<int> deleteStudents(Iterable<String> studentIds) async {
    var count = 0;
    for (final raw in studentIds) {
      final id = raw.trim();
      if (id.isEmpty) continue;
      final student = StudentRegistryService.instance.lookupAnyById(id);
      if (student == null || !student.isActive) continue;
      if (!StudentRegistryService.instance.deactivateStudent(id)) continue;
      SchoolDataService.instance.removeStudentFromSchool(id);
      count++;
    }
    return count;
  }

  /// Removes teachers/staff, clears class links, and frees their login phone.
  Future<int> deleteTeachers(Iterable<String> teacherIds) async {
    var count = 0;
    for (final raw in teacherIds) {
      final id = raw.trim().toUpperCase();
      if (id.isEmpty) continue;
      final teacher = TeacherRegistryService.instance.lookupAnyById(id);
      if (teacher == null || !teacher.isActive) continue;
      final cleared = teacher.copyWith(
        classAssignments: const <TeacherClassAssignment>[],
        assignedClass: '',
      );
      TeacherRegistryService.instance.updateTeacher(cleared);
      SchoolDataService.instance.setTeacherAssignmentsFromRegistry(cleared);
      SchoolDataService.instance.removeTeacherAssignments(teacher.teacherId);
      await TeacherPersistenceService.instance.deleteStaffAndFreePhone(teacher);
      count++;
    }
    return count;
  }
}
