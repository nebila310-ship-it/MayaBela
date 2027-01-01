import 'dart:async';
import 'dart:math';

import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/models/school_lifecycle.dart';
import 'package:mayabela/services/app_lock_service.dart';
import 'package:mayabela/services/cloud_sync_progress_service.dart';
import 'package:mayabela/services/enrollment_service.dart';
import 'package:mayabela/services/material_access_service.dart';
import 'package:mayabela/database/supabase/supabase_bootstrap.dart';
import 'package:mayabela/services/persistence/auth_persistence_service.dart';
import 'package:mayabela/services/persistence/enrollment_persistence_service.dart';
import 'package:mayabela/services/persistence/teacher_persistence_service.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/platform/login_chrome_brand.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/services/driver_registry_service.dart';
import 'package:mayabela/services/session_prefs_service.dart';
import 'package:mayabela/services/cloud/realtime_messaging_bootstrap.dart';
import 'package:mayabela/services/cloud/role_cloud_live_sync.dart';
import 'package:mayabela/services/session_resource_cleanup.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/password_hash_service.dart';
import 'package:mayabela/services/school_auth_cloud_service.dart';
import 'package:mayabela/services/student_account_service.dart';
import 'package:mayabela/services/student_portal_audit_service.dart';
import 'package:mayabela/models/student_portal.dart';
import 'package:mayabela/services/cloud/school_account_ids.dart';
import 'package:mayabela/utils/email_utils.dart';
import 'package:mayabela/utils/phone_utils.dart';
import 'package:mayabela/utils/student_id_utils.dart';
import 'package:flutter/foundation.dart';

class RegisteredUser {
  RegisteredUser({
    required this.username,
    required this.password,
    required this.roleKey,
    this.email,
    this.phone,
    this.schoolId,
    this.fullName,
    this.linkedStudentIds = const [],
    this.linkedTeacherId,
    this.linkedAdminId,
    this.linkedDriverId,
    this.linkedStudentId,
    this.mustChangePassword = false,
    this.staffRoles = const [],
    this.staffPermissions = const [],
  });

  final String username;
  String password;
  final String roleKey;
  String? email;
  final String? phone;
  final String? schoolId;
  String? fullName;
  List<String> linkedStudentIds;
  String? linkedTeacherId;
  final String? linkedAdminId;
  String? linkedDriverId;
  final String? linkedStudentId;
  bool mustChangePassword;

  /// RBAC staff role keys (see [StaffRoles]) granted to this account.
  /// Multiple roles combine into one permission set at login.
  List<String> staffRoles;

  /// Effective permissions stamped at assign/login (supports custom roles).
  List<String> staffPermissions;
}

enum PasswordStrength { empty, weak, medium, strong }

class AuthService {
  /// Debug-only demo password. Release builds never return this value.
  /// Below [minPasswordLength] so cloud school-login rejects it if leaked.
  static String get demoPassword =>
      kDebugMode ? '1234' : passwordRedactedMarker;

  /// Public sandbox student login (local seed only, never pushed to cloud).
  static const demoStudentUsername = 'demo.student';
  static const demoStudentSchoolId = 'TB-001';
  static String get demoStudentPassword =>
      kDebugMode ? 'Welcome12!' : passwordRedactedMarker;

  /// Public sandbox transport-driver login (local seed only).
  static const demoDriverUsername = 'demo.driver';
  static const demoDriverPhone = '0911667788';
  static const demoDriverSchoolId = demoStudentSchoolId;
  static String get demoDriverPassword => demoStudentPassword;
  static const minPasswordLength = 10;

  static const _deniedPasswords = {
    'welcome12!',
    'welcome1',
    '1234',
    '123456',
    '12345678',
    '1234567890',
    'password',
    'password1',
    'admin123',
    'admin123456',
    'qwerty',
    'letmein',
    'eduaba@2026',
  };

  static bool isDeniedPassword(String password) =>
      _deniedPasswords.contains(password.trim().toLowerCase());

  /// Null when [password] meets the live school-login policy.
  static String? passwordPolicyError(String password, {String? username}) {
    if (password.length < minPasswordLength) {
      return 'Password must be at least $minPasswordLength characters.';
    }
    if (isDeniedPassword(password)) {
      return 'Choose a stronger password.';
    }
    if (!RegExp(r'[a-z]').hasMatch(password) ||
        !RegExp(r'[A-Z]').hasMatch(password) ||
        !RegExp(r'[0-9]').hasMatch(password) ||
        !RegExp(r'[^A-Za-z0-9]').hasMatch(password)) {
      return 'Password must include upper, lower, number, and symbol.';
    }
    final user = (username ?? '').trim().toLowerCase();
    if (user.length >= 4 && password.toLowerCase().contains(user)) {
      return 'Password must not contain the username.';
    }
    return null;
  }

  static bool meetsPasswordPolicy(String password, {String? username}) =>
      passwordPolicyError(password, username: username) == null;

  /// Live strength shown under new-password fields while a role types.
  static PasswordStrength passwordStrength(
    String password, {
    String? username,
  }) {
    if (password.isEmpty) return PasswordStrength.empty;
    final hasLen = password.length >= minPasswordLength;
    final hasUpper = RegExp(r'[A-Z]').hasMatch(password);
    final hasDigit = RegExp(r'[0-9]').hasMatch(password);
    final hasSpecial = RegExp(r'[^A-Za-z0-9]').hasMatch(password);
    if (!hasLen || !hasUpper || !hasDigit || !hasSpecial) {
      return PasswordStrength.weak;
    }
    if (passwordPolicyError(password, username: username) != null) {
      return PasswordStrength.medium;
    }
    return PasswordStrength.strong;
  }

  static String? _requireEmail(String? email) {
    return EmailUtils.isRealMailbox(email) ? null : 'invalid_email';
  }

  static String? _normalizedEmail(String? email) =>
      EmailUtils.userFacing(email);
  static const passwordRedactedMarker = '__REDACTED__';

  /// Release-safe fallback when a registry record has no password.
  /// Debug keeps [demoPassword] for local smoke accounts only.
  static String driverPasswordFallback({required bool debugMode}) =>
      debugMode ? demoPassword : passwordRedactedMarker;

  static const _tempUpper = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
  static const _tempLower = 'abcdefghijkmnopqrstuvwxyz';
  static const _tempDigits = '23456789';
  static const _tempSymbols = '!@#\$%';

  /// Unique temporary password that always satisfies [passwordPolicyError].
  static String generateTempPassword({int length = 14}) {
    final n = length < minPasswordLength ? minPasswordLength : length;
    final random = Random.secure();
    const all = '$_tempUpper$_tempLower$_tempDigits$_tempSymbols';
    final chars = <String>[
      _tempUpper[random.nextInt(_tempUpper.length)],
      _tempLower[random.nextInt(_tempLower.length)],
      _tempDigits[random.nextInt(_tempDigits.length)],
      _tempSymbols[random.nextInt(_tempSymbols.length)],
      ...List.generate(n - 4, (_) => all[random.nextInt(all.length)]),
    ]..shuffle(random);
    return chars.join();
  }

  /// Persistable secret: keep [stored] when it already meets policy.
  static String usableTempPassword(String? stored) {
    final value = stored?.trim() ?? '';
    if (meetsPasswordPolicy(value)) return value;
    return generateTempPassword();
  }

  static const supportPhone = '+251911646444';
  static const supportEmail = 'nebila310@gmail.com';

  /// Last cloud-login detail for the APK error banner (web keeps short codes).
  static String? lastCloudLoginDetail;

  static const roleTeacher = 'teacher';
  static const roleParent = 'parent';
  static const roleAdmin = 'admin';
  static const roleDriver = 'driver';
  static const roleStudent = 'student';

  /// Login-tile / dashboard key for administration staff (not a cloud roleKey).
  /// Cloud auth still uses [roleTeacher]; routing uses [isAdministrationStaff].
  static const roleStaff = 'staff';

  static const roles = [
    roleTeacher,
    roleParent,
    roleStudent,
    roleAdmin,
    roleDriver,
  ];

  /// Roles shown on the login screen. [roleStaff] and [roleTeacher] both
  /// authenticate with cloud roleKey `teacher`, then land on different homes.
  static const loginRoles = [
    roleTeacher,
    roleStaff,
    roleParent,
    roleStudent,
    roleAdmin,
    roleDriver,
  ];

  /// Maps a login-tile selection to the cloud/account `roleKey`.
  static String apiRoleKeyForLogin(String loginRole) {
    if (loginRole == roleStaff) return roleTeacher;
    return loginRole;
  }

  /// Teacher vs Administration Staff share `roleKey=teacher` in the account.
  /// The tile tells school-login which desk to open when one phone is reused.
  static String? loginDeskForRole(String loginRole) {
    if (loginRole == roleStaff) return 'staff';
    if (loginRole == roleTeacher) return 'teacher';
    return null;
  }

  static bool? preferStaffFromLoginDesk(String? loginDesk) {
    switch (loginDesk?.trim().toLowerCase()) {
      case 'staff':
        return true;
      case 'teacher':
        return false;
      default:
        return null;
    }
  }

  /// Login username for a new classroom or administration-staff desk.
  /// The first use of a phone keeps the phone key; the complementary second
  /// desk gets `.staff` or `.teacher` so cloud document ids stay distinct.
  static String loginUsernameForNewTeacherDesk({
    required String phone,
    required String schoolId,
    required bool asStaff,
    String? excludingTeacherId,
  }) {
    final phoneKey = PhoneUtils.loginKey(phone);
    final sid = schoolId.trim().toUpperCase();
    final exclude = excludingTeacherId?.trim().toUpperCase() ?? '';
    final registryHits = TeacherRegistryService.instance
        .teachersForSchool(sid)
        .where(
          (t) =>
              PhoneUtils.matches(t.phone, phoneKey) &&
              (exclude.isEmpty || t.teacherId.toUpperCase() != exclude),
        )
        .toList();
    final userHits = _users.values
        .where(
          (u) =>
              u.roleKey == roleTeacher &&
              (u.schoolId ?? '').trim().toUpperCase() == sid &&
              PhoneUtils.matches(u.phone, phoneKey) &&
              (exclude.isEmpty ||
                  (u.linkedTeacherId ?? '').trim().toUpperCase() != exclude),
        )
        .toList();
    if (registryHits.isEmpty && userHits.isEmpty) return phoneKey;
    return asStaff
        ? dualDeskStaffUsername(phoneKey)
        : dualDeskClassroomUsername(phoneKey);
  }

