import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/database/supabase/supabase_bootstrap.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/cloud/document_store.dart';
import 'package:mayabela/services/rbac/module_right.dart';
import 'package:mayabela/services/rbac/staff_dashboard_modules.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/school_audit_log_service.dart';
import 'package:mayabela/services/school_auth_cloud_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

/// Per-school role catalog: built-in defaults + module checkbox overrides +
/// custom roles the school owner adds.
class SchoolRoleCatalogService {
  SchoolRoleCatalogService._();
  static final instance = SchoolRoleCatalogService._();

  static const _prefsPrefix = 'school_role_catalog_v1_';
  static const _collection = 'school_role_catalogs';

  final Map<String, _SchoolRoleCatalog> _bySchool = {};
  final Map<String, Future<void>> _loads = {};
  DocumentStore get _crud => DocumentStore();

  String? get _activeSchoolId =>
      AuthService.activeSchoolId ?? AuthService.sessionSchoolId;

  Future<void> ensureLoaded([String? schoolId]) =>
      _ensureLoaded(schoolId, forceRefresh: false);

  /// Re-read cloud/prefs so a staff login picks up the owner's latest grants.
  Future<void> reload([String? schoolId]) =>
      _ensureLoaded(schoolId, forceRefresh: true);

  Future<void> _ensureLoaded(
    String? schoolId, {
    required bool forceRefresh,
  }) async {
    final sid = (schoolId ?? _activeSchoolId ?? '').trim();
    if (sid.isEmpty) return;
    if (!forceRefresh && _bySchool.containsKey(sid)) return;
    final pending = _loads[sid];
    if (pending != null && !forceRefresh) {
      await pending;
      return;
    }
    final future = _loadAndUpgrade(sid);
    _loads[sid] = future;
    try {
      await future;
    } finally {
      if (identical(_loads[sid], future)) _loads.remove(sid);
    }
  }

  Future<void> _loadAndUpgrade(String sid) async {
    await _load(sid);
    _upgradeVicePresidentOverride(sid);
  }

  /// Schools with stale role overrides get newly added default permissions.
  void _upgradeVicePresidentOverride(String sid) {
    final catalog = _bySchool[sid];
    if (catalog == null) return;
    var changed = false;
    changed = _mergeOverrideExtras(
          catalog,
          StaffRoles.vicePresident,
          const {
            SchoolPermissions.sendAnnouncements,
            SchoolPermissions.manageLearningMaterials,
            SchoolPermissions.manageMaterialAccess,
            SchoolPermissions.accessSupport,
            SchoolPermissions.messageParents,
            SchoolPermissions.manageStudents,
            SchoolPermissions.manageParentLinks,
            SchoolPermissions.manageFees,
            SchoolPermissions.recordPayments,
            SchoolPermissions.manageStaffAccounts,
            SchoolPermissions.manageBuses,
            SchoolPermissions.manageDrivers,
            SchoolPermissions.assignStudentTransport,
            SchoolPermissions.manageQaFindings,
            SchoolPermissions.manageDigitalOps,
          },
        ) ||
        changed;
    changed = _mergeOverrideExtras(
          catalog,
          StaffRoles.humanResource,
          const {
            SchoolPermissions.accessSupport,
            SchoolPermissions.messageParents,
            SchoolPermissions.viewTransport,
            SchoolPermissions.manageBuses,
            SchoolPermissions.manageDrivers,
            SchoolPermissions.assignStudentTransport,
            SchoolPermissions.viewStudents,
            SchoolPermissions.viewAllSchoolData,
          },
        ) ||
        changed;
    changed = _mergeOverrideExtras(
          catalog,
          StaffRoles.sectionDirector,
          const {
            SchoolPermissions.accessSupport,
            SchoolPermissions.messageParents,
            SchoolPermissions.viewTransport,
            SchoolPermissions.assignStudentTransport,
            SchoolPermissions.manageParentLinks,
            SchoolPermissions.viewAllGrades,
            SchoolPermissions.viewAllSchoolData,
            SchoolPermissions.approveGrades,
            SchoolPermissions.sendAnnouncements,
          },
        ) ||
        changed;
    changed = _mergeOverrideExtras(
          catalog,
          StaffRoles.principal,
          const {
            SchoolPermissions.viewAllSchoolData,
            SchoolPermissions.manageDigitalOps,
          },
        ) ||
        changed;
    changed = _mergeOverrideExtras(
          catalog,
          StaffRoles.generalManager,
          const {SchoolPermissions.manageDigitalOps},
        ) ||
        changed;
    changed = _mergeOverrideExtras(
          catalog,
          StaffRoles.studentAffairs,
          const {SchoolPermissions.viewAllSchoolData},
        ) ||
        changed;
    changed = _mergeOverrideExtras(
          catalog,
          StaffRoles.registrar,
          const {
            SchoolPermissions.viewAllSchoolData,
            SchoolPermissions.manageDigitalOps,
          },
        ) ||
        changed;
    changed = _mergeOverrideExtras(
          catalog,
          StaffRoles.accountant,
          const {SchoolPermissions.viewAllSchoolData},
        ) ||
        changed;
    changed = _mergeOverrideExtras(
          catalog,
          StaffRoles.transportAdmin,
          const {SchoolPermissions.viewAllSchoolData},
        ) ||
        changed;
    if (changed) unawaited(_persist(sid, catalog));
  }

