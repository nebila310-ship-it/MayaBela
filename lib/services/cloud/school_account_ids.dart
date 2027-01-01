import 'package:mayabela/utils/phone_utils.dart';

/// Second-desk login suffixes. Must stay in sync with
/// `isDualDeskUsername` / `accountDocId` in
/// `supabase/functions/_shared/school_auth.ts`.
const kDualDeskStaffSuffix = '.staff';
const kDualDeskTeacherSuffix = '.teacher';

/// True when [username] is the second teacher/admin desk for a shared phone.
bool isDualDeskUsername(String username) {
  final u = username.trim().toLowerCase();
  return u.endsWith(kDualDeskStaffSuffix) ||
      u.endsWith(kDualDeskTeacherSuffix);
}

/// Login / document key that must not collapse `0911….staff` onto the phone.
String accountUsernameKey(String username) {
  final trimmed = username.trim().toLowerCase();
  if (isDualDeskUsername(trimmed)) return trimmed;
  return PhoneUtils.normalizeLocal(trimmed) ?? trimmed;
}

String dualDeskStaffUsername(String phone) =>
    '${PhoneUtils.loginKey(phone)}$kDualDeskStaffSuffix';

String dualDeskClassroomUsername(String phone) =>
    '${PhoneUtils.loginKey(phone)}$kDualDeskTeacherSuffix';

/// Cloud document ids for school-scoped auth accounts.
///
/// Must stay in sync with `accountDocId` in
/// `supabase/functions/_shared/school_auth.ts`.
String schoolAccountDocId(String schoolId, String username) {
  final sid = schoolId.trim().toUpperCase();
  final key = accountUsernameKey(username);
  if (sid.isEmpty) return key;
  return '${sid}__$key';
}
