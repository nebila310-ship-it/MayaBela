import 'package:mayabela/models/announcement.dart';
import 'package:mayabela/models/grade_workflow.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/teacher_access_service.dart';

abstract final class GradeWorkflowService {
  static GradeWorkflowSettings settingsForSchool(String? schoolId) {
    if (schoolId == null || schoolId.trim().isEmpty) {
      return const GradeWorkflowSettings();
    }
    return SchoolRegistryService.instance
            .lookup(schoolId)
            ?.gradeWorkflow ??
        const GradeWorkflowSettings();
  }

  static bool requireApproval(String? schoolId) =>
      settingsForSchool(schoolId).requireApproval;

  static GradeApprovalRole? pendingApproverRole(
    SubjectGrade grade,
    String? schoolId,
  ) {
    if (grade.status != SubjectGradeStatus.pendingApproval) return null;
    final chain = settingsForSchool(schoolId).approvalChain;
    if (chain.isEmpty) return GradeApprovalRole.academicCoordinator;
    final index = grade.approvalLevelIndex.clamp(0, chain.length - 1);
    return chain[index];
  }

  /// School admin, Full Access, or [SchoolPermissions.approveGrades]
  /// (Section Director, principal, …). Homeroom/subject teachers do not.
  static bool canPublishOrApprove() {
    final user = AuthService.currentUser;
    if (user == null) return false;
    if (user.roleKey == AuthService.roleAdmin) return true;
    return AuthService.hasPermission(SchoolPermissions.approveGrades);
  }

  /// Owner or any staff role with [SchoolPermissions.approveGrades]
  /// (Section Director, academic coordinator, etc.).
  static bool get _hasExamApprovalPermission => canPublishOrApprove();

  static bool canUserApprove({
    required SubjectGrade grade,
    required String className,
    String? schoolId,
    String? roleKey,
  }) {
    if (grade.status != SubjectGradeStatus.pendingApproval) return false;
    final role = roleKey ?? AuthService.currentUser?.roleKey;
    if (role == null) return false;
    // Server RLS/triggers also require this. A homeroom teacher cannot
    // self-approve by being next in the chain.
    if (!_hasExamApprovalPermission) return false;

    final pending = pendingApproverRole(grade, schoolId);
    if (pending == null) return false;

    return switch (pending) {
      GradeApprovalRole.admin => true,
      GradeApprovalRole.homeroomTeacher =>
        role == AuthService.roleTeacher &&
            TeacherAccessService.instance.isHomeroomFor(className),
      GradeApprovalRole.academicCoordinator ||
      GradeApprovalRole.vicePrincipal =>
        true,
    };
  }

  static String statusLabel(SubjectGradeStatus status) {
    return switch (status) {
      SubjectGradeStatus.draft => 'Draft',
      SubjectGradeStatus.pendingApproval => 'Pending approval',
      SubjectGradeStatus.changesRequested => 'Adjustment requested',
      SubjectGradeStatus.approved => 'Approved',
      SubjectGradeStatus.rejected => 'Rejected',
    };
  }
}