  bool _mergeOverrideExtras(
    _SchoolRoleCatalog catalog,
    String roleKey,
    Set<String> extras,
  ) {
    final override = catalog.overrides[roleKey];
    if (override == null) return false;
    if (extras.every(override.contains)) return false;
    catalog.overrides[roleKey] = {...override, ...extras};
    return true;
  }

  /// Roles available when assigning to staff (built-in + custom, with overrides).
  List<StaffRole> rolesForAssign({String? schoolId}) {
    final sid = (schoolId ?? _activeSchoolId ?? '').trim();
    final catalog = _bySchool[sid];
    final out = <StaffRole>[];
    for (final base in StaffRoles.templates) {
      out.add(_applyOverride(base, catalog));
    }
    if (catalog != null) {
      for (final custom in catalog.customRoles) {
        out.add(custom);
      }
    }
    return out;
  }

  /// Default first gate: Department Head reviews the teacher's plan.
  static const defaultLessonPlanReviewerRoleKey = StaffRoles.departmentHead;

  /// Default second gate: Vice Principal approves it for parents.
  static const defaultLessonPlanApproverRoleKey = StaffRoles.vicePresident;

  String lessonPlanReviewerRoleKey({String? schoolId}) {
    return _workflowRole(
      schoolId: schoolId,
      stored: _catalogFor(schoolId)?.lessonPlanReviewerRoleKey,
      fallback: defaultLessonPlanReviewerRoleKey,
    );
  }

  String lessonPlanApproverRoleKey({String? schoolId}) {
    return _workflowRole(
      schoolId: schoolId,
      stored: _catalogFor(schoolId)?.lessonPlanApproverRoleKey,
      fallback: defaultLessonPlanApproverRoleKey,
    );
  }

  String lessonPlanReviewerLabel({String? schoolId}) =>
      _workflowRoleLabel(lessonPlanReviewerRoleKey(schoolId: schoolId), schoolId);

  String lessonPlanApproverLabel({String? schoolId}) =>
      _workflowRoleLabel(lessonPlanApproverRoleKey(schoolId: schoolId), schoolId);

  /// Roles the owner can pick as reviewer or approver (built-in + custom).
  List<StaffRole> lessonPlanWorkflowRoleChoices({String? schoolId}) {
    return [
      for (final role in rolesForAssign(schoolId: schoolId))
        if (!role.ownerOnly) role,
    ];
  }

  bool get currentUserCanConfigureLessonPlanWorkflow {
    if (AuthService.currentUser?.roleKey == AuthService.roleAdmin) return true;
    return StaffRoles.holds(
      AuthService.currentUser?.staffRoles ?? const <String>[],
      StaffRoles.fullAccess,
    );
  }

  bool currentUserCanReviewLessonPlans({String? schoolId}) =>
      _currentUserHoldsWorkflowRole(
        lessonPlanReviewerRoleKey(schoolId: schoolId),
      );

  bool currentUserCanApproveLessonPlans({String? schoolId}) =>
      _currentUserHoldsWorkflowRole(
        lessonPlanApproverRoleKey(schoolId: schoolId),
      );