  /// Identifier sent to school-login. Emails and Ethiopian mobiles are
  /// normalized; mixed usernames like `Sami1013` / `STU-1013` stay intact.
  ///
  /// Never digits-only a username. `PhoneUtils.loginKey('Sami1013')` is
  /// `1013`, which school-login cannot resolve as SAMI ABDULAZIZ.
  static String normalizeLoginIdentifier(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    if (isDualDeskUsername(trimmed)) return trimmed.toLowerCase();
    final email = EmailUtils.normalize(trimmed);
    if (email != null) return email;
    final phone = PhoneUtils.normalizeLocal(trimmed);
    if (phone != null) return phone;
    return trimmed;
  }

  /// Administration / custom staff (has assigned staffRoles), not classroom-only.
  static bool get isAdministrationStaff {
    final user = currentUser;
    if (user == null || user.roleKey != roleTeacher) return false;
    if (user.staffRoles.isNotEmpty || user.staffPermissions.isNotEmpty) {
      return true;
    }
    // OWN-0001 / GM- / VP- ids are administration staff even when a browser
    // refresh rebuilt the session from a teacher JWT without staffRoles.
    final inferred = StaffRoles.roleKeyFromTeacherId(
      user.linkedTeacherId ?? '',
    );
    if (inferred != null) {
      user.staffRoles = [inferred];
      return true;
    }
    // Fallback: teacher_registry may still hold roles if auth doc was wiped.
    final record = TeacherRegistryService.instance.resolveForAuthUser(
      linkedTeacherId: user.linkedTeacherId,
      username: user.username,
      phone: user.phone,
      schoolId: activeSchoolId ?? user.schoolId,
    );
    if (record == null) return false;
    final recovered = TeacherRegistryService.recoveredStaffRolesFor(record);
    if (recovered.isEmpty) return false;
    user.staffRoles = List<String>.from(recovered);
    return true;
  }

  /// Classroom teacher account (no administration staffRoles).
  static bool get isClassroomTeacher {
    final user = currentUser;
    if (user == null || user.roleKey != roleTeacher) return false;
    return !isAdministrationStaff;
  }

  static final Map<String, RegisteredUser> _users = {
    if (kDebugMode) ...{
      demoDriverPhone: RegisteredUser(
        username: demoDriverPhone,
        password: demoDriverPassword,
        roleKey: roleDriver,
        email: 'demo.driver@mayaschool.et',
        phone: demoDriverPhone,
        fullName: 'Alemayehu T.',
        schoolId: demoDriverSchoolId,
        linkedDriverId: 'DRV-1001',
      ),
      demoDriverUsername: RegisteredUser(
        username: demoDriverUsername,
        password: demoDriverPassword,
        roleKey: roleDriver,
        email: 'demo.driver@mayaschool.et',
        phone: demoDriverPhone,
        fullName: 'Alemayehu T.',
        schoolId: demoDriverSchoolId,
        linkedDriverId: 'DRV-1001',
      ),
      'transport': RegisteredUser(
        username: 'transport',
        password: demoDriverPassword,
        roleKey: roleDriver,
        email: 'demo.driver@mayaschool.et',
        phone: demoDriverPhone,
        fullName: 'Alemayehu T.',
        schoolId: demoDriverSchoolId,
        linkedDriverId: 'DRV-1001',
      ),
      demoStudentUsername: RegisteredUser(
        username: demoStudentUsername,
        password: demoStudentPassword,
        roleKey: roleStudent,
        email: 'demo.student@mayaschool.et',
        fullName: 'Sara Bekele',
        schoolId: demoStudentSchoolId,
        linkedStudentId: 'STU-1001',
      ),
      'teacher': RegisteredUser(
        username: 'teacher',
        password: demoPassword,
        roleKey: roleTeacher,
        email: 'teacher@mayaschool.et',
        phone: '0911000001',
        fullName: 'Miss Belen',
        schoolId: 'TB-001',
        linkedTeacherId: 'TCH-1001',
      ),
      'parent': RegisteredUser(
        username: 'parent',
        password: demoPassword,
        roleKey: roleParent,
        email: 'parent@mayaschool.et',
        phone: '0911000002',
        fullName: 'Mr. Bekele',
        schoolId: 'TB-001',
        linkedStudentIds: ['STU-1001', 'STU-1002'],
      ),
      'admin': RegisteredUser(
        username: 'admin',
        password: demoPassword,
        roleKey: roleAdmin,
        email: 'admin@mayaschool.et',
        phone: '0911000003',
        fullName: 'School Admin',
        schoolId: 'TB-001',
      ),
      'driver': RegisteredUser(
        username: 'driver',
        password: demoPassword,
        roleKey: roleDriver,
        email: 'driver@mayaschool.et',
        phone: '0911667788',
        fullName: 'Alemayehu T.',
        schoolId: 'TB-001',
        linkedDriverId: 'DRV-1001',
      ),
      'student': RegisteredUser(
        username: 'student',
        password: demoPassword,
        roleKey: roleStudent,
        email: 'student@mayaschool.et',
        fullName: 'Sara Bekele',
        schoolId: 'TB-001',
        linkedStudentId: 'STU-1001',
      ),
    },
  };

  /// Phone logins for registry staff + demo aliases (`transport` = driver).
  static void ensureRegistryLoginAccounts() {
    for (final driver in DriverRegistryService.instance.getAllDrivers()) {
      _upsertDriverLoginFromRegistry(driver);
    }

    for (final teacher in TeacherRegistryService.instance.getAllTeachers()) {
      final phone = teacher.phone?.trim();
      if (phone == null || phone.isEmpty) continue;
      final storedLogin = teacher.loginUsername?.trim().toLowerCase() ?? '';
      final key = storedLogin.isNotEmpty
          ? storedLogin
          : PhoneUtils.loginKey(phone);
      if (_users.containsKey(key) && _users[key]!.roleKey != roleTeacher) {
        continue;
      }
      final existingOwner = _users[key]?.linkedTeacherId?.trim().toUpperCase();
      if (existingOwner != null &&
          existingOwner.isNotEmpty &&
          existingOwner != teacher.teacherId.trim().toUpperCase()) {
        continue;
      }
      final pass = (teacher.initialPassword?.trim().isNotEmpty ?? false)
          ? teacher.initialPassword!.trim()
          : (kDebugMode ? demoPassword : passwordRedactedMarker);
      mergePersistedUser(
        RegisteredUser(
          username: key,
          password: pass,
          roleKey: roleTeacher,
          email: teacher.email,
          phone: PhoneUtils.normalizeLocal(phone),
          schoolId: teacher.schoolId,
          fullName: teacher.fullName,
          linkedTeacherId: teacher.teacherId,
          staffRoles: teacher.staffRoles,
        ),
      );
    }

    if (kDebugMode) {
      const adminPhone = '0911000003';
      final adminKey = PhoneUtils.loginKey(adminPhone);
      _users[adminKey] = RegisteredUser(
        username: adminKey,
        password: demoPassword,
        roleKey: roleAdmin,
        email: 'admin@mayaschool.et',
        phone: adminPhone,
        fullName: 'School Admin',
        schoolId: 'TB-001',
      );

      final demoDriver = _users['driver'];
      if (demoDriver != null) {
        _users['transport'] = RegisteredUser(
          username: 'transport',
          password: demoDriver.password,
          roleKey: roleDriver,
          email: demoDriver.email,
          phone: demoDriver.phone,
          schoolId: demoDriver.schoolId,
          fullName: demoDriver.fullName,
          linkedDriverId: demoDriver.linkedDriverId,
        );
      }

      final sara = StudentRegistryService.instance.lookupAnyById('STU-1001');
      if (sara != null &&
          !StudentAccountService.instance.hasPortalAccount(sara)) {
        StudentRegistryService.instance.updateStudent(
          sara.copyWith(
            loginUsername: 'student',
            portalAccountStatus: StudentAccountStatus.active,
            firstLoginCompleted: true,
          ),
        );
      }
    }
  }

  static const _demoOnlyUsernames = {
    'teacher',
    'parent',
    'admin',
    'driver',
    'transport',
    'student',
    demoStudentUsername,
    demoDriverUsername,
    demoDriverPhone,
  };

  /// Rebuilds phone logins from staff registries and saves them on this device.
  ///
  /// [pushCloud] is only for a real staff edit. Login, pull, and a full
  /// registry dump must pass false: echoing every saved login through
  /// `app_auth_accounts` is the single-row `write_denied` and
  /// "new row violates row-level security policy" burst.
  /// Cloud profile sync never sends a password. Reset password is the only
  /// admin path that replaces the live login hash.
  static Future<void> persistRegistryLoginAccounts({
    bool pushCloud = false,
  }) async {
    ensureRegistryLoginAccounts();
    await AuthPersistenceService.instance.saveAll();
    if (!pushCloud || !SupabaseBootstrap.isInitialized) return;
    for (final user in _users.values) {
      final key = user.username.toLowerCase();
      if (_demoOnlyUsernames.contains(key)) continue;
      // Directory saves refresh the account profile only. A leftover
      // initialPassword must not replace the live Reset password hash.
      final storedPassword = user.password;
      user.password = passwordRedactedMarker;
      try {
        await AuthPersistenceService.instance.syncUserToCloud(user);
      } finally {
        user.password = storedPassword;
      }
    }
  }

  static String? _pendingOtp;
  static String? _pendingOtpUser;
  static RegisteredUser? currentUser;
  static String? sessionSchoolId;

  /// Access-scope claims from Cloud login (used for Firestore query constraints).
  static List<String> cloudLinkedClassNames = const [];
  static List<String> cloudLinkedStudentNames = const [];
  static List<String> cloudAssignedClassNames = const [];

  static Map<String, RegisteredUser> get allUsers => _users;

