import 'package:mayabela/services/employee_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

/// Active people on the HR books: administration staff, classroom teachers,
/// and Other staff (record-only, no app login).
///
/// Drivers stay on Transport. Inactive rows are omitted.
class HrStaffCensus {
  const HrStaffCensus({
    required this.classroomTeachers,
    required this.administrationStaff,
    required this.otherStaff,
  });

  final int classroomTeachers;
  final int administrationStaff;
  final int otherStaff;

  /// Teacher-directory rows that have a login (classroom + administration).
  int get withLogin => classroomTeachers + administrationStaff;

  /// Exact employee total: administration + teachers + other staff.
  int get total => withLogin + otherStaff;

  String get breakdownLabel =>
      '$administrationStaff admin · $classroomTeachers teachers · '
      '$otherStaff other staff';

  static HrStaffCensus forSchool(String? schoolId) {
    return HrStaffCensus(
      classroomTeachers: TeacherRegistryService.instance
          .visibleClassroomTeachers(schoolId: schoolId)
          .length,
      administrationStaff: TeacherRegistryService.instance
          .visibleAdministrationStaff(schoolId: schoolId)
          .length,
      otherStaff: EmployeeRegistryService.instance
          .employeesForSchool(schoolId)
          .length,
    );
  }
}