  Future<String?> setLessonPlanWorkflow({
    required String reviewerRoleKey,
    required String approverRoleKey,
    String? schoolId,
  }) async {
    if (!currentUserCanConfigureLessonPlanWorkflow) return 'not_allowed';
    final sid = (schoolId ?? _activeSchoolId ?? '').trim();
    if (sid.isEmpty) return 'no_school';
    final reviewer = _canonicalWorkflowRole(reviewerRoleKey, schoolId: sid);
    final approver = _canonicalWorkflowRole(approverRoleKey, schoolId: sid);
    if (reviewer == null || approver == null) return 'unknown_role';

    await ensureLoaded(sid);
    final catalog = _bySchool.putIfAbsent(sid, _SchoolRoleCatalog.new);
    catalog.lessonPlanReviewerRoleKey = reviewer;
    catalog.lessonPlanApproverRoleKey = approver;
    final cloudErr = await _persist(sid, catalog);
    await SchoolAuditLogService.instance.log(
      action: 'lesson_plan_workflow_updated',
      schoolId: sid,
      entityType: 'staff_role',
      entityId: sid,
      detail: 'Lesson plan reviewer=$reviewer approver=$approver',
      after: {
        'lessonPlanReviewerRoleKey': reviewer,
        'lessonPlanApproverRoleKey': approver,
      },
    );
    return cloudErr;
  }

  _SchoolRoleCatalog? _catalogFor(String? schoolId) {
    final sid = (schoolId ?? _activeSchoolId ?? '').trim();
    if (sid.isEmpty) return null;
    return _bySchool[sid];
  }

  String _workflowRole({
    required String? schoolId,
    required String? stored,
    required String fallback,
  }) {
    final raw = (stored ?? '').trim();
    if (raw.isEmpty) return fallback;
    return _canonicalWorkflowRole(raw, schoolId: schoolId) ?? fallback;
  }

  String _workflowRoleLabel(String roleKey, String? schoolId) {
    return lookup(roleKey, schoolId: schoolId)?.labelEn ?? roleKey;
  }

  String? _canonicalWorkflowRole(String raw, {String? schoolId}) {
    final key = StaffRoles.canonicalize(raw);
    final role = lookup(key, schoolId: schoolId);
    if (role == null || role.ownerOnly) return null;
    return role.key;
  }

  bool _currentUserHoldsWorkflowRole(String roleKey) {
    if (AuthService.currentUser?.roleKey == AuthService.roleAdmin) return true;
    return StaffRoles.holds(
      AuthService.currentUser?.staffRoles ?? const <String>[],
      roleKey,
    );
  }

  StaffRole? lookup(String key, {String? schoolId}) {
    final canonical = StaffRoles.canonicalize(key);
    for (final role in rolesForAssign(schoolId: schoolId)) {
      if (role.key == canonical || role.key == key.trim().toLowerCase()) {
        return role;
      }
    }
    return StaffRoles.lookup(key);
  }

  Set<String> permissionsForRoles(
    Iterable<String> roleKeys, {
    String? schoolId,
  }) {
    final out = <String>{};
    for (final key in roleKeys) {
      final role = lookup(key, schoolId: schoolId);
      if (role == null) continue;
      out.addAll(role.permissions);
    }
    return out;
  }

  bool hasModuleRights(String roleKey, {String? schoolId}) {
    final sid = (schoolId ?? _activeSchoolId ?? '').trim();
    final catalog = _bySchool[sid];
    if (catalog == null) return false;
    final key = StaffRoles.canonicalize(roleKey);
    return catalog.moduleRights.containsKey(key) ||
        catalog.moduleRights.containsKey(roleKey.trim().toLowerCase());
  }

  ModuleRight? moduleRightFor(
    String roleKey,
    String moduleId, {
    String? schoolId,
  }) {
    final map = moduleRightsFor(roleKey, schoolId: schoolId);
    if (map == null) return null;
    final id = moduleId.trim();
    if (id.isEmpty) return null;
    final stored = map[id];
    return stored;
  }

