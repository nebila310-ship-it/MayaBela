import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/models/message.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/enrollment_service.dart';
import 'package:mayabela/services/parent_messaging_policy.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_access_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/utils/phone_utils.dart';

/// Role-scoped conversation visibility — direct threads are participant-only.
abstract final class MessagingAccessService {
  /// Staff-to-staff school directory. Parents and students are excluded.
  static bool hasSchoolWideMessaging() {
    final role = AuthService.currentUser?.roleKey;
    if (role == null ||
        role == AuthService.roleStudent ||
        role == AuthService.roleParent) {
      return false;
    }
    return true;
  }

  static bool canView(Conversation conversation, String? roleKey) {
    return conversation.isVisibleToRole(roleKey);
  }

  static String relationshipLabelForCurrentParent() {
    final username = AuthService.currentUser?.username;
    if (username == null) return 'Parent';
    final links = EnrollmentService.instance.linksForParent(username);
    final approved = links.where((l) => l.status == ParentLinkStatus.approved);
    if (approved.isEmpty) return 'Parent';
    return _relationshipDisplay(approved.first.relationship);
  }

  static String relationshipLabelForStudent(String studentId) {
    final username = AuthService.currentUser?.username;
    if (username == null) return 'Parent';
    for (final link in EnrollmentService.instance.linksForParent(username)) {
      if (link.studentId.toUpperCase() == studentId.toUpperCase() &&
          link.status == ParentLinkStatus.approved) {
        return _relationshipDisplay(link.relationship);
      }
    }
    return 'Parent';
  }

  static String _relationshipDisplay(ParentRelationship relationship) {
    return switch (relationship) {
      ParentRelationship.father => 'Father',
      ParentRelationship.mother => 'Mother',
      ParentRelationship.guardian => 'Guardian',
    };
  }

  static List<ParentRecipientOption> parentsForTeacherClasses() {
    final classNames = TeacherAccessService.instance.myClasses
        .map((a) => a.className)
        .toSet();
    return _collectParentRecipients(
      classFilter: classNames,
      schoolId: AuthService.activeSchoolId,
    );
  }

  static List<ParentRecipientOption> parentsForSchool(String? schoolId) {
    return _collectParentRecipients(schoolId: schoolId);
  }

  static ParentRecipientOption? findParentRecipient(
    String parentName, {
    String? schoolId,
  }) {
    final normalized = parentName.trim().toLowerCase();
    if (normalized.isEmpty) return null;
    ParentRecipientOption? merged;
    for (final option in parentsForSchool(
      schoolId ?? AuthService.activeSchoolId,
    )) {
      final nameMatch = option.parentName.trim().toLowerCase() == normalized;
      final usernameMatch = option.participantUsernames.any(
        (username) =>
            username == normalized || PhoneUtils.matches(username, parentName),
      );
      if (!nameMatch && !usernameMatch) continue;
      merged = _combineParentRecipients(merged, option);
    }
    if (merged == null) return null;
    return _attachEnrollmentUsernames(merged);
  }

  /// Login usernames to stamp on a thread so the parent can pull it from cloud.
  static List<String> usernamesOf(ParentRecipientOption? recipient) {
    return recipient?.participantUsernames ?? const [];
  }

  static ParentRecipientOption _combineParentRecipients(
    ParentRecipientOption? existing,
    ParentRecipientOption incoming,
  ) {
    if (existing == null) return incoming;
    final studentNames = [...existing.studentNames];
    for (final name in incoming.studentNames) {
      if (!studentNames.contains(name)) studentNames.add(name);
    }
    final studentIds = [...existing.studentIds];
    for (final id in incoming.studentIds) {
      if (!studentIds.contains(id)) studentIds.add(id);
    }
    final usernames = <String>{
      ...existing.participantUsernames,
      ...incoming.participantUsernames,
    };
    return ParentRecipientOption(
      parentName: existing.parentName,
      studentNames: studentNames,
      studentIds: studentIds,
      parentUsername: existing.parentUsername ?? incoming.parentUsername,
      parentUsernames: usernames.toList(),
    );
  }

  static ParentRecipientOption _attachEnrollmentUsernames(
    ParentRecipientOption option,
  ) {
    EnrollmentService.instance.ensureSeeded();
    final usernames = <String>{...option.participantUsernames};
    final studentIds = option.studentIds.map((id) => id.toUpperCase()).toSet();
    final parentName = option.parentName.trim().toLowerCase();
    for (final link in EnrollmentService.instance.allLinksSnapshot()) {
      if (link.status != ParentLinkStatus.approved) continue;
      final matchesStudent = studentIds.contains(link.studentId.toUpperCase());
      final matchesName =
          link.parentFullName.trim().toLowerCase() == parentName;
      if (!matchesStudent && !matchesName) continue;
      final username = link.parentUsername.trim().toLowerCase();
      if (username.isNotEmpty) usernames.add(username);
    }
    for (final id in option.studentIds) {
      usernames.addAll(
        parentLoginKeysForStudentIds([id], parentName: option.parentName),
      );
    }
    return ParentRecipientOption(
      parentName: option.parentName,
      studentNames: option.studentNames,
      studentIds: option.studentIds,
      parentUsername:
          option.parentUsername ?? (usernames.isEmpty ? null : usernames.first),
      parentUsernames: usernames.toList(),
    );
  }

