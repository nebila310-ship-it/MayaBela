import 'package:share_plus/share_plus.dart';

import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/otp_delivery_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/utils/phone_utils.dart';
import 'package:mayabela/widgets/staff_role_labels.dart';

class TeacherCredentialsService {
  TeacherCredentialsService._();
  static final instance = TeacherCredentialsService._();

  static const appName = 'Maya School';
  static const appLink = 'https://mayaschool.et/app';

  AdminTeacherRecord? recordForCurrentUser() {
    final user = AuthService.currentUser;
    if (user == null || user.roleKey != AuthService.roleTeacher) return null;
    return TeacherRegistryService.instance.resolveForAuthUser(
      linkedTeacherId: user.linkedTeacherId,
      username: user.username,
      phone: user.phone,
      schoolId: AuthService.activeSchoolId ?? user.schoolId,
    );
  }

  String loginFor(AdminTeacherRecord teacher) {
    final phone = teacher.phone?.trim();
    if (phone != null && phone.isNotEmpty) {
      return PhoneUtils.loginKey(phone);
    }
    return teacher.loginUsername ?? '—';
  }

  String passwordFor(AdminTeacherRecord teacher) {
    final live =
        TeacherRegistryService.instance.lookupById(teacher.teacherId) ??
            teacher;
    final stored = live.initialPassword?.trim() ?? '';
    if (AuthService.meetsPasswordPolicy(stored)) return stored;
    final generated = AuthService.generateTempPassword();
    TeacherRegistryService.instance.saveCredentials(
      teacherId: live.teacherId,
      initialPassword: generated,
      loginUsername: live.loginUsername,
    );
    return generated;
  }

  bool isAdministrationStaff(AdminTeacherRecord teacher) =>
      isAdministrationStaffRecord(teacher);

  String buildMessage(AdminTeacherRecord teacher) {
    final schoolName = SchoolRegistryService.instance.displayName(
      teacher.schoolId,
    );
    final login = loginFor(teacher);
    final password = passwordFor(teacher);
    final staff = isAdministrationStaff(teacher);
    final accountLine = staff
        ? 'Your administration staff account is ready:'
        : 'Your teacher account is ready:';
    final signInLine = staff
        ? 'Sign in as Administration Staff.'
        : 'Sign in as Teacher.';

    return '''Welcome to $appName!

$accountLine

Name: ${teacher.fullName}
School: $schoolName
School ID: ${teacher.schoolId}
Staff ID: ${teacher.employeeId ?? teacher.teacherId}
Login phone: $login
Temp password: $password

$signInLine
Download: $appLink
Please change your password after first login.''';
  }

  Future<bool> sendViaChannel({
    required AdminTeacherRecord teacher,
    required OtpDeliveryChannel channel,
  }) async {
    final phone = teacher.phone?.trim();
    if (phone == null || phone.isEmpty) return false;
    return OtpDeliveryService.instance.deliver(
      phone: phone,
      otp: '',
      channel: channel,
      messageOverride: buildMessage(teacher),
    );
  }

  Future<void> share(AdminTeacherRecord teacher) async {
    await Share.share(
      buildMessage(teacher),
      subject: isAdministrationStaff(teacher)
          ? '$appName — Staff login for ${teacher.fullName}'
          : '$appName — Teacher login for ${teacher.fullName}',
    );
  }
}
