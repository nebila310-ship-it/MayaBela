import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:mayabela/database/supabase/supabase_bootstrap.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/persistence/cloud_outbox_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/school_auth_cloud_service.dart';
import 'package:mayabela/services/student_registry_service.dart';

/// Generic document CRUD against Supabase `app_documents`
/// (Firestore-compatible API for existing stores).
class DocumentStore {
  DocumentStore({SupabaseClient? client})
    : _db =
          client ??
          (SupabaseBootstrap.isInitialized ? SupabaseBootstrap.client : null);

  final SupabaseClient? _db;

  bool get available => SupabaseBootstrap.isInitialized && _db != null;

  SupabaseClient get db {
    final c = _db;
    if (c == null) {
      throw StateError('Supabase is not initialized');
    }
    return c;
  }

  Map<String, dynamic> _withSchoolScope(Map<String, dynamic> data) {
    final existing = data['schoolId'] ?? data['school_id'];
    if (existing is String && existing.trim().isNotEmpty) {
      data['schoolId'] = existing.trim().toUpperCase();
      return data;
    }
    final sid = _resolvedSchoolId();
    if (sid == null || sid.isEmpty) return data;
    return {...data, 'schoolId': sid};
  }

  /// Column value for RLS. Must match `jwt_school_id()` (uppercased).
  String? _schoolIdOf(Map<String, dynamic> data) {
    final v = data['schoolId'] ?? data['school_id'];
    if (v is String && v.trim().isNotEmpty) return v.trim().toUpperCase();
    return _resolvedSchoolId();
  }

  String? _resolvedSchoolId() {
    final jwt = SchoolAuthCloudService.accessTokenSchoolId();
    if (jwt != null && jwt.isNotEmpty) return jwt;
    final active = AuthService.activeSchoolId?.trim();
    if (active != null && active.isNotEmpty) return active.toUpperCase();
    final fromUser = AuthService.currentUser?.schoolId?.trim();
    if (fromUser != null && fromUser.isNotEmpty) return fromUser.toUpperCase();
    final meta = _db?.auth.currentUser?.appMetadata;
    final fromMeta = '${meta?['schoolId'] ?? meta?['school_id'] ?? ''}'.trim();
    if (fromMeta.isNotEmpty) return fromMeta.toUpperCase();
    return null;
  }

  static const serverOnlyCollections = {
    'auth_secrets',
    'auth_rate_limits',
    'platform_secrets',
    'client_crash_reports',
    'password_reset_codes',
  };

  /// Parent / student / driver writes the trigger allows. Anything else
  /// raises `write_denied` before the row is saved.
  static const parentWritableCollections = {
    'user_preferences',
    'parent_link_requests',
    'conversations',
    'fcm_tokens',
    'app_notifications',
    'parents',
    'material_purchase_requests',
  };

  static const studentWritableCollections = {
    'user_preferences',
    'conversations',
    'homework',
    'fcm_tokens',
    'app_notifications',
    'material_purchase_requests',
    // Own sitting only. The database drops score fields on this write.
    'exam_attempts',
  };

  static const driverWritableCollections = {
    'user_preferences',
    'conversations',
    'fcm_tokens',
    'app_notifications',
    'transport_scans',
    'transport_passenger_status',
    'bus_live_positions',
    'qr_scans',
    'drivers',
  };

  /// Collections the write trigger always rejects for a non-admin JWT.
  /// Sending them produces `write_denied` / SQLSTATE 42501.
  static const adminOnlyCollections = {'school_registry', 'platform_audit_log'};

  /// Rows a classroom teacher may write only for an assigned class.
  /// `app_doc_teacher_may_write` returns `app_doc_teacher_class_readable`,
  /// which is `write_denied` for every other class.
  static const teacherClassScopedCollections = {
    'student_registry',
    'grade_reports',
    'fees',
    'discipline_cases',
    'leave_requests',
    'student_medical',
    'transport_passenger_status',
    'transport_scans',
    'attendance_sessions',
    'homework',
    'daily_activities',
    'parent_link_requests',
    'lesson_plans',
    'exam_attempts',
    'qr_scans',
    'app_announcements',
    'gallery_posts',
    'calendar_events',
    'learning_materials',
    'class_timetables',
    'exam_questions',
    'exam_papers',
  };

  /// Whether this signed-in role may POST [collection].
  ///
  /// This does not grant access. It only skips writes the database already
  /// refuses, so login sync does not raise `write_denied` or an RLS violation.
  ///
  /// [staffRoles], [permissions], and [mayReadAllSchoolData] mirror the
  /// teacher branch of `app_doc_teacher_may_write` and the write guard.
  /// A classroom teacher (no staff role, no extra permission) must not POST
  /// the collections that function returns false for.
  @visibleForTesting
  static bool clientMayWriteCollection({
    required String? roleKey,
    required String collection,
    List<String> staffRoles = const [],
    Set<String> permissions = const {},
    bool mayReadAllSchoolData = false,
  }) {
    if (serverOnlyCollections.contains(collection)) return false;
    final role = roleKey?.trim().toLowerCase() ?? '';
    if (role.isEmpty) return false;
    if (adminOnlyCollections.contains(collection)) return role == 'admin';
    // Direct PostgREST upsert of login rows is admin-only. A teacher JWT
    // is `write_denied` on staff rows and fails RLS on parent/student rows.
    if (collection == 'app_auth_accounts') return role == 'admin';
    if (role == 'parent') {
      return parentWritableCollections.contains(collection);
    }
    if (role == 'student') {
      return studentWritableCollections.contains(collection);
    }
    if (role == 'driver') {
      return driverWritableCollections.contains(collection);
    }
    if (role == 'teacher' &&
        !teacherCollectionAllowed(
          collection: collection,
          staffRoles: staffRoles,
          permissions: permissions,
          mayReadAllSchoolData: mayReadAllSchoolData,
        )) {
      return false;
    }
    return true;
  }