  Map<String, ModuleRight>? moduleRightsFor(String roleKey, {String? schoolId}) {
    final sid = (schoolId ?? _activeSchoolId ?? '').trim();
    final catalog = _bySchool[sid];
    if (catalog == null) return null;
    final key = StaffRoles.canonicalize(roleKey);
    final raw = catalog.moduleRights[key] ??
        catalog.moduleRights[roleKey.trim().toLowerCase()];
    if (raw == null) return null;
    return {
      for (final entry in raw.entries) entry.key: ModuleRight.parse(entry.value),
    };
  }

  Future<String?> saveRoleModules({
    required String roleKey,
    required Set<String> permissions,
    Map<String, ModuleRight>? moduleRights,
    String? schoolId,
  }) async {
    if (AuthService.currentUser?.roleKey != AuthService.roleAdmin) {
      return 'not_allowed';
    }
    final sid = (schoolId ?? _activeSchoolId ?? '').trim();
    if (sid.isEmpty) return 'no_school';

    final key = StaffRoles.canonicalize(roleKey);
    final base = StaffRoles.lookup(key);
    if (base != null && (base.ownerOnly || !base.customizable)) {
      return 'not_customizable';
    }

    await ensureLoaded(sid);
    final catalog = _bySchool.putIfAbsent(sid, _SchoolRoleCatalog.new);
    final next = StaffDashboardModules.withBaseline(permissions);
    if (base != null) {
      catalog.overrides[key] = next;
    } else {
      final existing = catalog.customRoles.indexWhere((r) => r.key == key);
      if (existing < 0) return 'unknown_role';
      catalog.customRoles[existing] =
          catalog.customRoles[existing].copyWith(permissions: next);
    }
    if (moduleRights != null) {
      catalog.moduleRights[key] = {
        for (final entry in moduleRights.entries) entry.key: entry.value.name,
      };
    }
    final cloudErr = await _persist(sid, catalog);
    unawaited(_restampHolders(sid, key));
    await SchoolAuditLogService.instance.log(
      action: 'staff_role_modules_updated',
      schoolId: sid,
      entityType: 'staff_role',
      entityId: key,
      detail: 'Updated modules/permissions for $key',
      after: {
        'permissions': next.toList()..sort(),
        if (moduleRights != null)
          'moduleRights': {
            for (final entry in moduleRights.entries) entry.key: entry.value.name,
          },
      },
    );
    return cloudErr;
  }

  Future<String?> addCustomRole({
    required String label,
    required Set<String> permissions,
    String? schoolId,
  }) async {
    if (AuthService.currentUser?.roleKey != AuthService.roleAdmin) {
      return 'not_allowed';
    }
    final sid = (schoolId ?? _activeSchoolId ?? '').trim();
    if (sid.isEmpty) return 'no_school';
    final cleanLabel = label.trim();
    if (cleanLabel.isEmpty) return 'empty_label';

    await ensureLoaded(sid);
    final catalog = _bySchool.putIfAbsent(sid, _SchoolRoleCatalog.new);
    final key =
        'custom_${DateTime.now().millisecondsSinceEpoch.toRadixString(36)}';
    catalog.customRoles.add(
      StaffRole(
        key: key,
        labelEn: cleanLabel,
        labelAm: cleanLabel,
        labelOm: cleanLabel,
        permissions: StaffDashboardModules.withBaseline(permissions),
        builtIn: false,
      ),
    );
    catalog.moduleRights[key] = {};
    final cloudErr = await _persist(sid, catalog);
    await SchoolAuditLogService.instance.log(
      action: 'staff_role_created',
      schoolId: sid,
      entityType: 'staff_role',
      entityId: key,
      detail: 'Custom role "$cleanLabel"',
    );
    return cloudErr;
  }

  Future<String?> deleteCustomRole(String roleKey, {String? schoolId}) async {
    if (AuthService.currentUser?.roleKey != AuthService.roleAdmin) {
      return 'not_allowed';
    }
    final sid = (schoolId ?? _activeSchoolId ?? '').trim();
    if (sid.isEmpty) return 'no_school';
    final key = roleKey.trim().toLowerCase();
    if (!key.startsWith('custom_')) return 'not_custom';

    await ensureLoaded(sid);
    final catalog = _bySchool[sid];
    if (catalog == null) return 'unknown_role';
    final before = catalog.customRoles.length;
    catalog.customRoles.removeWhere((r) => r.key == key);
    if (catalog.customRoles.length == before) return 'unknown_role';
    catalog.moduleRights.remove(key);
    return _persist(sid, catalog);
  }