  static void applyCloudAccessScope({
    List<String>? linkedClassNames,
    List<String>? linkedStudentNames,
    List<String>? assignedClassNames,
    List<String>? linkedStudentIds,
  }) {
    if (linkedClassNames != null) {
      cloudLinkedClassNames = List<String>.from(linkedClassNames);
    }
    if (linkedStudentNames != null) {
      cloudLinkedStudentNames = List<String>.from(linkedStudentNames);
    }
    if (assignedClassNames != null) {
      cloudAssignedClassNames = List<String>.from(assignedClassNames);
    }
    if (linkedStudentIds != null && currentUser?.roleKey == roleParent) {
      currentUser!.linkedStudentIds = List<String>.from(linkedStudentIds);
      final key = currentUser!.username.toLowerCase();
      _users[key]?.linkedStudentIds = List<String>.from(linkedStudentIds);
    }
  }

  static void clearCloudAccessScope() {
    cloudLinkedClassNames = const [];
    cloudLinkedStudentNames = const [];
    cloudAssignedClassNames = const [];
  }

  /// Mirrors `public.jwt_can_read_all_school_data()` so office desks that
  /// authenticate as cloud `teacher` still pull school-wide rows.
  /// Classroom teachers and Staff (no school-wide permission) stay class-scoped.
  static bool get mayReadAllSchoolData {
    final user = currentUser;
    if (user == null) return false;
    if (user.roleKey == roleAdmin) return true;
    if (user.staffRoles.contains(StaffRoles.fullAccess)) return true;
    return hasPermission(SchoolPermissions.viewAllSchoolData) ||
        hasPermission(SchoolPermissions.viewAllDepartments);
  }

  /// Class names the signed-in parent/teacher/student may sync from cloud.
  static List<String> accessClassNamesForSync() {
    final user = currentUser;
    if (user == null) return const [];
    if (user.roleKey == roleParent) {
      final fromKids = <String>{};
      for (final id in activeLinkedStudentIds()) {
        final student =
            StudentRegistryService.instance.lookupById(id) ??
            StudentRegistryService.instance.lookupAnyById(id);
        final className = student?.className.trim();
        if (className != null && className.isNotEmpty) {
          fromKids.add(className);
        }
      }
      for (final name in cloudLinkedClassNames) {
        final trimmed = name.trim();
        if (trimmed.isNotEmpty) fromKids.add(trimmed);
      }
      if (fromKids.isNotEmpty) return fromKids.toList();
      return const [];
    }
    if (user.roleKey == roleStudent) {
      final student =
          StudentRegistryService.instance.lookupAnyById(
            (user.linkedStudentId ?? '').trim(),
          ) ??
          StudentRegistryService.instance.lookupByLoginUsername(user.username);
      final names = <String>{};
      final className = student?.className.trim();
      if (className != null && className.isNotEmpty) names.add(className);
      for (final name in cloudLinkedClassNames) {
        final trimmed = name.trim();
        if (trimmed.isNotEmpty) names.add(trimmed);
      }
      return names.toList();
    }
    if (user.roleKey == roleTeacher) {
      final names = <String>{};
      final record = TeacherRegistryService.instance.resolveForAuthUser(
        linkedTeacherId: user.linkedTeacherId,
        username: user.username,
        phone: user.phone,
        schoolId: activeSchoolId ?? user.schoolId,
      );
      if (record != null) {
        names.addAll(record.assignedClassNames);
      }
      for (final name in cloudAssignedClassNames) {
        final trimmed = name.trim();
        if (trimmed.isNotEmpty) names.add(trimmed);
      }
      return names.toList();
    }
    return const [];
  }

  /// Compact and `Grade N` spellings of [accessClassNamesForSync] for cloud
  /// `className` `whereIn` queries (capped).
  static List<String> cloudClassNameQueryValues() {
    return StudentRegistryService.expandClassNameQueryValues(
      accessClassNamesForSync(),
    );
  }

  static bool get usesScopedCloudReads {
    if (mayReadAllSchoolData) return false;
    final role = currentUser?.roleKey;
    return role == roleParent || role == roleTeacher || role == roleStudent;
  }

  static void mergePersistedUser(RegisteredUser incoming) {
    final key = incoming.username.toLowerCase();
    final existing = _users[key];

    var linkedDriverId = incoming.linkedDriverId;
    if (incoming.roleKey == roleDriver &&
        (linkedDriverId == null || linkedDriverId.trim().isEmpty)) {
      linkedDriverId =
          existing?.linkedDriverId ??
          DriverRegistryService.instance
              .resolveForAuthUser(
                username: incoming.username,
                phone: incoming.phone ?? existing?.phone,
                schoolId: incoming.schoolId ?? existing?.schoolId,
              )
              ?.driverId;
    }

    var linkedTeacherId = incoming.linkedTeacherId;
    if (incoming.roleKey == roleTeacher &&
        (linkedTeacherId == null || linkedTeacherId.trim().isEmpty)) {
      linkedTeacherId =
          existing?.linkedTeacherId ??
          TeacherRegistryService.instance
              .resolveForAuthUser(
                username: incoming.username,
                phone: incoming.phone ?? existing?.phone,
                schoolId: incoming.schoolId ?? existing?.schoolId,
              )
              ?.teacherId;
    }

    var linkedStudentId = incoming.linkedStudentId;
    if (incoming.roleKey == roleStudent &&
        (linkedStudentId == null || linkedStudentId.trim().isEmpty)) {
      linkedStudentId =
          existing?.linkedStudentId ??
          StudentRegistryService.instance
              .lookupByLoginUsername(incoming.username)
              ?.studentId;
    }

    final incomingPassword = incoming.password;
    final keepExistingPassword =
        incomingPassword == passwordRedactedMarker || incomingPassword.isEmpty;
    final merged = RegisteredUser(
      username: incoming.username,
      password: keepExistingPassword
          ? (existing?.password ?? passwordRedactedMarker)
          : incomingPassword,
      roleKey: incoming.roleKey,
      email: incoming.email ?? existing?.email,
      phone: incoming.phone ?? existing?.phone,
      schoolId: incoming.schoolId ?? existing?.schoolId,
      fullName: incoming.fullName ?? existing?.fullName,
      linkedStudentIds: incoming.linkedStudentIds.isNotEmpty
          ? incoming.linkedStudentIds
          : (existing?.linkedStudentIds ?? const []),
      linkedTeacherId: linkedTeacherId,
      linkedAdminId: incoming.linkedAdminId ?? existing?.linkedAdminId,
      linkedDriverId: linkedDriverId,
      linkedStudentId: linkedStudentId,
      mustChangePassword:
          incoming.mustChangePassword ||
          (existing?.mustChangePassword ?? false),
      staffRoles: incoming.staffRoles.isNotEmpty
          ? incoming.staffRoles
          : (existing?.staffRoles ?? const []),
      staffPermissions: incoming.staffPermissions.isNotEmpty
          ? incoming.staffPermissions
          : (existing?.staffPermissions ?? const []),
    );

    _users[key] = merged;

    if (currentUser?.username.toLowerCase() == key) {
      currentUser = merged;
      alignTeacherSessionWithRegistry();
      alignDriverSessionWithRegistry();
    }
  }

  static Future<void> _persistUser(RegisteredUser user) async {
    await AuthPersistenceService.instance.saveAll();
    await AuthPersistenceService.instance.syncUserToCloud(user);
  }

  static final ValueNotifier<int> sessionListenable = ValueNotifier<int>(0);

  /// Bumped on each [setSession] and [clearSession] so in-flight sync from an
  /// old login cannot start work for a newer session.
  static int _sessionGeneration = 0;

  static int get sessionGeneration => _sessionGeneration;

  static bool isCurrentGeneration(int generation) =>
      generation == _sessionGeneration;

  static bool isLiveGeneration(int generation) =>
      isCurrentGeneration(generation) && currentUser != null;

  static int _bumpSessionGeneration() => ++_sessionGeneration;

  static const _sessionCleanupTimeout = Duration(seconds: 4);

  static void setSession(RegisteredUser user) {
    _bumpSessionGeneration();
    currentUser = user;
    sessionListenable.value++;
    unawaited(_hydrateRoleCatalog());
  }

  static Future<void> _hydrateRoleCatalog() async {
    final generation = _sessionGeneration;
    final schoolId = currentUser?.schoolId ?? activeSchoolId;
    await SchoolRoleCatalogService.instance.reload(schoolId);
    if (!isCurrentGeneration(generation) || currentUser == null) return;
    sessionListenable.value++;
  }

  // —— RBAC (staff role templates + combined permissions) ——

  /// Whether the signed-in user holds [permission].
  ///
  /// The school owner (roleKey 'admin') implicitly holds every permission,
  /// as does anyone granted the Full Access staff role. Staff members get
  /// the union of their role templates. This mirrors the server-side
  /// enforcement in the write-guard; UI gating only.
  static bool hasPermission(String permission) {
    final user = currentUser;
    if (user == null) return false;
    if (user.roleKey == roleAdmin) return true;
    if (user.staffRoles.contains(StaffRoles.fullAccess)) return true;
    // Prefer live role catalog over stamped staffPermissions (stamped lists
    // often still include removed "always-on" ERP extras from older creates).
    final fromRoles = SchoolRoleCatalogService.instance.permissionsForRoles(
      user.staffRoles,
    );
    if (fromRoles.isNotEmpty) return fromRoles.contains(permission);
    return user.staffPermissions.contains(permission);
  }

  /// Whether the signed-in user holds any of [permissions].
  static bool hasAnyPermission(Iterable<String> permissions) =>
      permissions.any(hasPermission);

  /// Combined permission set of the signed-in user (empty when logged out).
  static Set<String> get currentPermissions {
    final user = currentUser;
    if (user == null) return const {};
    if (user.roleKey == roleAdmin ||
        user.staffRoles.contains(StaffRoles.fullAccess)) {
      return SchoolPermissions.all;
    }
    final fromRoles = SchoolRoleCatalogService.instance.permissionsForRoles(
      user.staffRoles,
    );
    if (fromRoles.isNotEmpty) return fromRoles;
    return user.staffPermissions.toSet();
  }