  /// Teacher collections the live `app_doc_teacher_may_write` rejects unless
  /// the JWT has the matching staff role or permission. Checked in the same
  /// order as the SQL function, including the early `jwt_can_read_all` return.
  @visibleForTesting
  static bool teacherCollectionAllowed({
    required String collection,
    List<String> staffRoles = const [],
    Set<String> permissions = const {},
    bool mayReadAllSchoolData = false,
  }) {
    bool roleAny(List<String> keys) =>
        keys.any((key) => StaffRoles.holds(staffRoles, key));
    bool perm(String key) => permissions.contains(key);
    // See-all widens class rows in [clientMayWriteRow]. It does not open
    // a collection this gate refuses, including an empty name.
    if (mayReadAllSchoolData && collection.isEmpty) return false;
    const affairsLeaders = [
      StaffRoles.studentAffairs,
      StaffRoles.vicePresident,
      StaffRoles.principal,
      StaffRoles.fullAccess,
    ];

    if (collection == 'ict_devices' || collection == 'ict_weekly_reviews') {
      return perm(SchoolPermissions.manageDigitalOps) ||
          roleAny([
            StaffRoles.staffs,
            StaffRoles.fullAccess,
            StaffRoles.principal,
            StaffRoles.humanResource,
            StaffRoles.vicePresident,
          ]);
    }
    if (collection == 'safeguarding_cases') return roleAny(affairsLeaders);
    const affairs = {
      'health_records',
      'counseling_records',
      'iep_plans',
      'college_guidance',
      'student_documents',
      'medication_stock',
      'sel_observations',
      'extracurricular_clubs',
      'club_memberships',
      'scholarships',
      'grievances',
      'internships',
      'dosa_meetings',
      'leadership_tasks',
    };
    if (affairs.contains(collection)) {
      return roleAny(affairsLeaders) || perm(SchoolPermissions.manageStudents);
    }
    if (collection == 'school_backups') {
      return roleAny([
            StaffRoles.principal,
            StaffRoles.vicePresident,
            StaffRoles.registrar,
            StaffRoles.staffs,
            StaffRoles.fullAccess,
          ]) ||
          perm(SchoolPermissions.manageSchoolSettings) ||
          perm(SchoolPermissions.viewSystemHealth) ||
          perm(SchoolPermissions.manageDigitalOps);
    }
    const qa = {
      'teaching_observations',
      'academic_audits',
      'qa_surveys',
      'qa_findings',
      'action_research',
    };
    if (qa.contains(collection)) {
      return roleAny([
            StaffRoles.qualityAssurance,
            StaffRoles.vicePresident,
            StaffRoles.principal,
            StaffRoles.fullAccess,
          ]) ||
          perm(SchoolPermissions.manageQaFindings);
    }
    const moduleEdited = {
      'payroll_profiles',
      'payroll_runs',
      'employee_registry',
      'student_password_resets',
      'mfa_policies',
      'campus_cameras',
      'institution_records',
      'assets',
      'stock_transactions',
      'student_issued_items',
      'maintenance_reports',
      'inventory_items',
      'classroom_inventory',
      'suppliers',
    };
    if (moduleEdited.contains(collection)) {
      if (collection == 'payroll_profiles' || collection == 'payroll_runs') {
        return roleAny([StaffRoles.fullAccess]) ||
            perm(SchoolPermissions.manageStaffAccounts) ||
            perm(SchoolPermissions.manageBuses) ||
            perm(SchoolPermissions.manageDrivers);
      }
      if (collection == 'employee_registry') {
        return roleAny([StaffRoles.fullAccess]) ||
            perm(SchoolPermissions.manageStaffAccounts) ||
            perm(SchoolPermissions.manageBuses) ||
            perm(SchoolPermissions.manageDrivers) ||
            perm(SchoolPermissions.assignRoles);
      }
      if (collection == 'student_password_resets') {
        return roleAny([StaffRoles.fullAccess]) ||
            perm(SchoolPermissions.manageStudents) ||
            perm(SchoolPermissions.viewStudents);
      }
      if (collection == 'mfa_policies' || collection == 'campus_cameras') {
        return roleAny([StaffRoles.fullAccess]) ||
            perm(SchoolPermissions.manageSchoolSettings) ||
            perm(SchoolPermissions.manageDigitalOps);
      }
      if (collection == 'institution_records') {
        return roleAny([StaffRoles.fullAccess]);
      }
      return roleAny([StaffRoles.fullAccess]) ||
          perm(SchoolPermissions.receiveStock) ||
          perm(SchoolPermissions.issueStock) ||
          perm(SchoolPermissions.adjustStock) ||
          perm(SchoolPermissions.createIssueRequests) ||
          perm(SchoolPermissions.enterPurchasedItems) ||
          perm(SchoolPermissions.manageSuppliers) ||
          perm(SchoolPermissions.createPurchaseRequests) ||
          perm(SchoolPermissions.approvePurchaseRequests) ||
          perm(SchoolPermissions.approveIssueRequests);
    }
    if (collection == 'teacher_registry') {
      return roleAny([
            StaffRoles.fullAccess,
            StaffRoles.humanResource,
            StaffRoles.hrAdmin,
          ]) ||
          perm(SchoolPermissions.manageStaffAccounts) ||
          perm(SchoolPermissions.assignTeachers);
    }
    if (collection == 'driver_registry') {
      return roleAny([
            StaffRoles.fullAccess,
            StaffRoles.transportAdmin,
            StaffRoles.transportHead,
          ]) ||
          perm(SchoolPermissions.manageDrivers) ||
          perm(SchoolPermissions.manageBuses);
    }
    if (collection == 'admission_applications') {
      return roleAny([
            StaffRoles.fullAccess,
            StaffRoles.registrar,
            StaffRoles.studentAffairs,
          ]) ||
          perm(SchoolPermissions.manageStudents);
    }
    if (collection == 'parents') {
      return roleAny([
            StaffRoles.fullAccess,
            StaffRoles.registrar,
            StaffRoles.studentAffairs,
          ]) ||
          perm(SchoolPermissions.manageParentLinks) ||
          perm(SchoolPermissions.manageStudents);
    }
    if (collection == 'campus_rooms') {
      return roleAny([StaffRoles.fullAccess]) ||
          perm(SchoolPermissions.manageCampuses) ||
          perm(SchoolPermissions.manageSchoolSettings);
    }
    if (collection == 'golive_signoffs') {
      return roleAny([StaffRoles.fullAccess, StaffRoles.principal]) ||
          perm(SchoolPermissions.manageDigitalOps) ||
          perm(SchoolPermissions.manageSchoolSettings);
    }
    if (collection == 'library_copies' ||
        collection == 'library_rentals' ||
        collection == 'material_access') {
      return roleAny([StaffRoles.fullAccess, StaffRoles.librarian]) ||
          perm(SchoolPermissions.manageLearningMaterials) ||
          perm(SchoolPermissions.manageMaterialAccess);
    }
    if (collection == 'curriculum_units' ||
        collection == 'academic_meetings') {
      return _academicEditor(staffRoles, permissions);
    }
    // Write-guard gates that run before `app_doc_teacher_may_write`.
    if (collection == 'purchase_requests') {
      return perm(SchoolPermissions.createPurchaseRequests) ||
          perm(SchoolPermissions.approvePurchaseRequests) ||
          perm(SchoolPermissions.enterPurchasedItems) ||
          perm(SchoolPermissions.receiveStock);
    }
    if (collection == 'issue_requests') {
      return perm(SchoolPermissions.createIssueRequests) ||
          perm(SchoolPermissions.approveIssueRequests) ||
          perm(SchoolPermissions.issueStock);
    }
    if (collection == 'transfer_requests') {
      return perm(SchoolPermissions.createTransfers) ||
          perm(SchoolPermissions.approveTransfers);
    }
    if (collection == 'buses') return perm(SchoolPermissions.manageBuses);
    const teacherRowScoped = {
      'mfa_enrollments',
      'privacy_consents',
      'data_rights_requests',
      'fcm_tokens',
      // Own prefs are allowed before the teacher matrix. The row check
      // still requires this account.
      'user_preferences',
      'user_presence',
      'grade_audit_log',
      'conversations',
      'app_notifications',
      'curriculum_feedback',
      'support_requests',
      'qa_survey_responses',
      'lesson_plan_reviews',
      'teacher_evaluations',
      ...teacherClassScopedCollections,
    };
    if (teacherRowScoped.contains(collection)) return true;
    // See-all is not a write grant. Unnamed collections stay refused.
    return false;
  }