  /// Rename a built-in or custom role. The key stays the same so permissions
  /// and logins keep working; staff see the new title after next sign-in.
  Future<String?> renameRole({
    required String roleKey,
    required String label,
    String? schoolId,
  }) async {
    if (AuthService.currentUser?.roleKey != AuthService.roleAdmin) {
      return 'not_allowed';
    }
    final sid = (schoolId ?? _activeSchoolId ?? '').trim();
    if (sid.isEmpty) return 'no_school';
    final cleanLabel = label.trim();
    if (cleanLabel.isEmpty) return 'empty_label';

    await ensureLoaded(sid);
    final catalog = _bySchool.putIfAbsent(sid, _SchoolRoleCatalog.new);
    final key = StaffRoles.canonicalize(roleKey);
    final customIdx = catalog.customRoles.indexWhere((r) => r.key == key);
    if (customIdx >= 0) {
      catalog.customRoles[customIdx] = catalog.customRoles[customIdx].copyWith(
        labelEn: cleanLabel,
        labelAm: cleanLabel,
        labelOm: cleanLabel,
      );
    } else {
      final base = StaffRoles.lookup(key);
      if (base == null) return 'unknown_role';
      catalog.labelOverrides[key] = cleanLabel;
    }
    final cloudErr = await _persist(sid, catalog);
    await SchoolAuditLogService.instance.log(
      action: 'staff_role_renamed',
      schoolId: sid,
      entityType: 'staff_role',
      entityId: key,
      detail: 'Role title set to "$cleanLabel"',
    );
    return cloudErr;
  }

  StaffRole _applyOverride(StaffRole base, _SchoolRoleCatalog? catalog) {
    final override = catalog?.overrides[base.key];
    final label = catalog?.labelOverrides[base.key];
    if (override == null && (label == null || label.isEmpty)) return base;
    return base.copyWith(
      permissions: override == null
          ? null
          : StaffDashboardModules.withBaseline(override),
      labelEn: label,
      labelAm: label,
      labelOm: label,
    );
  }

  Future<void> _load(String sid) async {
    if (_crud.available) {
      try {
        await SupabaseBootstrap.tryInitialize(deferAnonymousAuth: true);
        final data = await _readCloudCatalog(sid);
        if (data != null) {
          _bySchool[sid] = _SchoolRoleCatalog.fromJson(data);
          await _savePrefs(sid, _bySchool[sid]!);
          return;
        }
      } catch (e) {
        if (kDebugMode) debugPrint('SchoolRoleCatalogService cloud load: $e');
      }
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_prefsPrefix$sid') ??
          prefs.getString('$_prefsPrefix${sid.toUpperCase()}') ??
          prefs.getString('$_prefsPrefix${sid.toLowerCase()}');
      if (raw != null && raw.isNotEmpty) {
        _bySchool[sid] = _SchoolRoleCatalog.fromJson(
          jsonDecode(raw) as Map<String, dynamic>,
        );
        return;
      }
    } catch (e) {
      if (kDebugMode) debugPrint('SchoolRoleCatalogService prefs load: $e');
    }

    _bySchool[sid] = _SchoolRoleCatalog();
  }

  Future<Map<String, dynamic>?> _readCloudCatalog(String sid) async {
    final jwtSchool = (SupabaseBootstrap.isInitialized
            ? (SupabaseBootstrap.client.auth.currentUser
                    ?.appMetadata['schoolId'] as String?)
                ?.trim()
            : null) ??
        '';
    final ids = <String>{
      sid,
      sid.toUpperCase(),
      sid.toLowerCase(),
      if (jwtSchool.isNotEmpty) jwtSchool,
    };
    for (final id in ids) {
      final data = await _crud.readDoc(collection: _collection, docId: id);
      if (data != null) return data;
    }
    return null;
  }