  /// Only the school owner may grant/revoke owner-only roles (Full Access).
  static bool get canAssignFullAccess => currentUser?.roleKey == roleAdmin;

  /// Whether the signed-in user may open the Role Permissions page and save
  /// module rights for other roles. Full Access / General Manager only after
  /// the school owner turns that on.
  static bool get canConfigureRolePermissions =>
      currentUser?.roleKey == roleAdmin ||
      SchoolRoleCatalogService.instance.currentUserIsRolePermissionDelegate;

  /// Whether the signed-in user may open the role-assignment UI at all.
  static bool get canAssignStaffRoles =>
      currentUser?.roleKey == roleAdmin ||
      hasPermission(SchoolPermissions.assignRoles);

  static void applySchoolContext(String loginSchoolId) {
    final trimmed = loginSchoolId.trim();
    sessionSchoolId = trimmed.isNotEmpty ? trimmed : currentUser?.schoolId;
    LoginChromeBrand.apply(schoolId: sessionSchoolId ?? '');
  }

  static String? get activeSchoolId => sessionSchoolId ?? currentUser?.schoolId;

  /// Uppercase school id for roster reads. Empty / missing means "no school"
  /// so lists must not fall back to every school on the device.
  static String? scopedSchoolId([String? schoolId]) {
    final raw = (schoolId ?? activeSchoolId ?? '').trim();
    return raw.isEmpty ? null : raw.toUpperCase();
  }

  static String get schoolDisplayName =>
      SchoolRegistryService.instance.displayName(activeSchoolId);

  static bool get hasValidSchoolContext =>
      SchoolRegistryService.instance.isValid(activeSchoolId);

  /// Login/signup error code for blocked schools, or null if OK.
  static String? schoolAccessError(String? schoolId) {
    return switch (SchoolRegistryService.instance.accessBlockFor(schoolId)) {
      SchoolAccessBlock.notFound => 'school_not_found',
      SchoolAccessBlock.inactive => 'school_inactive',
      SchoolAccessBlock.suspended => 'school_suspended',
      SchoolAccessBlock.expired => 'school_expired',
      null => null,
    };
  }

  static bool isPublicDemoStudentLogin({
    required String roleKey,
    required String username,
    required String password,
    String? schoolId,
  }) {
    if (!kDebugMode) return false;
    return roleKey == roleStudent &&
        username.trim().toLowerCase() == demoStudentUsername &&
        password == demoStudentPassword &&
        (schoolId ?? '').trim().toUpperCase() == demoStudentSchoolId;
  }

  static bool get isPublicDemoStudentSession {
    if (!kDebugMode) return false;
    final user = currentUser;
    if (user == null || user.roleKey != roleStudent) return false;
    return user.username.toLowerCase() == demoStudentUsername &&
        (user.schoolId ?? '').toUpperCase() == demoStudentSchoolId;
  }

  static void preparePublicDemoStudentSession() {
    SchoolRegistryService.instance.ensureLocalDemoSchool();
    StudentRegistryService.instance.ensureLocalDemoStudent();
  }

  static bool isPublicDemoDriverLogin({
    required String roleKey,
    required String username,
    required String password,
    String? schoolId,
  }) {
    if (!kDebugMode) return false;
    if (roleKey != roleDriver) return false;
    if (password != demoDriverPassword) return false;
    if ((schoolId ?? '').trim().toUpperCase() != demoDriverSchoolId) {
      return false;
    }
    final raw = username.trim().toLowerCase();
    final phone =
        PhoneUtils.normalizeLocal(username) ?? PhoneUtils.loginKey(username);
    return raw == demoDriverUsername ||
        raw == 'transport' ||
        phone == demoDriverPhone;
  }

  static bool get isPublicDemoDriverSession {
    if (!kDebugMode) return false;
    final user = currentUser;
    if (user == null || user.roleKey != roleDriver) return false;
    if ((user.schoolId ?? '').toUpperCase() != demoDriverSchoolId) return false;
    final name = user.username.toLowerCase();
    return name == demoDriverUsername ||
        name == 'transport' ||
        name == demoDriverPhone ||
        PhoneUtils.matches(user.phone, demoDriverPhone);
  }

  static void preparePublicDemoDriverSession() {
    SchoolRegistryService.instance.ensureLocalDemoSchool();
    DriverRegistryService.instance.ensureLocalDemoDriver();
    _ensurePublicDemoDriverUsers();
  }

  static void _ensurePublicDemoDriverUsers() {
    RegisteredUser make(String username) => RegisteredUser(
      username: username,
      password: demoDriverPassword,
      roleKey: roleDriver,
      email: 'demo.driver@mayaschool.et',
      phone: demoDriverPhone,
      fullName: 'Alemayehu T.',
      schoolId: demoDriverSchoolId,
      linkedDriverId: 'DRV-1001',
    );
    _users[demoDriverPhone] = make(demoDriverPhone);
    _users[demoDriverUsername] = make(demoDriverUsername);
    _users['transport'] = make('transport');
  }

  static bool restoreSession(String username, {String? schoolId}) {
    final user = _findUser(username);
    if (user == null) return false;

    if (user.username.toLowerCase() == demoStudentUsername) {
      preparePublicDemoStudentSession();
    }
    if (user.roleKey == roleDriver &&
        (user.schoolId ?? schoolId ?? '').toUpperCase() == demoDriverSchoolId &&
        (user.username.toLowerCase() == demoDriverUsername ||
            user.username.toLowerCase() == 'transport' ||
            user.username == demoDriverPhone ||
            PhoneUtils.matches(user.phone, demoDriverPhone))) {
      preparePublicDemoDriverSession();
    }

    setSession(user);
    applySchoolContext(schoolId ?? user.schoolId ?? '');
    if (!hasValidSchoolContext) {
      currentUser = null;
      sessionSchoolId = null;
      sessionListenable.value++;
      return false;
    }

    alignTeacherSessionWithRegistry();
    alignDriverSessionWithRegistry();
    EnrollmentService.instance.ensureSeeded();
    return true;
  }

  /// Invalidates the session generation immediately, then stops live sync and
  /// awaits cloud/realtime cleanup (with a short timeout) so an old Future
  /// cannot restart services for the next user.
  static Future<void> clearSession() async {
    final logoutGeneration = _bumpSessionGeneration();
    RoleCloudLiveSync.stop();
    try {
      await SessionResourceCleanup.onLogout().timeout(_sessionCleanupTimeout);
    } catch (_) {}
    currentUser = null;
    sessionSchoolId = null;
    clearCloudAccessScope();
    MaterialAccessService.instance.reset();
    AppLockService.instance.handleLogout();
    CloudSyncProgressService.instance.reset();
    sessionListenable.value++;

    try {
      await RealtimeMessagingBootstrap.onSessionEnded().timeout(
        _sessionCleanupTimeout,
      );
    } catch (_) {}
    if (!isCurrentGeneration(logoutGeneration)) return;

    try {
      await SchoolAuthCloudService.instance.signOutCloud().timeout(
        _sessionCleanupTimeout,
      );
    } catch (_) {}
    if (!isCurrentGeneration(logoutGeneration)) return;

    try {
      await SessionPrefsService.instance.clearActiveSession().timeout(
        _sessionCleanupTimeout,
      );
    } catch (_) {}
  }

  static List<String> activeLinkedStudentIds() {
    final user = currentUser;
    if (user == null) return [];
    if (user.roleKey == roleStudent) {
      final linked = user.linkedStudentId?.trim().toUpperCase();
      if (linked != null && linked.isNotEmpty) return [linked];
      return const [];
    }
    if (user.roleKey == roleParent) {
      EnrollmentService.instance.ensureSeeded();
      final approved = EnrollmentService.instance.approvedStudentIdsForParent(
        user.username,
      );
      final merged = <String>[];
      void add(String? raw) {
        final id = raw?.trim().toUpperCase() ?? '';
        if (id.isEmpty) return;
        if (merged.any((existing) => studentIdsMatch(existing, id))) return;
        merged.add(id);
      }

      for (final id in approved) {
        add(id);
      }
      for (final id in user.linkedStudentIds) {
        add(id);
      }
      return merged;
    }
    return user.linkedStudentIds;
  }

  static bool isParentAccessApproved() {
    final user = currentUser;
    if (user == null || user.roleKey != roleParent) return true;
    EnrollmentService.instance.ensureSeeded();
    if (EnrollmentService.instance.hasApprovedAccess(user.username)) {
      return true;
    }
    // New phone/browser: enrollment rows may not be local yet, but school-login
    // already stamped approved student IDs on the JWT / profile.
    return user.linkedStudentIds.any((id) => id.trim().isNotEmpty);
  }

  static bool isParentPendingApproval() {
    if (isParentAccessApproved()) return false;
    final user = currentUser;
    if (user == null || user.roleKey != roleParent) return false;
    EnrollmentService.instance.ensureSeeded();
    return EnrollmentService.instance.hasPendingOnly(user.username) ||
        EnrollmentService.instance
            .linksForParent(user.username)
            .any((l) => l.status == ParentLinkStatus.pending);
  }

  static void updateParentLinks(String username, List<String> studentIds) {
    final ids = studentIds
        .map((id) => id.trim().toUpperCase())
        .where((id) => id.isNotEmpty)
        .toList();
    final user = _users[username.toLowerCase()];
    if (user != null) {
      user.linkedStudentIds = List.from(ids);
      unawaited(_persistUser(user));
    }
    if (currentUser != null &&
        currentUser!.username.toLowerCase() == username.toLowerCase()) {
      currentUser!.linkedStudentIds = List.from(ids);
      sessionListenable.value++;
    }
  }