  static bool _academicEditor(
    List<String> staffRoles,
    Set<String> permissions,
  ) {
    bool roleAny(List<String> keys) =>
        keys.any((key) => StaffRoles.holds(staffRoles, key));
    return roleAny([
          StaffRoles.fullAccess,
          StaffRoles.principal,
          StaffRoles.vicePresident,
          StaffRoles.vicePrincipal,
          StaffRoles.sectionDirector,
          StaffRoles.departmentHead,
          StaffRoles.academicAdmin,
        ]) ||
        permissions.contains(SchoolPermissions.manageSubjects) ||
        permissions.contains(SchoolPermissions.manageClasses) ||
        permissions.contains(SchoolPermissions.approveGrades);
  }

  static bool _sameAccount(Object? value, String? username) {
    final left = '${value ?? ''}'.trim().toLowerCase();
    final right = username?.trim().toLowerCase() ?? '';
    return left.isNotEmpty && left == right;
  }

  /// Same student id, including the `STU-` prefix the registry sometimes omits.
  static bool _studentOwnsAttempt(
    Object? studentId, {
    String? username,
    List<String> linkedStudentIds = const [],
  }) {
    final sid = '${studentId ?? ''}'.trim().toUpperCase();
    if (sid.isEmpty) return false;
    String bare(String value) {
      final upper = value.trim().toUpperCase();
      return upper.startsWith('STU-') ? upper.substring(4) : upper;
    }

    final ids = <String>[
      if (username != null) username,
      ...linkedStudentIds,
    ];
    final target = bare(sid);
    if (target.isEmpty) return false;
    return ids.any((id) => bare(id) == target);
  }