  Future<void> _restampHolders(String sid, String roleKey) async {
    final canonical = StaffRoles.canonicalize(roleKey);
    for (final teacher
        in TeacherRegistryService.instance.teachersForSchool(sid)) {
      final roles = [
        for (final raw in teacher.staffRoles) StaffRoles.canonicalize(raw),
      ];
      if (!roles.contains(canonical)) continue;
      final username = teacher.loginUsername?.trim().toLowerCase() ?? '';
      if (username.isEmpty) continue;
      final combined = permissionsForRoles(roles, schoolId: sid).toList()
        ..sort();
      final account = AuthService.findUser(username);
      if (account == null) continue;
      account.staffRoles = List<String>.from(roles);
      account.staffPermissions = List<String>.from(combined);
      AuthService.mergePersistedUser(account);
      try {
        await SchoolAuthCloudService.instance.upsertAccount(
          user: account,
          staffRoles: roles,
          staffPermissions: combined,
        );
      } catch (e) {
        if (kDebugMode) {
          debugPrint('SchoolRoleCatalogService restamp $username: $e');
        }
      }
    }
  }

  Future<String?> _persist(String sid, _SchoolRoleCatalog catalog) async {
    await _savePrefs(sid, catalog);
    if (!_crud.available) return null;
    try {
      await SupabaseBootstrap.tryInitialize(deferAnonymousAuth: true);
      try {
        await SupabaseBootstrap.client.auth.refreshSession();
      } catch (_) {}
      if (!await SupabaseBootstrap.ensureAnonymousAuthReady()) {
        return 'cloud_session';
      }
      // Use the JWT school id exactly — RLS compares case-sensitively.
      final jwtSchool = (SupabaseBootstrap.client.auth.currentUser
                  ?.appMetadata['schoolId'] as String?)
              ?.trim() ??
          sid;
      final docId =
          jwtSchool.toUpperCase() == sid.toUpperCase() ? jwtSchool : sid;
      await _crud.createOrUpdate(
        collection: _collection,
        docId: docId,
        data: {
          ...catalog.toJson(),
          'schoolId': jwtSchool,
        },
      );
      return null;
    } catch (e) {
      if (kDebugMode) debugPrint('SchoolRoleCatalogService cloud save: $e');
      return 'cloud_failed';
    }
  }

  Future<void> _savePrefs(String sid, _SchoolRoleCatalog catalog) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_prefsPrefix$sid', jsonEncode(catalog.toJson()));
    } catch (_) {}
  }

  @visibleForTesting
  void resetForTests() {
    _bySchool.clear();
    _loads.clear();
  }

  @visibleForTesting
  void putEmptyForTests(String schoolId) {
    final sid = schoolId.trim();
    if (sid.isEmpty) return;
    _bySchool[sid] = _SchoolRoleCatalog();
  }

  @visibleForTesting
  void seedLessonPlanWorkflowForTests({
    required String schoolId,
    required String reviewerRoleKey,
    required String approverRoleKey,
  }) {
    final sid = schoolId.trim();
    if (sid.isEmpty) return;
    final catalog = _bySchool.putIfAbsent(sid, _SchoolRoleCatalog.new);
    catalog.lessonPlanReviewerRoleKey =
        _canonicalWorkflowRole(reviewerRoleKey, schoolId: sid) ??
        reviewerRoleKey.trim().toLowerCase();
    catalog.lessonPlanApproverRoleKey =
        _canonicalWorkflowRole(approverRoleKey, schoolId: sid) ??
        approverRoleKey.trim().toLowerCase();
  }

  @visibleForTesting
  void seedModuleRightsForTests({
    required String schoolId,
    required String roleKey,
    required Map<String, ModuleRight> rights,
    Set<String>? permissions,
  }) {
    final sid = schoolId.trim();
    if (sid.isEmpty) return;
    final catalog = _bySchool.putIfAbsent(sid, _SchoolRoleCatalog.new);
    final key = StaffRoles.canonicalize(roleKey);
    catalog.moduleRights[key] = {
      for (final entry in rights.entries) entry.key: entry.value.name,
    };
    if (permissions != null) {
      catalog.overrides[key] = StaffDashboardModules.withBaseline(permissions);
    }
  }
}