  /// Parent login keys (phone / username) that must be stamped so the parent
  /// can read the conversation from the school cloud.
  static List<String> parentLoginKeysForStudentIds(
    List<String> studentIds, {
    String? parentName,
  }) {
    final keys = <String>{};
    final named = parentName?.trim().toLowerCase() ?? '';
    for (final rawId in studentIds) {
      final student = StudentRegistryService.instance.lookupById(rawId);
      if (student == null) continue;
      final phones = <String?>[];
      if (named.isNotEmpty) {
        if (student.fatherName?.trim().toLowerCase() == named) {
          phones.add(student.fatherPhone);
        } else if (student.motherName?.trim().toLowerCase() == named) {
          phones.add(student.motherPhone);
        } else if (student.guardianName?.trim().toLowerCase() == named) {
          phones.add(student.guardianPhone);
        } else {
          phones.addAll([
            student.fatherPhone,
            student.motherPhone,
            student.guardianPhone,
          ]);
        }
      } else {
        phones.addAll([
          student.fatherPhone,
          student.motherPhone,
          student.guardianPhone,
        ]);
      }
      for (final phone in phones) {
        final normalized = PhoneUtils.normalizeLocal(phone ?? '');
        if (normalized != null) keys.add(normalized);
      }
    }
    EnrollmentService.instance.ensureSeeded();
    final wanted = studentIds.map((id) => id.trim().toUpperCase()).toSet();
    for (final link in EnrollmentService.instance.allLinksSnapshot()) {
      if (link.status != ParentLinkStatus.approved) continue;
      if (!wanted.contains(link.studentId.toUpperCase())) continue;
      if (named.isNotEmpty &&
          link.parentFullName.trim().toLowerCase() != named &&
          link.parentUsername.trim().toLowerCase() != named) {
        continue;
      }
      final username = link.parentUsername.trim().toLowerCase();
      if (username.isNotEmpty) keys.add(username);
    }
    return keys.toList();
  }

  static List<ParentRecipientOption> _collectParentRecipients({
    Set<String>? classFilter,
    String? schoolId,
  }) {
    final normalizedSchoolId = schoolId?.trim().toUpperCase();
    final byKey = <String, ParentRecipientOption>{};

    for (final student in StudentRegistryService.instance.visibleStudents(
      schoolId: schoolId,
    )) {
      if (classFilter != null && !classFilter.contains(student.className)) {
        continue;
      }
      if (!student.isActive) continue;

      final parentName = student.primaryParentName;
      if (parentName == null || parentName.trim().isEmpty) continue;
      _mergeParentRecipient(
        byKey,
        parentName: parentName.trim(),
        studentName: student.fullName,
        studentId: student.studentId,
      );
    }

    EnrollmentService.instance.ensureSeeded();
    final links = normalizedSchoolId == null
        ? EnrollmentService.instance.allLinksSnapshot()
        : EnrollmentService.instance.approvedForSchool(normalizedSchoolId);
    for (final link in links) {
      if (link.status != ParentLinkStatus.approved) continue;
      final student = StudentRegistryService.instance.lookupById(
        link.studentId,
        schoolId: schoolId,
      );
      if (student == null || !student.isActive) continue;
      if (normalizedSchoolId != null &&
          student.schoolId.trim().toUpperCase() != normalizedSchoolId) {
        continue;
      }
      if (classFilter != null && !classFilter.contains(student.className)) {
        continue;
      }
      _mergeParentRecipient(
        byKey,
        parentName: link.parentFullName.trim(),
        parentUsername: link.parentUsername,
        studentName: student.fullName,
        studentId: student.studentId,
      );
    }

    return byKey.values.map(_attachEnrollmentUsernames).toList()
      ..sort((a, b) => a.parentName.compareTo(b.parentName));
  }

  static void _mergeParentRecipient(
    Map<String, ParentRecipientOption> byKey, {
    required String parentName,
    String? parentUsername,
    required String studentName,
    required String studentId,
  }) {
    if (parentName.isEmpty) return;
    final username = parentUsername?.trim();
    final key = username != null && username.isNotEmpty
        ? 'u:${username.toLowerCase()}'
        : 'n:${parentName.toLowerCase()}';
    final existing = byKey[key];
    if (existing == null) {
      byKey[key] = ParentRecipientOption(
        parentName: parentName,
        studentNames: [studentName],
        studentIds: [studentId],
        parentUsername: username,
      );
      return;
    }

    final studentNames = [...existing.studentNames];
    if (!studentNames.contains(studentName)) {
      studentNames.add(studentName);
    }
    final studentIds = [...existing.studentIds];
    if (!studentIds.contains(studentId)) {
      studentIds.add(studentId);
    }
    final usernames = <String>{
      ...existing.participantUsernames,
      if (username != null && username.isNotEmpty) username,
    };
    byKey[key] = ParentRecipientOption(
      parentName: existing.parentName,
      studentNames: studentNames,
      studentIds: studentIds,
      parentUsername: existing.parentUsername ?? username,
      parentUsernames: usernames.toList(),
    );
  }