  /// Self prefs, own MFA / consent rows, and assigned-class rows.
  ///
  /// A full local snapshot used to POST every seed row. The trigger then
  /// raised `write_denied`, or RLS rejected the row, once per document.
  @visibleForTesting
  static bool clientMayWriteRow({
    required String? roleKey,
    required String collection,
    required String docId,
    required Map<String, dynamic> data,
    List<String> staffRoles = const [],
    Set<String> permissions = const {},
    bool mayReadAllSchoolData = false,
    List<String> assignedClasses = const [],
    String? username,
    String? jwtSchoolId,
    List<String> linkedStudentIds = const [],
  }) {
    if (!clientMayWriteCollection(
      roleKey: roleKey,
      collection: collection,
      staffRoles: staffRoles,
      permissions: permissions,
      mayReadAllSchoolData: mayReadAllSchoolData,
    )) {
      return false;
    }
    final role = roleKey?.trim().toLowerCase() ?? '';
    if (collection == 'user_preferences') {
      final name = username?.trim().toLowerCase() ?? '';
      if (name.isEmpty) return false;
      final id = docId.trim().toLowerCase();
      final school = jwtSchoolId?.trim().toLowerCase() ?? '';
      final inData = _sameAccount(data['username'], name);
      return inData ||
          id == name ||
          (school.isNotEmpty && id == '${school}__$name');
    }
    if (role == 'parent' && collection == 'parents') {
      if (_sameAccount(docId, username)) return true;
      final named = _sameAccount(data['username'], username) ||
          _sameAccount(data['parentUsername'], username);
      if (!named) return false;
      final id = docId.trim().toLowerCase();
      if (id.isEmpty) return true;
      final dataId = '${data['id'] ?? ''}'.trim().toLowerCase();
      return id == dataId;
    }
    if (role == 'student' && collection == 'conversations') {
      final name = username?.trim().toLowerCase() ?? '';
      if (name.isEmpty) return false;
      if (docId.trim().toLowerCase() == name) return true;
      return '${data}'.toLowerCase().contains(name);
    }
    if (role == 'student' && collection == 'exam_attempts') {
      return _studentOwnsAttempt(
        data['studentId'],
        username: username,
        linkedStudentIds: linkedStudentIds,
      );
    }
    if (role == 'student' && collection == 'app_notifications') {
      if (_sameAccount(data['recipientUsername'], username)) return true;
      final many = data['recipientUsernames'];
      if (many is List) {
        return many.any((entry) => _sameAccount(entry, username));
      }
      return false;
    }
    if (role != 'teacher') return true;
    if (collection == 'mfa_enrollments') {
      return _sameAccount(data['username'], username);
    }
    if (collection == 'fcm_tokens') {
      return _sameAccount(docId, username) ||
          _sameAccount(data['username'], username);
    }
    if (collection == 'privacy_consents' ||
        collection == 'data_rights_requests') {
      if (teacherCollectionAllowed(
        collection: 'school_backups',
        staffRoles: staffRoles,
        permissions: permissions,
      )) {
        return true;
      }
      return _sameAccount(data['authorUsername'], username);
    }
    if (collection == 'exam_questions' || collection == 'exam_papers') {
      if (_academicEditor(staffRoles, permissions)) return true;
      return _assignedClassRow(data, assignedClasses);
    }
    if (collection == 'app_announcements' ||
        collection == 'gallery_posts' ||
        collection == 'calendar_events') {
      if (permissions.contains(SchoolPermissions.sendAnnouncements) ||
          staffRoles.any(
            (role) => StaffRoles.holds([role], StaffRoles.fullAccess),
          )) {
        return true;
      }
      return _assignedClassRow(data, assignedClasses);
    }
    if (collection == 'learning_materials') {
      if (permissions.contains(SchoolPermissions.manageLearningMaterials) ||
          permissions.contains(SchoolPermissions.manageMaterialAccess) ||
          staffRoles.any(
            (role) =>
                StaffRoles.holds([role], StaffRoles.fullAccess) ||
                StaffRoles.holds([role], StaffRoles.librarian),
          )) {
        return true;
      }
      return _assignedClassRow(data, assignedClasses);
    }
    if (collection == 'class_timetables') {
      if (permissions.contains(SchoolPermissions.manageTimetables) ||
          staffRoles.any(
            (role) =>
                StaffRoles.holds([role], StaffRoles.fullAccess) ||
                StaffRoles.holds([role], StaffRoles.principal) ||
                StaffRoles.holds([role], StaffRoles.vicePresident),
          )) {
        return true;
      }
      return _assignedClassRow(data, assignedClasses);
    }
    const seeAllClassWrites = {
      'student_registry',
      'grade_reports',
      'fees',
      'discipline_cases',
      'leave_requests',
      'student_medical',
      'transport_passenger_status',
      'transport_scans',
      'attendance_sessions',
      'homework',
      'daily_activities',
      'parent_link_requests',
      'lesson_plans',
      'exam_attempts',
      'qr_scans',
    };
    if (mayReadAllSchoolData && seeAllClassWrites.contains(collection)) {
      return true;
    }
    if (!teacherClassScopedCollections.contains(collection)) return true;
    return _assignedClassRow(data, assignedClasses);
  }