class _SchoolRoleCatalog {
  _SchoolRoleCatalog({
    Map<String, Set<String>>? overrides,
    Map<String, String>? labelOverrides,
    List<StaffRole>? customRoles,
    Map<String, Map<String, String>>? moduleRights,
    this.lessonPlanReviewerRoleKey,
    this.lessonPlanApproverRoleKey,
  })  : overrides = overrides ?? {},
        labelOverrides = labelOverrides ?? {},
        customRoles = customRoles ?? [],
        moduleRights = moduleRights ?? {};

  final Map<String, Set<String>> overrides;
  final Map<String, String> labelOverrides;
  final List<StaffRole> customRoles;

  /// roleKey → moduleId → none|read|edit. Presence of the role key means the
  /// owner saved an explicit map (missing module ids count as none).
  final Map<String, Map<String, String>> moduleRights;

  String? lessonPlanReviewerRoleKey;
  String? lessonPlanApproverRoleKey;

  Map<String, dynamic> toJson() => {
        'overrides': {
          for (final e in overrides.entries)
            e.key: e.value.toList()..sort(),
        },
        'moduleRights': {
          for (final e in moduleRights.entries)
            e.key: Map<String, String>.from(e.value),
        },
        'labelOverrides': Map<String, String>.from(labelOverrides),
        if (lessonPlanReviewerRoleKey != null &&
            lessonPlanReviewerRoleKey!.trim().isNotEmpty)
          'lessonPlanReviewerRoleKey': lessonPlanReviewerRoleKey,
        if (lessonPlanApproverRoleKey != null &&
            lessonPlanApproverRoleKey!.trim().isNotEmpty)
          'lessonPlanApproverRoleKey': lessonPlanApproverRoleKey,
        'customRoles': [
          for (final r in customRoles)
            {
              'key': r.key,
              'labelEn': r.labelEn,
              'labelAm': r.labelAm,
              'labelOm': r.labelOm,
              'permissions': r.permissions.toList()..sort(),
            },
        ],
      };

  factory _SchoolRoleCatalog.fromJson(Map<String, dynamic> json) {
    final overridesRaw = json['overrides'];
    final overrides = <String, Set<String>>{};
    if (overridesRaw is Map) {
      for (final e in overridesRaw.entries) {
        final perms = e.value;
        overrides[e.key.toString()] = {
          if (perms is List) for (final p in perms) p.toString(),
        };
      }
    }
    final moduleRights = <String, Map<String, String>>{};
    final rightsRaw = json['moduleRights'];
    if (rightsRaw is Map) {
      for (final e in rightsRaw.entries) {
        final value = e.value;
        if (value is! Map) continue;
        moduleRights[e.key.toString()] = {
          for (final inner in value.entries)
            inner.key.toString(): inner.value.toString(),
        };
      }
    }
    final custom = <StaffRole>[];
    final customRaw = json['customRoles'];
    if (customRaw is List) {
      for (final row in customRaw) {
        if (row is! Map) continue;
        final map = Map<String, dynamic>.from(row);
        final key = (map['key'] as String?)?.trim().toLowerCase() ?? '';
        if (key.isEmpty) continue;
        final label = (map['labelEn'] as String?)?.trim() ?? key;
        final perms = <String>{
          if (map['permissions'] is List)
            for (final p in map['permissions'] as List) p.toString(),
        };
        custom.add(
          StaffRole(
            key: key,
            labelEn: label,
            labelAm: (map['labelAm'] as String?)?.trim() ?? label,
            labelOm: (map['labelOm'] as String?)?.trim() ?? label,
            permissions: StaffDashboardModules.withBaseline(perms),
            builtIn: false,
          ),
        );
      }
    }
    final labels = <String, String>{};
    final labelsRaw = json['labelOverrides'];
    if (labelsRaw is Map) {
      for (final e in labelsRaw.entries) {
        final value = e.value?.toString().trim() ?? '';
        if (value.isEmpty) continue;
        labels[e.key.toString()] = value;
      }
    }
    return _SchoolRoleCatalog(
      overrides: overrides,
      labelOverrides: labels,
      customRoles: custom,
      moduleRights: moduleRights,
      lessonPlanReviewerRoleKey:
          (json['lessonPlanReviewerRoleKey'] as String?)?.trim(),
      lessonPlanApproverRoleKey:
          (json['lessonPlanApproverRoleKey'] as String?)?.trim(),
    );
  }
}
