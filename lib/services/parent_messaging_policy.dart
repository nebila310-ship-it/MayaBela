import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/models/message.dart';
import 'package:mayabela/services/admin_registry_service.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

/// Who parents may message / see in direct threads (homeroom teacher only).
abstract final class ParentMessagingPolicy {
  static List<StaffMemberOption> adminContactsForSchool(String? schoolId) {
    final id = schoolId?.trim().toUpperCase();
    final contacts = <StaffMemberOption>[];
    final seen = <String>{};
    for (final admin in AdminRegistryService.instance.getAllAdmins()) {
      if (id != null && admin.schoolId.trim().toUpperCase() != id) continue;
      final option = StaffMemberOption.fromAdmin(admin);
      if (option == null) continue;
      if (seen.add(option.id)) contacts.add(option);
    }
    // Vice President / messaging staff appear as school contacts for parents.
    for (final teacher in TeacherRegistryService.instance.visibleTeachers(
      schoolId: schoolId,
    )) {
      if (!teacher.isActive) continue;
      final roles = teacher.staffRoles.map(StaffRoles.canonicalize).toSet();
      // EDUABA parent endpoints: Homeroom (separate) + Section Director,
      // Student Affairs, Registrar, Finance, Transport Head, leadership.
      if (!roles.contains(StaffRoles.vicePresident) &&
          !roles.contains(StaffRoles.fullAccess) &&
          !roles.contains(StaffRoles.studentAffairs) &&
          !roles.contains(StaffRoles.humanResource) &&
          !roles.contains(StaffRoles.sectionDirector) &&
          !roles.contains(StaffRoles.registrar) &&
          !roles.contains(StaffRoles.accountant) &&
          !roles.contains(StaffRoles.transportAdmin) &&
          !roles.contains(StaffRoles.principal) &&
          !roles.contains(StaffRoles.generalManager) &&
          !roles.contains(StaffRoles.deputyGeneralManager)) {
        continue;
      }
      final option = StaffMemberOption.fromTeacher(teacher);
      if (option == null) continue;
      if (seen.add(option.id)) contacts.add(option);
    }
    contacts.sort((a, b) => a.displayName.compareTo(b.displayName));
    return contacts;
  }

  static List<StaffMemberOption> homeroomStaffListForStudent(
    String? studentId,
  ) {
    if (studentId == null || studentId.trim().isEmpty) return const [];
    final student = StudentRegistryService.instance.lookupById(
      studentId.trim(),
    );
    if (student == null) return const [];
    return _homeroomStaffForClassName(
      student.className,
      schoolId: student.schoolId,
      listedTeacherId: student.homeroomTeacherId,
    );
  }

  static StaffMemberOption? homeroomStaffForStudent(String? studentId) {
    final list = homeroomStaffListForStudent(studentId);
    return list.isEmpty ? null : list.first;
  }

  static List<StaffMemberOption> homeroomStaffListForClass(
    String className, {
    String? homeroomTeacherName,
    String? schoolId,
  }) {
    final fromAssignments = _homeroomStaffForClassName(
      className,
      schoolId: schoolId,
    );
    if (fromAssignments.isNotEmpty) return fromAssignments;

    for (final student in StudentRegistryService.instance.studentsForClass(
      className,
      schoolId: schoolId,
    )) {
      final list = homeroomStaffListForStudent(student.studentId);
      if (list.isNotEmpty) return list;
    }

    if (homeroomTeacherName != null && homeroomTeacherName.trim().isNotEmpty) {
      final target = homeroomTeacherName.trim().toLowerCase();
      for (final teacher in TeacherRegistryService.instance.visibleTeachers(
        schoolId: schoolId,
      )) {
        if (teacher.fullName.trim().toLowerCase() != target) continue;
        final option = StaffMemberOption.fromTeacher(teacher);
        if (option != null) return [option];
      }
    }
    return const [];
  }

  static StaffMemberOption? homeroomStaffForClass(
    String className, {
    String? homeroomTeacherName,
  }) {
    final list = homeroomStaffListForClass(
      className,
      homeroomTeacherName: homeroomTeacherName,
    );
    return list.isEmpty ? null : list.first;
  }

  static List<StaffMemberOption> _homeroomStaffForClassName(
    String className, {
    String? schoolId,
    String? listedTeacherId,
  }) {
    final options = <StaffMemberOption>[];
    final seen = <String>{};

    void add(AdminTeacherRecord? teacher) {
      if (teacher == null || !teacher.isActive) return;
      final option = StaffMemberOption.fromTeacher(teacher);
      if (option == null) return;
      if (seen.add(option.id.trim().toUpperCase())) options.add(option);
    }

    final listed = listedTeacherId?.trim();
    if (listed != null && listed.isNotEmpty) {
      add(
        TeacherRegistryService.instance.lookupById(listed, schoolId: schoolId),
      );
    }

    for (final teacher in TeacherRegistryService.instance.visibleTeachers(
      schoolId: schoolId,
    )) {
      if (!teacher.isActive) continue;
      final isHomeroom = teacher.classAssignments.any(
        (assignment) =>
            StudentRegistryService.classNamesMatch(
              assignment.className,
              className,
            ) &&
            assignment.role == TeacherStaffRole.homeroomTeacher,
      );
      if (isHomeroom) add(teacher);
    }
    return options;
  }

  static bool isAdminStaff(String staffId) {
    final member = StaffMemberOption.resolve(staffId);
    if (member == null) return false;
    if (member.conversationRole.toLowerCase() == 'admin') return true;
    // Administration staff (VP / student affairs) treated as school contacts.
    if (member.kind == StaffKind.teacher) {
      final teacher = TeacherRegistryService.instance.lookupById(member.rawId);
      if (teacher == null) return false;
      final roles = teacher.staffRoles.map(StaffRoles.canonicalize).toSet();
      return roles.contains(StaffRoles.vicePresident) ||
          roles.contains(StaffRoles.fullAccess) ||
          roles.contains(StaffRoles.studentAffairs) ||
          roles.contains(StaffRoles.humanResource) ||
          roles.contains(StaffRoles.sectionDirector) ||
          roles.contains(StaffRoles.registrar) ||
          roles.contains(StaffRoles.accountant) ||
          roles.contains(StaffRoles.transportAdmin) ||
          roles.contains(StaffRoles.principal) ||
          roles.contains(StaffRoles.generalManager) ||
          roles.contains(StaffRoles.deputyGeneralManager);
    }
    return false;
  }

  static bool isHomeroomStaffForStudent(String staffId, String studentId) {
    final target = staffId.trim().toUpperCase();
    return homeroomStaffListForStudent(
      studentId,
    ).any((option) => option.id.trim().toUpperCase() == target);
  }

  static bool isHomeroomStaffForAnyLinkedChild(String staffId) {
    for (final studentId in AuthService.activeLinkedStudentIds()) {
      if (isHomeroomStaffForStudent(staffId, studentId)) return true;
    }
    return false;
  }

  static bool canMessageStaff({required String staffId, String? studentId}) {
    if (studentId != null && studentId.trim().isNotEmpty) {
      return isHomeroomStaffForStudent(staffId, studentId);
    }
    return isHomeroomStaffForAnyLinkedChild(staffId);
  }

  /// Direct thread visibility is participant-only. Homeroom overlap must not
  /// let every family in the class read each other's teacher messages.
  static bool canViewDirectStaffThread(Conversation conversation) {
    return conversation.isVisibleToRole(AuthService.roleParent);
  }
}