  static bool _assignedClassRow(
    Map<String, dynamic> data,
    List<String> assignedClasses,
  ) {
    final classes = assignedClasses
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();
    // SQL `app_doc_teacher_class_readable` is false when the JWT has no
    // class names. Sending the whole registry in that case is `write_denied`.
    if (classes.isEmpty) return false;
    final raw = data['className'] ?? data['class_name'];
    final className = raw is String ? raw.trim() : '';
    if (className.isEmpty) return false;
    return classes.any(
      (assigned) => StudentRegistryService.classNamesMatch(assigned, className),
    );
  }

  bool _rowAllowed(String collection, String docId, Map<String, dynamic> data) {
    final user = AuthService.currentUser;
    return clientMayWriteRow(
      roleKey: user?.roleKey,
      collection: collection,
      docId: docId,
      data: data,
      staffRoles: user?.staffRoles ?? const [],
      permissions: AuthService.currentPermissions,
      mayReadAllSchoolData: AuthService.mayReadAllSchoolData,
      assignedClasses: SchoolAuthCloudService.accessTokenClassNames(),
      username: user?.username,
      jwtSchoolId: SchoolAuthCloudService.accessTokenSchoolId(),
      linkedStudentIds: [
        ...?user?.linkedStudentIds,
        if ((user?.linkedStudentId ?? '').trim().isNotEmpty)
          user!.linkedStudentId!,
      ],
    );
  }

  /// INSERT WITH CHECK requires `upper(school_id) = jwt_school_id()`.
  @visibleForTesting
  static bool canWriteSchoolRow({
    required String? jwtSchoolId,
    required String? rowSchoolId,
  }) {
    final jwt = jwtSchoolId?.trim().toUpperCase() ?? '';
    final row = rowSchoolId?.trim().toUpperCase() ?? '';
    if (jwt.isEmpty || row.isEmpty) return false;
    return jwt == row;
  }

  /// Optimistic-concurrency reject from `app_documents_reject_stale`.
  static bool isStaleWrite(Object e) {
    final s = '$e'.toLowerCase();
    return s.contains('stale_write') || s.contains('updated elsewhere');
  }

  /// PostgREST 403 / `42501` RLS WITH CHECK failure. Retrying these every 5s
  /// is the upsert storm (JWT school empty, or row school ≠ token school).
  static bool isRlsForbidden(Object e) {
    final s = '$e'.toLowerCase();
    if (s.contains('jwt has no school')) return false;
    return s.contains('row-level security') ||
        s.contains('42501') ||
        s.contains('pgrst301') ||
        s.contains('write_denied') ||
        s.contains('not allowed to save') ||
        s.contains('does not match signed-in school') ||
        RegExp(r'(^|[^0-9])403([^0-9]|$)').hasMatch(s);
  }

  Map<String, dynamic> _rowToDoc(Map<String, dynamic> row) {
    final data = Map<String, dynamic>.from(
      (row['data'] as Map?)?.cast<String, dynamic>() ?? const {},
    );
    data['_docId'] = row['doc_id'];
    final columnSchool = '${row['school_id'] ?? ''}'.trim();
    final existing = '${data['schoolId'] ?? data['school_id'] ?? ''}'.trim();
    if (existing.isEmpty && columnSchool.isNotEmpty) {
      data['schoolId'] = columnSchool.toUpperCase();
    }
    return data;
  }

  /// Fees and inventory use an integer [rowVersion] so two editors cannot
  /// silently last-write-wins. The server increments on accept.
  static const versionedCollections = {
    'fees',
    'inventory_items',
    'classroom_inventory',
  };

  @visibleForTesting
  static int clientRowVersion(Map<String, dynamic> data) {
    final v = data['rowVersion'];
    if (v is int) return v;
    if (v is num) return v.toInt();
    return int.tryParse('$v') ?? 0;
  }

  static const _payloadEquality = DeepCollectionEquality();

  static bool _isVersioned(String collection) =>
      versionedCollections.contains(collection);

  /// True when two documents match aside from sync timestamps / local ids.
  /// Used so republishing an unchanged directory does not bump `updated_at`
  /// and wake every other signed-in client.
  @visibleForTesting
  static bool sameDocumentPayload(
    Map<String, dynamic> a,
    Map<String, dynamic> b,
  ) {
    return _payloadEquality.equals(_stripVolatile(a), _stripVolatile(b));
  }

  static Map<String, dynamic> _stripVolatile(Map<String, dynamic> data) {
    final copy = Map<String, dynamic>.from(data);
    copy.remove('_docId');
    copy.remove('updatedAt');
    copy.remove('updated_at');
    copy.remove('rowVersion');
    return copy;
  }

  static bool _isGuardError(Object e) {
    return isStaleWrite(e) || isRlsForbidden(e);
  }

  /// Page size for `readBySchool` / `readAll`. Stays at 1000 so a hosted
  /// Data API cap of 1000 cannot silently truncate the first page.
  @visibleForTesting
  static const readPageSize = 1000;

  /// Hard stop so a runaway loop cannot download unbounded rows.
  @visibleForTesting
  static const readMaxRows = 50000;

  @visibleForTesting
  static bool shouldFetchNextPage(
    int pageLength, {
    int pageSize = readPageSize,
  }) {
    return pageLength >= pageSize;
  }

  @visibleForTesting
  static (int from, int to) pageRange(
    int pageIndex, {
    int pageSize = readPageSize,
  }) {
    final from = pageIndex * pageSize;
    return (from, from + pageSize - 1);
  }