  static List<StaffMemberOption> staffContactsForParentChild(String className) {
    return ParentMessagingPolicy.homeroomStaffListForClass(className);
  }

  static StaffMemberOption? homeroomStaffForParentClass(
    String className, {
    String? homeroomTeacherName,
  }) {
    return ParentMessagingPolicy.homeroomStaffForClass(
      className,
      homeroomTeacherName: homeroomTeacherName,
    );
  }

  static List<StaffMemberOption> homeroomStaffListForParentClass(
    String className, {
    String? homeroomTeacherName,
  }) {
    return ParentMessagingPolicy.homeroomStaffListForClass(
      className,
      homeroomTeacherName: homeroomTeacherName,
    );
  }

  static List<StaffMemberOption> adminContactsForParent() {
    return ParentMessagingPolicy.adminContactsForSchool(
      AuthService.activeSchoolId ?? AuthService.currentUser?.schoolId,
    );
  }

  static List<StaffMemberOption> adminContactsForTeacher() {
    return adminContactsForParent();
  }

  static bool canTeacherDirectToParent(String parentName) {
    final normalized = parentName.trim().toLowerCase();
    if (normalized.isEmpty) return false;
    return parentsForCurrentCompose().any(
      (p) => p.parentName.trim().toLowerCase() == normalized,
    );
  }

  static bool canTeacherDirectToStaff(String staffId) {
    if (AuthService.currentUser?.roleKey == AuthService.roleParent) {
      return false;
    }
    final member = StaffMemberOption.resolve(staffId);
    if (member == null) return false;
    final me = StaffMemberOption.viewerCompositeStaffId(
      AuthService.currentUser?.roleKey,
    );
    if (me != null && StaffMemberOption.idsEqual(me, member.id)) return false;
    return true;
  }

  /// Parents list for compose UI based on the signed-in user's messaging scope.
  ///
  /// Classroom teachers may write their class families. School admin may write
  /// any school parent. Other office roles stay on the internal staff mesh.
  static List<ParentRecipientOption> parentsForCurrentCompose() {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleParent || role == AuthService.roleStudent) {
      return const [];
    }
    if (role == AuthService.roleTeacher) {
      return parentsForTeacherClasses();
    }
    if (role == AuthService.roleAdmin) {
      return parentsForSchool(AuthService.activeSchoolId);
    }
    return const [];
  }

  /// Staff directory for compose — every school login except the viewer.
  static List<StaffMemberOption> staffForCurrentCompose() {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleParent || role == AuthService.roleStudent) {
      return const [];
    }
    final me = StaffMemberOption.viewerCompositeStaffId(role);
    return SchoolDataService.instance
        .getStaffForActiveSchool()
        .where((peer) => me == null || !StaffMemberOption.idsEqual(me, peer.id))
        .toList();
  }

  /// Subject shown to parents in direct threads, e.g. Mathematics or Homeroom.
  static String? staffSubjectLabelFor({
    required String staffParticipantId,
    List<String> linkedStudentIds = const [],
  }) {
    final member = StaffMemberOption.resolve(staffParticipantId);
    if (member == null) return null;

    return switch (member.kind) {
      StaffKind.adminStaff => 'Admin',
      StaffKind.driver => 'Transport',
      StaffKind.teacher => _teacherSubjectLabel(
        member.rawId,
        staffParticipantId: staffParticipantId,
        linkedStudentIds: linkedStudentIds,
      ),
    };
  }

  static String? _teacherSubjectLabel(
    String teacherId, {
    required String staffParticipantId,
    required List<String> linkedStudentIds,
  }) {
    final teacher = TeacherRegistryService.instance.lookupById(teacherId);
    if (teacher == null) return null;

    for (final studentId in linkedStudentIds) {
      final student = StudentRegistryService.instance.lookupById(studentId);
      if (student == null) continue;

      if (ParentMessagingPolicy.isHomeroomStaffForStudent(
        staffParticipantId,
        studentId,
      )) {
        return 'Homeroom';
      }

      for (final subjectTeacher
          in SchoolDataService.instance.getSubjectsForClass(
            student.className,
          )) {
        if (subjectTeacher.teacherId.toUpperCase() == teacherId.toUpperCase()) {
          return subjectTeacher.subject;
        }
      }

      for (final assignment in teacher.classAssignments) {
        if (!StudentRegistryService.classNamesMatch(
          assignment.className,
          student.className,
        )) {
          continue;
        }
        if (assignment.role == TeacherStaffRole.homeroomTeacher) {
          return 'Homeroom';
        }
        if (assignment.teachingSlots.isNotEmpty) {
          return assignment.teachingSlots.first.subjectName;
        }
      }
    }

    if (teacher.subjects.length == 1) return teacher.subjects.first;
    final primary = teacher.subject.trim();
    if (primary.isNotEmpty) return primary;
    if (teacher.subjects.isNotEmpty) return teacher.subjects.first;
    return null;
  }
}