  static String displayNameForRole(String roleKey) {
    if (roleKey == roleTeacher || roleKey == roleStaff) {
      final record = TeacherRegistryService.instance.resolveForAuthUser(
        linkedTeacherId: currentUser?.linkedTeacherId,
        username: currentUser?.username,
        phone: currentUser?.phone,
        schoolId: activeSchoolId ?? currentUser?.schoolId,
      );
      if (record != null && record.fullName.isNotEmpty) {
        return record.fullName;
      }
    }
    if (roleKey == roleDriver) {
      final record = DriverRegistryService.instance.resolveForAuthUser(
        linkedDriverId: currentUser?.linkedDriverId,
        username: currentUser?.username,
        phone: currentUser?.phone,
        schoolId: activeSchoolId ?? currentUser?.schoolId,
      );
      if (record != null && record.fullName.isNotEmpty) {
        return record.fullName;
      }
    }
    if (roleKey == roleStudent) {
      final record = StudentAccountService.instance.recordForCurrentUser();
      if (record != null && record.fullName.isNotEmpty) {
        return record.fullName;
      }
    }
    final user = currentUser;
    if (user?.fullName != null && user!.fullName!.isNotEmpty) {
      return user.fullName!;
    }
    return switch (roleKey) {
      roleTeacher => 'Administration Staff',
      roleParent => 'Parent',
      roleAdmin => 'Admin',
      roleDriver => 'Transport',
      roleStudent => 'Student',
      _ => 'User',
    };
  }

  /// The signed-in person's own name. Never another role's directory entry
  /// or a generic role label when the account has a name or username.
  static String currentPersonName() {
    final user = currentUser;
    if (user == null) return 'User';

    final own = user.fullName?.trim();
    if (own != null && own.isNotEmpty) return own;

    final fromRole = displayNameForRole(user.roleKey).trim();
    const roleLabels = {
      'Administration Staff',
      'Parent',
      'Admin',
      'Transport',
      'Student',
      'User',
    };
    if (fromRole.isNotEmpty && !roleLabels.contains(fromRole)) {
      return fromRole;
    }

    final username = user.username.trim();
    if (username.isNotEmpty) return username;
    return fromRole.isNotEmpty ? fromRole : 'User';
  }

  /// Keeps login session aligned with the teacher staff registry.
  static void alignTeacherSessionWithRegistry() {
    final user = currentUser;
    if (user == null || user.roleKey != roleTeacher) return;

    final record = TeacherRegistryService.instance.resolveForAuthUser(
      linkedTeacherId: user.linkedTeacherId,
      username: user.username,
      phone: user.phone,
      schoolId: activeSchoolId ?? user.schoolId,
    );
    if (record == null) return;

    user.linkedTeacherId = record.teacherId;
    user.fullName = record.fullName;
    if (user.staffRoles.isEmpty) {
      final recovered = TeacherRegistryService.recoveredStaffRolesFor(record);
      if (recovered.isNotEmpty) {
        user.staffRoles = recovered;
      }
    }
    _users[user.username] = user;
  }

  /// Updates stored login profile after admin edits a teacher record.
  static void syncTeacherAuthProfile(AdminTeacherRecord teacher) {
    for (final user in _users.values) {
      if (user.roleKey != roleTeacher) continue;
      final matchesId =
          user.linkedTeacherId?.toUpperCase() ==
          teacher.teacherId.toUpperCase();
      if (!matchesId) continue;
      user.linkedTeacherId = teacher.teacherId;
      user.fullName = teacher.fullName;
      _users[user.username] = user;
      if (currentUser?.username == user.username) {
        alignTeacherSessionWithRegistry();
      }
    }
  }

  /// Keeps login session aligned with the driver transport registry.
  static void alignDriverSessionWithRegistry() {
    final user = currentUser;
    if (user == null || user.roleKey != roleDriver) return;

    final record = DriverRegistryService.instance.resolveForAuthUser(
      linkedDriverId: user.linkedDriverId,
      username: user.username,
      phone: user.phone,
      schoolId: activeSchoolId ?? user.schoolId,
    );
    if (record == null) return;

    user.linkedDriverId = record.driverId;
    user.fullName = record.fullName;
    _users[user.username] = user;
  }

  /// Driver ID for the signed-in transport account, resolved from registry.
  static String? get resolvedLinkedDriverId {
    alignDriverSessionWithRegistry();
    return currentUser?.linkedDriverId;
  }

  static void _upsertDriverLoginFromRegistry(AdminDriverRecord driver) {
    final phone = driver.phone?.trim();
    if (phone == null || phone.isEmpty) return;
    final key = PhoneUtils.loginKey(phone);
    final existing = _users[key];
    final pass = (driver.initialPassword?.trim().isNotEmpty ?? false)
        ? driver.initialPassword!.trim()
        : (existing?.password ?? driverPasswordFallback(debugMode: kDebugMode));
    _users[key] = RegisteredUser(
      username: key,
      password: pass,
      roleKey: roleDriver,
      email: driver.email ?? existing?.email,
      phone: PhoneUtils.normalizeLocal(phone),
      schoolId: driver.schoolId,
      fullName: driver.fullName,
      linkedDriverId: driver.driverId,
      mustChangePassword: existing?.mustChangePassword ?? false,
    );

    final loginAlias = driver.loginUsername?.trim().toLowerCase();
    for (final user in _users.values.toList()) {
      if (user.roleKey != roleDriver) continue;
      final matchesPhone = PhoneUtils.matches(user.phone, phone);
      final matchesAlias =
          loginAlias != null &&
          loginAlias.isNotEmpty &&
          user.username.toLowerCase() == loginAlias;
      if (!matchesPhone && !matchesAlias) continue;
      user.linkedDriverId = driver.driverId;
      user.fullName = driver.fullName;
      _users[user.username] = user;
    }
  }

  /// Updates stored login profile after admin edits a driver record.
  static void syncDriverAuthProfile(AdminDriverRecord driver) {
    _upsertDriverLoginFromRegistry(driver);
    for (final user in _users.values) {
      if (user.roleKey != roleDriver) continue;
      final matchesId =
          user.linkedDriverId?.toUpperCase() == driver.driverId.toUpperCase();
      final matchesPhone = PhoneUtils.matches(user.phone, driver.phone ?? '');
      if (!matchesId && !matchesPhone) continue;
      user.linkedDriverId = driver.driverId;
      user.fullName = driver.fullName;
      _users[user.username] = user;
      if (currentUser?.username == user.username) {
        alignDriverSessionWithRegistry();
      }
    }
  }

  /// Preferred login path: Cloud Function + custom token (release).
  /// Falls back to local validation only in debug when cloud is unavailable.
  static Future<String?> validateLoginAsync({
    required String roleKey,
    required String username,
    required String password,
    String? schoolId,
    String? totp,
    String? loginDesk,
  }) async {
    lastCloudLoginDetail = null;
    if (username.trim().isEmpty || password.isEmpty) {
      return 'empty';
    }

    if (isPublicDemoStudentLogin(
      roleKey: roleKey,
      username: username,
      password: password,
      schoolId: schoolId,
    )) {
      preparePublicDemoStudentSession();
      final localError = validateLogin(
        roleKey: roleKey,
        username: username,
        password: password,
        loginDesk: loginDesk,
      );
      if (localError == null) {
        await SessionPrefsService.instance.saveActiveSession();
      }
      return localError;
    }

    if (isPublicDemoDriverLogin(
      roleKey: roleKey,
      username: username,
      password: password,
      schoolId: schoolId,
    )) {
      preparePublicDemoDriverSession();
      final localError = validateLogin(
        roleKey: roleKey,
        username: username,
        password: password,
        loginDesk: loginDesk,
      );
      if (localError == null) {
        await SessionPrefsService.instance.saveActiveSession();
      }
      return localError;
    }

    final cloudUsername = normalizeLoginIdentifier(username);

    var cloudReady =
        SupabaseBootstrap.isInitialized ||
        await SupabaseBootstrap.tryInitialize(deferAnonymousAuth: true);
    if (!cloudReady && !kIsWeb) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      cloudReady = await SupabaseBootstrap.tryInitialize(
        deferAnonymousAuth: true,
      );
    }
    if (cloudReady) {
      final cloud = await SchoolAuthCloudService.instance.login(
        roleKey: roleKey,
        username: cloudUsername,
        password: password,
        schoolId: schoolId,
        totp: totp,
        loginDesk: loginDesk,
      );
      lastCloudLoginDetail = cloud.errorMessage;
      if (cloud.ok) {
        lastCloudLoginDetail = null;
        alignTeacherSessionWithRegistry();
        alignDriverSessionWithRegistry();
        EnrollmentService.instance.ensureSeeded();
        if (roleKey == roleStudent) {
          final user = currentUser;
          unawaited(
            StudentPortalAuditService.instance.log(
              action: StudentPortalAuditAction.login,
              schoolId: user?.schoolId ?? schoolId ?? '',
              studentId: user?.linkedStudentId,
              username: user?.username ?? username,
            ),
          );
        }
        await SessionPrefsService.instance.saveActiveSession();
        unawaited(AuthPersistenceService.instance.saveAll());
        return null;
      }

      // Supabase school-login unreachable → allow local accounts in debug /
      // when a matching offline profile already exists on this device.
      final cloudError = cloud.errorCode ?? 'invalid';
      if (cloudError == 'cloud_required') {
        final localError = validateLogin(
          roleKey: roleKey,
          username: username,
          password: password,
          schoolId: schoolId,
          loginDesk: loginDesk,
        );
        if (localError == null) {
          await SessionPrefsService.instance.saveActiveSession();
          return null;
        }
        return 'cloud_required';
      }
      if (!kDebugMode) {
        return cloudError;
      }
    } else if (!kDebugMode) {
      return 'cloud_required';
    }