  /// Version the server expects: the value last stored, not a local 0 default.
  @visibleForTesting
  static int writeRowVersion({
    required String collection,
    Map<String, dynamic>? existing,
    required Map<String, dynamic> incoming,
  }) {
    if (!_isVersioned(collection)) return clientRowVersion(incoming);
    if (existing != null) return clientRowVersion(existing);
    return clientRowVersion(incoming);
  }

  static StateError _guardError(String collection, Object e) {
    final s = '$e'.toLowerCase();
    if (s.contains('stale_write')) {
      return StateError(
        'This $collection record was updated elsewhere. Reload and try again.',
      );
    }
    return StateError('Not allowed to save this $collection record.');
  }

  Future<void> createOrUpdate({
    required String collection,
    required String docId,
    required Map<String, dynamic> data,
    bool merge = true,
  }) async {
    final scoped = _withSchoolScope(Map<String, dynamic>.from(data));
    scoped.remove('_docId');

    Map<String, dynamic> payload = scoped;
    Map<String, dynamic>? existing;
    var existingReadFailed = false;
    if (merge) {
      try {
        existing = await readDoc(collection: collection, docId: docId);
        if (existing != null) {
          payload = {...existing, ...scoped};
          payload.remove('_docId');
        }
      } catch (_) {
        existingReadFailed = true;
      }
    }
    // The trigger also checks the previous row. Overwriting another class's
    // doc id is `write_denied` even when the new payload is in range.
    if (existing != null && !_rowAllowed(collection, docId, existing)) {
      throw StateError('Not allowed to save this $collection record.');
    }
    if (_isVersioned(collection) && existingReadFailed) {
      await CloudOutboxService.instance.enqueue(
        collection: collection,
        docId: docId,
        op: 'upsert',
        schoolId: _schoolIdOf(payload),
        data: payload,
        reason: 'could not read current rowVersion',
      );
      return;
    }
    if (existing != null && sameDocumentPayload(existing, payload)) {
      await CloudOutboxService.instance.ack(collection, docId);
      return;
    }
    payload['updatedAt'] = DateTime.now().toUtc().toIso8601String();
    if (_isVersioned(collection)) {
      payload['rowVersion'] = writeRowVersion(
        collection: collection,
        existing: existing,
        incoming: payload,
      );
    }

    final schoolId = _schoolIdOf(payload);
    if (schoolId == null || schoolId.isEmpty) {
      throw StateError(
        'Cannot save $collection/$docId without schoolId — sign in to a school first.',
      );
    }

    if (!_rowAllowed(collection, docId, payload)) {
      throw StateError('Not allowed to save this $collection record.');
    }

    final jwtSchool = SchoolAuthCloudService.accessTokenSchoolId();
    if (!canWriteSchoolRow(jwtSchoolId: jwtSchool, rowSchoolId: schoolId)) {
      if ((jwtSchool ?? '').trim().isEmpty) {
        await CloudOutboxService.instance.enqueue(
          collection: collection,
          docId: docId,
          op: 'upsert',
          schoolId: schoolId,
          data: payload,
          reason: 'JWT has no school',
        );
        throw StateError('Cannot save $collection/$docId — JWT has no school.');
      }
      throw StateError(
        'Cannot save $collection/$docId — school does not match signed-in school.',
      );
    }

    if (!SchoolAuthCloudService.accessTokenMayWriteAppDocuments()) {
      if (SchoolAuthCloudService.accessTokenJwtKind() == 'anon') {
        throw StateError('Cannot save $collection/$docId — sign in required.');
      }
      await CloudOutboxService.instance.enqueue(
        collection: collection,
        docId: docId,
        op: 'upsert',
        schoolId: schoolId,
        data: payload,
        reason: 'JWT has no app role',
      );
      throw StateError('Cannot save $collection/$docId — JWT has no app role.');
    }

    if (!available) {
      await CloudOutboxService.instance.enqueue(
        collection: collection,
        docId: docId,
        op: 'upsert',
        schoolId: schoolId,
        data: payload,
        reason: 'cloud unavailable',
      );
      return;
    }

    if (collection == 'conversations') {
      try {
        await db.rpc(
          'upsert_school_conversation',
          params: {'p_doc_id': docId, 'p_data': payload},
        );
        await CloudOutboxService.instance.ack(collection, docId);
        return;
      } catch (e) {
        final s = '$e'.toLowerCase();
        final rpcMissing =
            s.contains('upsert_school_conversation') ||
            s.contains('pgrst202') ||
            s.contains('does not exist') ||
            s.contains('42883') ||
            s.contains('404');
        if (!rpcMissing && _isGuardError(e)) {
          throw _guardError(collection, e);
        }
        if (!rpcMissing && kDebugMode) {
          debugPrint('upsert_school_conversation fallback: $e');
        }
      }
    }

    try {
      await db.from('app_documents').upsert({
        'collection': collection,
        'doc_id': docId,
        'school_id': schoolId,
        'data': payload,
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      }, onConflict: 'collection,school_id,doc_id');
      await CloudOutboxService.instance.ack(collection, docId);
    } catch (e) {
      if (_isGuardError(e)) {
        throw _guardError(collection, e);
      }
      await CloudOutboxService.instance.enqueue(
        collection: collection,
        docId: docId,
        op: 'upsert',
        schoolId: schoolId,
        data: payload,
        reason: '$e',
      );
      rethrow;
    }
  }

  /// Insert-only helper for append-only collections (e.g. school_audit_log).
  /// Skips quietly when the doc already exists so upsert cannot tamper.
  Future<void> insertIfAbsent({
    required String collection,
    required String docId,
    required Map<String, dynamic> data,
  }) async {
    if (!available) return;
    final existing = await readDoc(collection: collection, docId: docId);
    if (existing != null) return;
    final scoped = _withSchoolScope(Map<String, dynamic>.from(data));
    scoped.remove('_docId');
    scoped['updatedAt'] = DateTime.now().toUtc().toIso8601String();
    final schoolId = _schoolIdOf(scoped);
    if (!canWriteSchoolRow(
      jwtSchoolId: SchoolAuthCloudService.accessTokenSchoolId(),
      rowSchoolId: schoolId,
    )) {
      return;
    }
    if (!_rowAllowed(collection, docId, scoped)) return;
    if (!SchoolAuthCloudService.accessTokenMayWriteAppDocuments()) return;
    await db.from('app_documents').insert({
      'collection': collection,
      'doc_id': docId,
      'school_id': schoolId,
      'data': scoped,
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<void> deleteDoc({
    required String collection,
    required String docId,
  }) async {
    if (!available) {
      await CloudOutboxService.instance.enqueue(
        collection: collection,
        docId: docId,
        op: 'delete',
        schoolId: AuthService.activeSchoolId,
        reason: 'cloud unavailable',
      );
      return;
    }
    final schoolId = AuthService.activeSchoolId?.trim().toUpperCase();
    var q = db
        .from('app_documents')
        .delete()
        .eq('collection', collection)
        .eq('doc_id', docId);
    if (schoolId != null && schoolId.isNotEmpty) {
      q = q.eq('school_id', schoolId);
    }
    try {
      await q;
      await CloudOutboxService.instance.ack(collection, docId);
    } catch (e) {
      await CloudOutboxService.instance.enqueue(
        collection: collection,
        docId: docId,
        op: 'delete',
        schoolId: schoolId,
        reason: '$e',
      );
      rethrow;
    }
  }

  Future<Map<String, dynamic>?> readDoc({
    required String collection,
    required String docId,
  }) async {
    if (!available) return null;
    var q = db
        .from('app_documents')
        .select()
        .eq('collection', collection)
        .eq('doc_id', docId);
    final sid = _resolvedSchoolId();
    if (sid != null && sid.isNotEmpty) {
      q = q.eq('school_id', sid);
    }
    final row = await q.maybeSingle();
    if (row == null) return null;
    return _rowToDoc(Map<String, dynamic>.from(row));
  }

  Future<List<Map<String, dynamic>>> readAll(String collection) async {
    return readBySchool(collection, schoolId: null);
  }

  Future<List<Map<String, dynamic>>> readBySchool(
    String collection, {
    String? schoolId,
    String? whereInField,
    List<String>? whereInValues,
    String? arrayContainsAnyField,
    List<String>? arrayContainsAnyValues,
    Map<String, Object?> equals = const {},
    DateTime? updatedSince,
  }) async {
    if (!available) return const [];
    final sid = schoolId?.trim();
    final inValues = (whereInValues ?? const [])
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    final arrayValues = (arrayContainsAnyValues ?? const [])
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();

    if (whereInField != null && inValues.isEmpty) return const [];
    if (arrayContainsAnyField != null && arrayValues.isEmpty) {
      return const [];
    }

    try {
      final rows = await _readPagedRows(
        collection: collection,
        schoolId: sid,
        updatedSince: updatedSince,
      );
      var docs = rows
          .map((r) => _rowToDoc(Map<String, dynamic>.from(r)))
          .toList();

      for (final entry in equals.entries) {
        docs = docs.where((d) => d[entry.key] == entry.value).toList();
      }
      if (whereInField != null) {
        final set = inValues.map((e) => e.toUpperCase()).toSet();
        docs = docs
            .where((d) => set.contains('${d[whereInField]}'.toUpperCase()))
            .toList();
      }
      if (arrayContainsAnyField != null) {
        final set = arrayValues.map((e) => e.toUpperCase()).toSet();
        docs = docs.where((d) {
          final raw = d[arrayContainsAnyField];
          if (raw is List) {
            return raw.any((e) => set.contains('$e'.toUpperCase()));
          }
          return false;
        }).toList();
      }
      return docs;
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[FirestoreCrud] readBySchool($collection, $schoolId) failed: $e',
        );
      }
      rethrow;
    }
  }

  /// Walks PostgREST `.range()` pages until a short page, so a 1000-row
  /// (or 5000-row) Data API cap cannot hide the rest of the school.
  Future<List<Map<String, dynamic>>> _readPagedRows({
    required String collection,
    String? schoolId,
    DateTime? updatedSince,
  }) async {
    final rows = <Map<String, dynamic>>[];
    var pageIndex = 0;
    while (rows.length < readMaxRows) {
      final (from, to) = pageRange(pageIndex);
      var query = db
          .from('app_documents')
          .select()
          .eq('collection', collection);
      if (schoolId != null && schoolId.isNotEmpty) {
        query = query.eq('school_id', schoolId.trim().toUpperCase());
      }
      if (updatedSince != null) {
        query = query.gt('updated_at', updatedSince.toUtc().toIso8601String());
      }
      final page = await query.order('doc_id').range(from, to);
      final list = page as List;
      for (final row in list) {
        if (row is Map) {
          rows.add(Map<String, dynamic>.from(row));
        }
      }
      if (!shouldFetchNextPage(list.length)) break;
      pageIndex++;
    }
    if (kDebugMode && rows.length >= readMaxRows) {
      debugPrint(
        '[DocumentStore] $collection hit readMaxRows=$readMaxRows; '
        'further rows were not fetched',
      );
    }
    return rows;
  }

  Future<({Map<String, Map<String, dynamic>> byId, bool loadFailed})>
  _existingDocsById(String collection) async {
    try {
      final existing = await readBySchool(
        collection,
        schoolId: _resolvedSchoolId(),
      );
      return (
        byId: {for (final doc in existing) '${doc['_docId']}': doc},
        loadFailed: false,
      );
    } catch (_) {
      return (byId: const <String, Map<String, dynamic>>{}, loadFailed: true);
    }
  }

  Future<void> writeBatch({
    required String collection,
    required List<Map<String, dynamic>> items,
    required String Function(Map<String, dynamic> item) docIdFor,
  }) async {
    if (!available || items.isEmpty) return;
    final allowed = <Map<String, dynamic>>[];
    for (final item in items) {
      if (_rowAllowed(collection, docIdFor(item), item)) allowed.add(item);
    }
    if (allowed.isEmpty) {
      if (kDebugMode) {
        debugPrint(
          '[DocumentStore] skip writeBatch $collection — '
          'this role cannot write these rows',
        );
      }
      return;
    }
    items = allowed;
    if (!SchoolAuthCloudService.accessTokenMayWriteAppDocuments()) {
      if (kDebugMode) {
        debugPrint(
          '[DocumentStore] skip writeBatch $collection — '
          'JWT is anonymous or missing a school role',
        );
      }
      return;
    }
    final jwtSchool = SchoolAuthCloudService.accessTokenSchoolId();
    if ((jwtSchool ?? '').trim().isEmpty) {
      if (kDebugMode) {
        debugPrint(
          '[DocumentStore] skip writeBatch $collection — JWT has no school',
        );
      }
      return;
    }
    final loaded = await _existingDocsById(collection);
    if (_isVersioned(collection) && loaded.loadFailed) {
      if (kDebugMode) {
        debugPrint(
          '[DocumentStore] skip $collection writeBatch — '
          'could not read current rowVersion',
        );
      }
      return;
    }
    final existingById = loaded.byId;
    const chunkSize = 200;
    for (var start = 0; start < items.length; start += chunkSize) {
      final end = start + chunkSize > items.length
          ? items.length
          : start + chunkSize;
      final chunk = items.sublist(start, end);
      final rows = <Map<String, dynamic>>[];
      for (final item in chunk) {
        final id = docIdFor(item);
        final scoped = _withSchoolScope(Map<String, dynamic>.from(item));
        scoped.remove('_docId');
        final existing = existingById[id];
        if (existing != null && !_rowAllowed(collection, id, existing)) {
          continue;
        }
        if (existing != null && sameDocumentPayload(existing, scoped)) {
          continue;
        }
        scoped['updatedAt'] = DateTime.now().toUtc().toIso8601String();
        if (_isVersioned(collection)) {
          scoped['rowVersion'] = writeRowVersion(
            collection: collection,
            existing: existing,
            incoming: scoped,
          );
        }
        final rowSchool = _schoolIdOf(scoped);
        if (!canWriteSchoolRow(
          jwtSchoolId: jwtSchool,
          rowSchoolId: rowSchool,
        )) {
          continue;
        }
        rows.add({
          'collection': collection,
          'doc_id': id,
          'school_id': rowSchool,
          'data': scoped,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      }
      if (rows.isEmpty) continue;
      try {
        await db
            .from('app_documents')
            .upsert(rows, onConflict: 'collection,school_id,doc_id');
      } catch (e) {
        // One RLS-denied seed row used to abort the whole teacher upsert,
        // so their own homework / grades / attendance never reached cloud.
        if (kDebugMode) {
          debugPrint(
            '[DocumentStore] writeBatch chunk failed, retrying per row: $e',
          );
        }
        Object? firstNonGuard;
        var anyOk = false;
        for (final row in rows) {
          try {
            await db.from('app_documents').upsert([
              row,
            ], onConflict: 'collection,school_id,doc_id');
            anyOk = true;
          } catch (rowError) {
            if (_isGuardError(rowError)) {
              if (kDebugMode) {
                debugPrint('[DocumentStore] skip ${row['doc_id']}: $rowError');
              }
              continue;
            }
            firstNonGuard ??= rowError;
          }
        }
        if (!anyOk && firstNonGuard != null) {
          throw firstNonGuard;
        }
      }
    }
  }

  Stream<List<Map<String, dynamic>>> watchAll(
    String collection, {
    String? schoolId,
  }) {
    if (!available) {
      return const Stream<List<Map<String, dynamic>>>.empty();
    }
    final sid = (schoolId ?? _resolvedSchoolId())?.trim().toUpperCase();
    return db
        .from('app_documents')
        .stream(primaryKey: ['collection', 'school_id', 'doc_id'])
        .eq('collection', collection)
        .map((rows) {
          final docs = <Map<String, dynamic>>[];
          for (final raw in rows) {
            final row = Map<String, dynamic>.from(raw);
            if (sid != null && sid.isNotEmpty) {
              final rowSchool =
                  '${row['school_id'] ?? ''}'.trim().toUpperCase();
              if (rowSchool != sid) continue;
            }
            docs.add(_rowToDoc(row));
          }
          return docs;
        });
  }
}