    final localError = validateLogin(
      roleKey: roleKey,
      username: username,
      password: password,
      schoolId: schoolId,
      loginDesk: loginDesk,
    );
    if (localError == null) {
      await SessionPrefsService.instance.saveActiveSession();
    }
    return localError;
  }

  static String? validateLogin({
    required String roleKey,
    required String username,
    required String password,
    String? schoolId,
    String? loginDesk,
  }) {
    if (username.trim().isEmpty || password.isEmpty) {
      return 'empty';
    }

    final identifier = normalizeLoginIdentifier(username);

    final user = _findUser(
      identifier,
      roleKey: roleKey,
      schoolId: schoolId,
      preferStaff: preferStaffFromLoginDesk(loginDesk),
    );
    final passwordOk =
        user != null &&
        (_passwordMatches(user, password) ||
            _studentTemplatePasswordMatches(
              user: user,
              roleKey: roleKey,
              password: password,
              schoolId: schoolId,
            ));
    if (user == null || !passwordOk) {
      if (roleKey == roleStudent) {
        unawaited(
          StudentPortalAuditService.instance.log(
            action: StudentPortalAuditAction.loginFailed,
            schoolId: sessionSchoolId ?? activeSchoolId ?? '',
            studentId: identifier.toUpperCase().startsWith('STU-')
                ? identifier.toUpperCase()
                : null,
            username: identifier,
            detail: 'Invalid credentials',
          ),
        );
      }
      return 'invalid';
    }
    if (user.roleKey != roleKey) {
      return 'role_mismatch';
    }

    if (roleKey == roleStudent) {
      final student = _studentRecordForUser(user);
      if (student == null ||
          !StudentAccountService.instance.canLogin(student)) {
        return 'account_inactive';
      }
      if (!StudentAccountService.instance.isPortalEnabled(student.schoolId)) {
        return 'portal_disabled';
      }
      if (!_isBuiltInDemoStudent(user) &&
          !StudentAccountService.instance.isEligibleGrade(
            gradeLabel: student.grade,
            schoolId: student.schoolId,
          )) {
        return 'portal_grade';
      }
    }

    setSession(user);
    alignTeacherSessionWithRegistry();
    alignDriverSessionWithRegistry();
    EnrollmentService.instance.ensureSeeded();

    if (roleKey == roleStudent) {
      unawaited(
        StudentPortalAuditService.instance.log(
          action: StudentPortalAuditAction.login,
          schoolId: user.schoolId ?? '',
          studentId: user.linkedStudentId,
          username: user.username,
        ),
      );
    }
    return null;
  }

  static bool isUsernameTaken(String username) {
    return _findUser(username) != null;
  }

  static bool _passwordMatches(RegisteredUser user, String password) {
    return PasswordHashService.instance.verifyPassword(password, user.password);
  }

  /// School template is only for first login when no unique secret is stored.
  /// After Reset password, the issued unique password is the live one.
  static bool _studentTemplatePasswordMatches({
    required RegisteredUser user,
    required String roleKey,
    required String password,
    String? schoolId,
  }) {
    if (roleKey != roleStudent) return false;
    if (!StudentAccountService.instance.matchesSchoolTempPassword(
      password: password,
      schoolId: user.schoolId ?? schoolId,
    )) {
      return false;
    }
    if (meetsPasswordPolicy(user.password, username: user.username) &&
        !StudentAccountService.instance.matchesSchoolTempPassword(
          password: user.password,
          schoolId: user.schoolId ?? schoolId,
        )) {
      return false;
    }
    if (user.mustChangePassword) return true;
    return !isStoredPasswordVerifiable(user.password);
  }

  /// Cloud sessions keep `__REDACTED__` / empty locally, so Settings cannot
  /// prove the current password on-device. Those must go through school-login.
  static bool isStoredPasswordVerifiable(String stored) {
    final value = stored.trim();
    return value.isNotEmpty && value != passwordRedactedMarker;
  }

  static bool currentPasswordMatches(String entered) {
    final user = currentUser;
    if (user == null || entered.isEmpty) return false;
    if (!isStoredPasswordVerifiable(user.password)) return false;
    return _passwordMatches(user, entered);
  }

  /// Sara Bekele's sandbox login stays on Grade 4. Real students follow the
  /// school's portal grade.
  static bool _isBuiltInDemoStudent(RegisteredUser user) {
    final school = (user.schoolId ?? '').trim().toUpperCase();
    if (school != demoStudentSchoolId) return false;
    final name = user.username.trim().toLowerCase();
    return name == 'student' || name == demoStudentUsername;
  }

  static AdminStudentRecord? _studentRecordForUser(RegisteredUser user) {
    final linked = user.linkedStudentId?.trim().toUpperCase();
    if (linked != null && linked.isNotEmpty) {
      return StudentRegistryService.instance.lookupAnyById(linked);
    }
    return StudentRegistryService.instance.lookupByLoginUsername(user.username);
  }

  static RegisteredUser? findUser(String identifier) => _findUser(identifier);

  /// Login row for a directory staff member (linked id, then username).
  static RegisteredUser? findUserForTeacher(AdminTeacherRecord teacher) {
    final id = teacher.teacherId.trim().toUpperCase();
    final sid = teacher.schoolId.trim().toUpperCase();
    if (id.isNotEmpty) {
      for (final user in _users.values) {
        if ((user.linkedTeacherId ?? '').trim().toUpperCase() != id) continue;
        if (sid.isNotEmpty &&
            (user.schoolId ?? '').trim().toUpperCase() != sid) {
          continue;
        }
        return user;
      }
    }
    final login = teacher.loginUsername?.trim().toLowerCase() ?? '';
    if (login.isNotEmpty) {
      final byKey = _users[login];
      if (byKey != null) return byKey;
    }
    return null;
  }

  static RegisteredUser? _findUser(
    String identifier, {
    String? roleKey,
    String? schoolId,
    bool? preferStaff,
  }) {
    final trimmed = identifier.trim();
    final lower = trimmed.toLowerCase();
    if (lower == 'transport') {
      return _users['transport'] ?? _users['driver'];
    }

    final sid = schoolId?.trim().toUpperCase();
    bool schoolOk(RegisteredUser user) {
      if (sid == null || sid.isEmpty) return true;
      return (user.schoolId ?? '').trim().toUpperCase() == sid;
    }

    if (roleKey == roleStudent ||
        trimmed.toUpperCase().startsWith('STU-') ||
        RegExp(r'^\d+$').hasMatch(trimmed)) {
      for (final user in _users.values) {
        if (user.roleKey == roleStudent &&
            studentIdsMatch(user.linkedStudentId, trimmed) &&
            schoolOk(user)) {
          return user;
        }
      }
    }

    final matches = <RegisteredUser>[];
    for (final user in _users.values) {
      if (!schoolOk(user)) continue;
      final email = user.email;
      final matchesId =
          user.username.toLowerCase() == lower ||
          (email != null && email.isNotEmpty && email.toLowerCase() == lower) ||
          PhoneUtils.matches(user.phone, trimmed);
      if (!matchesId) continue;
      matches.add(user);
    }
    if (matches.isEmpty) return null;

    final exact = matches
        .where((u) => u.username.toLowerCase() == lower)
        .toList();
    // Typed `.staff` / `.teacher` must open that desk. A bare phone still
    // matches the first desk's username, so the login tile decides.
    if (isDualDeskUsername(lower) && exact.isNotEmpty) {
      if (roleKey != null) {
        final roleExact = exact.where((u) => u.roleKey == roleKey).toList();
        if (roleExact.isNotEmpty) return roleExact.first;
      }
      return exact.first;
    }

    Iterable<RegisteredUser> inRole = matches;
    if (roleKey != null) {
      final roleMatches = matches.where((u) => u.roleKey == roleKey);
      if (roleMatches.isNotEmpty) inRole = roleMatches;
    }

    if (preferStaff == true) {
      final staff = inRole.where((u) => u.staffRoles.isNotEmpty);
      if (staff.isNotEmpty) return staff.first;
    } else if (preferStaff == false) {
      final classroom = inRole.where((u) => u.staffRoles.isEmpty);
      if (classroom.isNotEmpty) return classroom.first;
    }
    if (exact.isNotEmpty) {
      if (roleKey != null) {
        final roleExact = exact.where((u) => u.roleKey == roleKey).toList();
        if (roleExact.isNotEmpty) return roleExact.first;
      }
      return exact.first;
    }
    return inRole.first;
  }

  static bool _accountExists(String identifier) =>
      _findUser(identifier) != null;

  static bool accountExists(String phoneOrUsername) {
    final key = PhoneUtils.loginKey(phoneOrUsername);
    return _accountExists(key);
  }

  /// First admin account registered for a school (platform onboarding).
  static RegisteredUser? adminUserForSchool(String? schoolId) {
    if (schoolId == null || schoolId.trim().isEmpty) return null;
    final id = schoolId.trim().toUpperCase();
    for (final user in _users.values) {
      if (user.roleKey == roleAdmin &&
          (user.schoolId?.toUpperCase() ?? '') == id) {
        return user;
      }
    }
    return null;
  }

  static void updateAdminPasswordForSchool(
    String schoolId,
    String newPassword,
  ) {
    final admin = adminUserForSchool(schoolId);
    if (admin != null) admin.password = newPassword;
  }

  static void updateAdminEmailForSchool(String schoolId, String? email) {
    final admin = adminUserForSchool(schoolId);
    if (admin != null) admin.email = _normalizedEmail(email);
  }

  static String? registerSchoolAdmin({
    required String schoolName,
    required String city,
    required String adminFullName,
    required String adminPhone,
    required String password,
    required String schoolId,
    String? adminEmail,
  }) {
    if (!PhoneUtils.isValidLoginPhone(adminPhone)) return 'invalid_phone';
    final typedEmail = (adminEmail ?? '').trim();
    if (typedEmail.isNotEmpty) {
      final emailError = _requireEmail(adminEmail);
      if (emailError != null) return emailError;
    }
    final key = PhoneUtils.loginKey(adminPhone);
    if (_accountExists(key)) return 'exists';
    if (passwordPolicyError(password, username: key) != null) {
      return 'password_too_short';
    }

    _users[key] = RegisteredUser(
      username: key,
      password: password,
      roleKey: roleAdmin,
      email: _normalizedEmail(adminEmail),
      phone: PhoneUtils.normalizeLocal(adminPhone),
      schoolId: schoolId,
      fullName: adminFullName.trim(),
    );
    unawaited(_persistUser(_users[key]!));
    return null;
  }

  /// Permanently removes a login locally and in the cloud (account + password secret)
  /// so the phone number can be registered again after staff is deleted.
  static Future<void> revokeRegisteredAccount(
    String phoneOrUsername, {
    String? schoolId,
  }) async {
    final raw = phoneOrUsername.trim().toLowerCase();
    final sid =
        (schoolId ??
                _findUser(phoneOrUsername)?.schoolId ??
                activeSchoolId ??
                '')
            .trim()
            .toUpperCase();

    // A second-desk username must not collapse onto the phone twin.
    if (isDualDeskUsername(raw)) {
      final user = _users[raw];
      if (user != null) _removeUserAccount(user);
      if (user != null) {
        await AuthPersistenceService.instance.saveAll();
      }
      if (raw.isNotEmpty &&
          sid.isNotEmpty &&
          SchoolAuthCloudService.instance.isAvailable) {
        await SchoolAuthCloudService.instance.deleteAccount(
          username: raw,
          schoolId: sid,
        );
      }
      return;
    }

    final key = PhoneUtils.loginKey(phoneOrUsername).trim().toLowerCase();

    // Remove the phone-key account. Dual-desk twins (`.staff` / `.teacher`)
    // stay until that desk is revoked by its own username.
    final toRemove = <RegisteredUser>[];
    for (final user in _users.values) {
      if (isDualDeskUsername(user.username)) continue;
      if (user.username.toLowerCase() == key) {
        toRemove.add(user);
        continue;
      }
      if (PhoneUtils.matches(user.phone, phoneOrUsername) ||
          PhoneUtils.matches(user.phone, key)) {
        toRemove.add(user);
      }
    }
    for (final user in toRemove) {
      _removeUserAccount(user);
    }
    if (toRemove.isNotEmpty) {
      await AuthPersistenceService.instance.saveAll();
    }

    if (key.isEmpty || sid.isEmpty) return;
    if (SchoolAuthCloudService.instance.isAvailable) {
      await SchoolAuthCloudService.instance.deleteAccount(
        username: key,
        schoolId: sid,
      );
    }
  }

  /// Same phone+email may be used at most twice in one school: one classroom
  /// teacher desk and one administration-staff desk for the same person.
  static String? staffContactReuseStatus({
    required String phone,
    required String schoolId,
    String? email,
    required bool asStaff,
    String? excludingTeacherId,
  }) {
    if (!PhoneUtils.isValidLoginPhone(phone)) return 'invalid_phone';
    final sid = schoolId.trim().toUpperCase();
    final phoneKey = PhoneUtils.loginKey(phone);
    final wantEmail = EmailUtils.normalize(email);
    final exclude = excludingTeacherId?.trim().toUpperCase() ?? '';

    final hits = <String, AdminTeacherRecord>{};
    for (final teacher
        in TeacherRegistryService.instance.teachersForSchool(sid)) {
      if (exclude.isNotEmpty && teacher.teacherId.toUpperCase() == exclude) {
        continue;
      }
      final phoneMatch = PhoneUtils.matches(teacher.phone, phoneKey);
      final emailMatch =
          wantEmail != null && EmailUtils.normalize(teacher.email) == wantEmail;
      if (phoneMatch || emailMatch) {
        hits[teacher.teacherId] = teacher;
      }
    }
    for (final user in _users.values) {
      if (user.roleKey != roleTeacher) continue;
      if ((user.schoolId ?? '').trim().toUpperCase() != sid) continue;
      final linked = (user.linkedTeacherId ?? '').trim().toUpperCase();
      if (exclude.isNotEmpty && linked == exclude) continue;
      if (linked.isNotEmpty && hits.containsKey(linked)) continue;
      final phoneMatch = PhoneUtils.matches(user.phone, phoneKey);
      final emailMatch =
          wantEmail != null && EmailUtils.normalize(user.email) == wantEmail;
      if (!phoneMatch && !emailMatch) continue;
      final id = linked.isNotEmpty ? linked : 'user:${user.username.toLowerCase()}';
      hits[id] = AdminTeacherRecord(
        teacherId: id,
        fullName: user.fullName ?? user.username,
        assignedClass: '',
        schoolId: sid,
        email: user.email,
        phone: user.phone,
        roles: const [],
        loginUsername: user.username,
        staffRoles: user.staffRoles,
      );
    }

    if (hits.isEmpty) return null;
    if (hits.length >= 2) return 'exists';
    final existing = hits.values.single;
    if ((existing.phone ?? '').trim().isNotEmpty &&
        !PhoneUtils.matches(existing.phone, phoneKey)) {
      return 'exists';
    }
    final existingEmail = EmailUtils.normalize(existing.email);
    if (existingEmail != null &&
        wantEmail != null &&
        existingEmail != wantEmail) {
      return 'exists';
    }
    if (existingEmail != null && wantEmail == null) return 'exists';
    final existingStaff =
        TeacherRegistryService.recoveredStaffRolesFor(existing).isNotEmpty;
    if (asStaff == existingStaff) return 'exists';
    return null;
  }

  /// Frees [phone] when it only belongs to deactivated/removed staff (or an
  /// orphaned teacher login). Returns `null` if the number can be used, or
  /// `'exists'` when an active account still holds it.
  ///
  /// The same phone+email may be reused once more in this school when the
  /// new row is the complementary desk (classroom teacher vs administration
  /// staff).
  static Future<String?> preparePhoneForStaffRegistration(
    String phone, {
    required String schoolId,
    String? email,
    bool asStaff = false,
  }) async {
    if (!PhoneUtils.isValidLoginPhone(phone)) return 'invalid_phone';
    final key = PhoneUtils.loginKey(phone);
    final sid = schoolId.trim().toUpperCase();

    final reuse = staffContactReuseStatus(
      phone: phone,
      schoolId: sid,
      email: email,
      asStaff: asStaff,
    );
    if (reuse != null) return reuse;

    final matches = TeacherRegistryService.instance
        .allTeachersIncludingInactive()
        .where((t) => t.schoolId.toUpperCase() == sid)
        .where(
          (t) =>
              PhoneUtils.matches(t.phone, key) ||
              (t.loginUsername?.trim().toLowerCase() == key),
        )
        .toList();
    if (matches.any((t) => t.isActive)) {
      // Complementary second desk — keep the live account.
      return null;
    }

    final existing = _findUser(key);
    if (existing != null) {
      // Only reclaim teacher logins. Never steal parent/driver/admin numbers.
      if (existing.roleKey != roleTeacher) return 'exists';
    }

    // Remove inactive staff + cloud login so the number is fully free.
    for (final teacher in matches.where((t) => !t.isActive)) {
      await TeacherPersistenceService.instance.deleteStaffAndFreePhone(teacher);
    }
    if (matches.isEmpty && existing != null) {
      await revokeRegisteredAccount(key, schoolId: sid);
    }

    return _accountExists(key) ? 'exists' : null;
  }

  static String? registerDriverAccount({
    required String fullName,
    required String schoolId,
    required String phone,
    required String linkedDriverId,
    String? email,
    String? password,
  }) {
    if (!PhoneUtils.isValidLoginPhone(phone)) return 'invalid_phone';
    final emailError = _requireEmail(email);
    if (emailError != null) return emailError;
    final key = PhoneUtils.loginKey(phone);
    if (_accountExists(key)) return 'exists';
    final resolved = usableTempPassword(password);

    _users[key] = RegisteredUser(
      username: key,
      password: resolved,
      roleKey: roleDriver,
      email: _normalizedEmail(email),
      phone: PhoneUtils.normalizeLocal(phone),
      schoolId: schoolId,
      fullName: fullName.trim(),
      linkedDriverId: linkedDriverId,
      mustChangePassword: true,
    );
    unawaited(_persistUser(_users[key]!));
    return null;
  }

  static String? registerTeacherAccount({
    required String fullName,
    required String schoolId,
    required String phone,
    required String linkedTeacherId,
    String? email,
    String? password,
    bool asStaff = false,
    String? loginUsername,
  }) {
    if (!PhoneUtils.isValidLoginPhone(phone)) return 'invalid_phone';
    final emailError = _requireEmail(email);
    if (emailError != null) return emailError;
    final reuse = staffContactReuseStatus(
      phone: phone,
      schoolId: schoolId,
      email: email,
      asStaff: asStaff,
      excludingTeacherId: linkedTeacherId,
    );
    if (reuse != null) return reuse;
    final key = (loginUsername ??
            loginUsernameForNewTeacherDesk(
              phone: phone,
              schoolId: schoolId,
              asStaff: asStaff,
              excludingTeacherId: linkedTeacherId,
            ))
        .trim()
        .toLowerCase();
    if (key.isEmpty) return 'invalid_phone';
    if (_users.containsKey(key)) return 'exists';
    final resolved = usableTempPassword(password);

    _users[key] = RegisteredUser(
      username: key,
      password: resolved,
      roleKey: roleTeacher,
      email: _normalizedEmail(email),
      phone: PhoneUtils.normalizeLocal(phone),
      schoolId: schoolId,
      fullName: fullName.trim(),
      linkedTeacherId: linkedTeacherId,
      mustChangePassword: true,
    );
    unawaited(_persistUser(_users[key]!));
    return null;
  }

  static String? registerStudentAccount({
    required String fullName,
    required String schoolId,
    required String username,
    required String linkedStudentId,
    String? password,
    bool mustChangePassword = true,
  }) {
    final key = username.trim().toLowerCase();
    if (key.isEmpty) return 'invalid_username';
    if (_accountExists(key)) return 'exists';
    final resolved = (password == null || password.trim().isEmpty)
        ? generateTempPassword()
        : password;

    _users[key] = RegisteredUser(
      username: key,
      password: PasswordHashService.instance.hashPassword(resolved),
      roleKey: roleStudent,
      schoolId: schoolId.trim().toUpperCase(),
      fullName: fullName.trim(),
      linkedStudentId: linkedStudentId.trim().toUpperCase(),
      mustChangePassword: mustChangePassword,
    );
    unawaited(_persistUser(_users[key]!));
    return null;
  }

  static void updateStudentPassword({
    required String username,
    required String plainPassword,
    bool mustChangePassword = true,
  }) {
    final user = _findUser(username);
    if (user == null || user.roleKey != roleStudent) return;
    user.password = PasswordHashService.instance.hashPassword(plainPassword);
    user.mustChangePassword = mustChangePassword;
    unawaited(_persistUser(user));
  }

  static Future<String?> registerParent({
    required String fullName,
    required String schoolId,
    required String phone,
    required String password,
    required String studentId,
    required DateTime studentDob,
    required ParentRelationship relationship,
    String? email,
  }) {
    return registerParentAccount(
      fullName: fullName,
      schoolId: schoolId,
      phone: phone,
      password: password,
      email: email,
      children: [
        ParentChildRegistration(
          studentId: studentId,
          dateOfBirth: studentDob,
          relationship: relationship,
        ),
      ],
    );
  }

  static Future<String?> registerParentAccount({
    required String fullName,
    required String schoolId,
    required String phone,
    required String password,
    String? email,
    required List<ParentChildRegistration> children,
  }) async {
    if (children.isEmpty) return 'no_children';
    if (schoolAccessError(schoolId) != null) return 'school_blocked';
    if (!PhoneUtils.isValidLoginPhone(phone)) return 'invalid_phone';
    final emailError = _requireEmail(email);
    if (emailError != null) return emailError;
    final key = PhoneUtils.loginKey(phone);
    final phoneError = _preparePhoneForParentRegistration(key, children);
    if (phoneError != null) return phoneError;

    final createdLinkIds = <String>[];
    for (final child in children) {
      final linkError = EnrollmentService.instance.verifyAndCreateParentLink(
        schoolId: schoolId,
        studentId: child.studentId,
        dateOfBirth: child.dateOfBirth,
        parentUsername: key,
        parentFullName: fullName.trim(),
        relationship: child.relationship,
        hasMedicalCondition: child.hasMedicalCondition,
        medicalConditionDetails: child.medicalConditionDetails,
        otherMedicalInfo: child.otherMedicalInfo,
        persist: false,
      );
      if (linkError != null) {
        EnrollmentService.instance.removeLinksByIds(createdLinkIds);
        return linkError;
      }
      createdLinkIds.add(
        EnrollmentService.cloudLinkId(
          schoolId: schoolId,
          parentUsername: key,
          studentId: child.studentId,
        ),
      );
    }

    final user = RegisteredUser(
      username: key,
      password: password,
      roleKey: roleParent,
      email: _normalizedEmail(email),
      phone: PhoneUtils.normalizeLocal(phone),
      schoolId: schoolId.trim(),
      fullName: fullName.trim(),
      linkedStudentIds: const [],
    );
    _users[key] = user;
    // Local only until school-register-parent succeeds. Cloud push without a
    // parent JWT is denied by RLS and left other phones with "invalid" login.
    await AuthPersistenceService.instance.saveAll();
    final published = await _publishNewParentToCloud(
      user: user,
      password: password,
      children: children,
    );
    if (published != null) {
      _removeUserAccount(user);
      EnrollmentService.instance.removeLinksByIds(createdLinkIds);
      await AuthPersistenceService.instance.saveAll();
      await EnrollmentPersistenceService.instance.saveFromEnrollmentService(
        pushCloud: false,
      );
      return published;
    }
    return null;
  }

  /// Creates the cloud login and pending child-link so other phones can see it.
  static Future<String?> _publishNewParentToCloud({
    required RegisteredUser user,
    required String password,
    required List<ParentChildRegistration> children,
  }) async {
    final registered = await SchoolAuthCloudService.instance.registerParent(
      user: user,
      password: password,
      children: children,
    );
    final createdNow = registered.ok;
    if (!registered.ok && registered.errorCode != 'exists') {
      return registered.errorCode ?? 'cloud_required';
    }

    final login = await SchoolAuthCloudService.instance.login(
      roleKey: roleParent,
      username: user.username,
      password: password,
      schoolId: user.schoolId,
    );
    if (login.ok) {
      try {
        if (createdNow) {
          user.password = passwordRedactedMarker;
          await AuthPersistenceService.instance.saveAll();
        }
        await EnrollmentPersistenceService.instance.saveFromEnrollmentService(
          pushCloud: true,
        );
      } finally {
        clearSession();
      }
      return null;
    }
    // Account may already exist in the cloud (retry, or password mismatch).
    // Do not show "account created" — the other phone would then get invalid.
    return registered.errorCode ?? (createdNow ? 'cloud_required' : 'exists');
  }

  static const _demoLoginUsernames = {
    'teacher',
    'parent',
    'admin',
    'driver',
    'transport',
  };

  static bool _isDemoLoginAccount(RegisteredUser user) =>
      _demoLoginUsernames.contains(user.username.toLowerCase());

  static bool _phoneAuthorizedForStudentLink(
    String phoneKey,
    List<ParentChildRegistration> children,
  ) {
    for (final child in children) {
      final record = StudentRegistryService.instance.lookupById(
        child.studentId,
      );
      if (record == null) continue;
      final relationshipPhone = record.phoneForRelationship(child.relationship);
      if (relationshipPhone != null &&
          PhoneUtils.loginKey(relationshipPhone) == phoneKey) {
        return true;
      }
      if (record.hasParentContactPhone(phoneKey)) return true;
    }
    return false;
  }

  static void _removeUserAccount(RegisteredUser user) {
    _users.remove(user.username.toLowerCase());
    final phoneKey = user.phone != null
        ? PhoneUtils.loginKey(user.phone!)
        : null;
    if (phoneKey != null && _users[phoneKey]?.username == user.username) {
      _users.remove(phoneKey);
    }
  }

  /// Allows student contact phones to register even when a demo login blocks the number.
  static String? _preparePhoneForParentRegistration(
    String phoneKey,
    List<ParentChildRegistration> children,
  ) {
    final existing = _findUser(phoneKey);
    if (existing == null) return null;

    if (existing.roleKey == roleParent) {
      if (_isDemoLoginAccount(existing) &&
          _phoneAuthorizedForStudentLink(phoneKey, children)) {
        _removeUserAccount(existing);
        return null;
      }
      return 'exists';
    }

    if (!_phoneAuthorizedForStudentLink(phoneKey, children)) {
      return 'exists';
    }

    if (existing.roleKey == roleTeacher ||
        existing.roleKey == roleDriver ||
        existing.roleKey == roleAdmin) {
      return 'phone_used_by_staff';
    }

    _removeUserAccount(existing);
    return null;
  }

  static String? registerUser({
    required String roleKey,
    required String fullName,
    required String schoolId,
    required String email,
    required String phone,
    required String password,
    required String username,
    List<String> linkedStudentIds = const [],
    String? linkedTeacherId,
    String? linkedAdminId,
    String? linkedDriverId,
  }) {
    if (_users.containsKey(username.toLowerCase())) {
      return 'exists';
    }
    final emailError = _requireEmail(email);
    if (emailError != null) return emailError;

    _users[username.toLowerCase()] = RegisteredUser(
      username: username.toLowerCase(),
      password: password,
      roleKey: roleKey,
      email: _normalizedEmail(email),
      phone: phone.trim(),
      schoolId: schoolId.trim(),
      fullName: fullName.trim(),
      linkedStudentIds: List.from(linkedStudentIds),
      linkedTeacherId: linkedTeacherId,
      linkedAdminId: linkedAdminId,
      linkedDriverId: linkedDriverId,
    );
    setSession(_users[username.toLowerCase()]!);
    unawaited(_persistUser(_users[username.toLowerCase()]!));
    return null;
  }

  static String? sendOtp(String phoneOrUsername) {
    // Demo OTP is debug-only. Release must use Firebase Phone Auth.
    if (!kDebugMode) return 'demo_disabled';

    final user = _findUser(phoneOrUsername.trim());
    if (user == null) return 'not_found';

    _pendingOtpUser = user.username;
    final random = Random.secure();
    _pendingOtp = (100000 + random.nextInt(900000)).toString();
    return _pendingOtp;
  }

  static void preparePasswordReset(String username) {
    _pendingOtpUser = username.toLowerCase();
  }

  static bool verifyOtp(String otp) {
    return otp.trim() == _pendingOtp;
  }

  static bool resetPassword(String otp, String newPassword) {
    if (!verifyOtp(otp) || _pendingOtpUser == null) return false;
    return resetPasswordWithoutOtpCheck(newPassword);
  }

  static bool resetPasswordWithoutOtpCheck(String newPassword) {
    if (_pendingOtpUser == null && currentUser != null) {
      _pendingOtpUser = currentUser!.username;
    }
    if (_pendingOtpUser == null) return false;
    if (!meetsPasswordPolicy(newPassword, username: _pendingOtpUser)) {
      return false;
    }

    final user = _users[_pendingOtpUser!];
    if (user == null) return false;

    user.password = PasswordHashService.instance.hashPassword(newPassword);
    user.mustChangePassword = false;
    _pendingOtp = null;
    _pendingOtpUser = null;
    unawaited(_persistUser(user));
    unawaited(
      SchoolAuthCloudService.instance.changePassword(
        newPassword: newPassword,
        username: user.username,
      ),
    );
    return true;
  }

  static void changePassword(String newPassword, {String? currentPassword}) {
    final user = currentUser;
    if (user == null ||
        !meetsPasswordPolicy(newPassword, username: user.username)) {
      return;
    }
    user.password = PasswordHashService.instance.hashPassword(newPassword);
    user.mustChangePassword = false;
    final stored = _users[user.username] ?? _users[user.username.toLowerCase()];
    if (stored != null) {
      stored.password = user.password;
      stored.mustChangePassword = false;
      unawaited(_persistUser(stored));
    }
    unawaited(
      SchoolAuthCloudService.instance.changePassword(
        newPassword: newPassword,
        currentPassword: currentPassword,
      ),
    );

    if (user.roleKey == roleStudent) {
      final studentId = user.linkedStudentId;
      if (studentId != null) {
        unawaited(
          StudentAccountService.instance.markFirstLoginComplete(studentId),
        );
      }
      unawaited(
        StudentPortalAuditService.instance.log(
          action: StudentPortalAuditAction.passwordChange,
          schoolId: user.schoolId ?? '',
          studentId: studentId,
          username: user.username,
        ),
      );
    }
  }

  static bool requiresPasswordChange() {
    final user = currentUser;
    return user?.mustChangePassword ?? false;
  }

  /// Clears forced first-login password-change (after a successful change only).
  static void clearMustChangePasswordRequirement() {
    final user = currentUser;
    if (user == null || !user.mustChangePassword) return;
    user.mustChangePassword = false;
    final stored = _users[user.username];
    if (stored != null) stored.mustChangePassword = false;
    unawaited(_persistUser(user));
  }
}
