import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/rbac/module_id_aliases.dart';
import 'package:mayabela/services/rbac/module_right.dart';
import 'package:mayabela/services/rbac/school_module_catalog.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';

/// Per-module access rule used by the shared ERP sidebar/router (web and APK).
/// Module ids match the ERP route ids.
class ModuleRule {
  const ModuleRule({
    this.view = const [],
    this.manage = const [],
    this.departmental = true,
    this.adminOnly = false,
    this.open = false,
  });

  /// Holding any of these permissions makes the module visible.
  final List<String> view;

  /// Holding any of these permissions allows mutations inside the module.
  /// The school owner (admin) can always manage.
  final List<String> manage;

  /// Departmental modules are visible (read-only) to holders of
  /// `view_all_departments` (e.g. the Vice President).
  final bool departmental;

  /// Owner-console desks. The school owner always sees them. Full Access and
  /// an explicit owner grant (role map / All edit) can open them too.
  /// [staff_roles] stays behind [AuthService.canConfigureRolePermissions].
  final bool adminOnly;

  /// Visible to everyone who can enter the shell (dashboard, profile, ...).
  final bool open;
}

/// Explicit per-module role allocation (EDUABA dashboard matrix).
///
/// When a module has an allocation, ONLY the listed staff roles see it —
/// permissions and departmental oversight no longer grant visibility. The
/// school owner (admin) and Full Access delegates always bypass allocations.
class ModuleRoleAllocation {
  const ModuleRoleAllocation({required this.visibleTo, this.manageBy});

  /// Canonical staff role keys that see this module on their dashboard.
  final Set<String> visibleTo;

  /// Roles allowed to mutate. Null falls back to permission-based manage;
  /// roles in [visibleTo] but not here get the module read-only.
  final Set<String>? manageBy;
}

/// Single source of truth mapping ERP modules to the RBAC permission catalog.
///
/// `canView` decides whether a module appears in the sidebar / dashboard and
/// whether its route may be opened; `canManage` decides whether the module's
/// mutating actions are enabled (VP-style observers get read-only views).
abstract final class ModuleAccess {
  static const Map<String, ModuleRule> rules = {
    'dashboard': ModuleRule(open: true),
    'profile': ModuleRule(open: true),
    'logout': ModuleRule(open: true),
    'maya_assistant': ModuleRule(open: true),
    'messages': ModuleRule(open: true),
    'product_support': ModuleRule(open: true),

    // Organization — school owner, Full Access, or an owner grant.
    'institution': ModuleRule(adminOnly: true, departmental: false),
    'school': ModuleRule(
      view: [SchoolPermissions.manageSchoolSettings],
      manage: [SchoolPermissions.manageSchoolSettings],
      departmental: false,
    ),
    'campus': ModuleRule(
      view: [SchoolPermissions.manageCampuses],
      manage: [SchoolPermissions.manageCampuses],
    ),
    'cctv': ModuleRule(
      view: [
        SchoolPermissions.manageSchoolSettings,
        SchoolPermissions.manageDigitalOps,
      ],
      manage: [
        SchoolPermissions.manageSchoolSettings,
        SchoolPermissions.manageDigitalOps,
      ],
      departmental: false,
    ),

    // Academics
    'academic': ModuleRule(
      view: [
        SchoolPermissions.manageClasses,
        SchoolPermissions.manageSubjects,
        SchoolPermissions.assignTeachers,
        SchoolPermissions.manageTimetables,
      ],
      manage: [
        SchoolPermissions.manageClasses,
        SchoolPermissions.manageSubjects,
        SchoolPermissions.assignTeachers,
        SchoolPermissions.manageTimetables,
      ],
    ),
    'timetable': ModuleRule(
      view: [SchoolPermissions.manageTimetables],
      manage: [SchoolPermissions.manageTimetables],
    ),
    'examinations': ModuleRule(
      view: [SchoolPermissions.viewAllGrades],
      manage: [SchoolPermissions.approveGrades],
    ),
    'approvals': ModuleRule(
      view: [
        SchoolPermissions.approveGrades,
        SchoolPermissions.manageClasses,
        SchoolPermissions.viewAllGrades,
      ],
      manage: [
        SchoolPermissions.approveGrades,
        SchoolPermissions.manageClasses,
      ],
    ),

    // People
    'students': ModuleRule(
      view: [SchoolPermissions.viewStudents],
      manage: [SchoolPermissions.manageStudents],
    ),
    'admissions': ModuleRule(
      view: [SchoolPermissions.viewStudents],
      manage: [SchoolPermissions.manageStudents],
    ),
    'alumni': ModuleRule(
      view: [SchoolPermissions.viewStudents],
      manage: [SchoolPermissions.manageStudents],
    ),
    'transfers': ModuleRule(
      view: [
        SchoolPermissions.createTransfers,
        SchoolPermissions.approveTransfers,
        SchoolPermissions.promoteStudents,
        SchoolPermissions.viewStudents,
      ],
      manage: [
        SchoolPermissions.createTransfers,
        SchoolPermissions.approveTransfers,
        SchoolPermissions.promoteStudents,
      ],
    ),
    'parents': ModuleRule(
      view: [SchoolPermissions.manageParentLinks],
      manage: [SchoolPermissions.manageParentLinks],
    ),
    // EDUABA Student Affairs: discipline cases + leave requests.
    'student_affairs': ModuleRule(
      view: [SchoolPermissions.viewStudents],
      manage: [SchoolPermissions.manageStudents],
    ),
    // Child-protection files. Allocation (not view_all_school_data) decides
    // who sees this desk — QA and classroom teachers stay out.
    'safeguarding': ModuleRule(view: [], manage: [], departmental: false),
    // Owner ERP accounts (VP, Student Affairs, HR itself, …).
    'teachers': ModuleRule(
      view: [
        SchoolPermissions.viewStaff,
        SchoolPermissions.assignRoles,
        SchoolPermissions.manageStaffAccounts,
      ],
      manage: [
        SchoolPermissions.manageStaffAccounts,
        SchoolPermissions.assignRoles,
      ],
    ),
    // Classroom teachers directory (VP / HR / Section Director).
    'classroom_teachers': ModuleRule(
      view: [SchoolPermissions.viewStaff],
      manage: [
        SchoolPermissions.manageStaffAccounts,
        SchoolPermissions.assignTeachers,
      ],
    ),
    // Human Resource hub: teachers + record-only staff + transport.
    'hr': ModuleRule(
      view: [
        SchoolPermissions.viewStaff,
        SchoolPermissions.viewTransport,
        SchoolPermissions.manageStaffAccounts,
      ],
      manage: [
        SchoolPermissions.manageStaffAccounts,
        SchoolPermissions.manageBuses,
        SchoolPermissions.manageDrivers,
      ],
    ),
    // Operations
    'finance': ModuleRule(
      view: [SchoolPermissions.viewFinanceReports],
      manage: [SchoolPermissions.manageFees, SchoolPermissions.recordPayments],
    ),
    'transport': ModuleRule(
      view: [SchoolPermissions.viewTransport],
      manage: [
        SchoolPermissions.manageBuses,
        SchoolPermissions.manageDrivers,
        SchoolPermissions.assignStudentTransport,
      ],
    ),
    'attendance': ModuleRule(
      view: [SchoolPermissions.viewStudents],
      manage: [SchoolPermissions.manageStudents],
    ),
    'homework': ModuleRule(
      view: [SchoolPermissions.viewAllGrades, SchoolPermissions.viewStudents],
      manage: [SchoolPermissions.viewAllGrades],
    ),

    // Resources
    'library': ModuleRule(
      view: [SchoolPermissions.manageLearningMaterials],
      manage: [SchoolPermissions.manageLearningMaterials],
    ),
    'learning_materials': ModuleRule(
      view: [
        SchoolPermissions.manageLearningMaterials,
        SchoolPermissions.manageMaterialAccess,
      ],
      manage: [
        SchoolPermissions.manageLearningMaterials,
        SchoolPermissions.manageMaterialAccess,
      ],
    ),
    'inventory': ModuleRule(
      view: [SchoolPermissions.viewInventory],
      manage: [
        SchoolPermissions.receiveStock,
        SchoolPermissions.issueStock,
        SchoolPermissions.adjustStock,
        SchoolPermissions.createIssueRequests,
        SchoolPermissions.enterPurchasedItems,
        SchoolPermissions.manageSuppliers,
        SchoolPermissions.createPurchaseRequests,
        SchoolPermissions.approvePurchaseRequests,
        SchoolPermissions.approveIssueRequests,
      ],
    ),

    // Communication
    'announcements': ModuleRule(
      view: [SchoolPermissions.sendAnnouncements],
      manage: [SchoolPermissions.sendAnnouncements],
    ),
    'events': ModuleRule(
      view: [SchoolPermissions.sendAnnouncements],
      manage: [SchoolPermissions.sendAnnouncements],
    ),
    'calendar': ModuleRule(
      view: [
        SchoolPermissions.sendAnnouncements,
        SchoolPermissions.manageTimetables,
      ],
      manage: [SchoolPermissions.sendAnnouncements],
    ),

    // Insights & system
    // EDUABA §2: QA logs findings & improvement plans; GM/DGM/VP/Board read
    // the register via view_all_departments (departmental: true).
    'quality_assurance': ModuleRule(
      view: [SchoolPermissions.manageQaFindings],
      manage: [SchoolPermissions.manageQaFindings],
    ),
    'reports': ModuleRule(
      view: [SchoolPermissions.viewReports],
      departmental: false,
    ),
    'audit_log': ModuleRule(
      view: [SchoolPermissions.viewAuditLog],
      manage: [],
      departmental: false,
    ),
    'support': ModuleRule(open: true),
    'system_health': ModuleRule(
      view: [SchoolPermissions.viewSystemHealth],
      manage: [],
      departmental: false,
    ),
    'go_live': ModuleRule(
      view: [
        SchoolPermissions.viewSystemHealth,
        SchoolPermissions.manageSchoolSettings,
        SchoolPermissions.manageDigitalOps,
      ],
      manage: [
        SchoolPermissions.manageSchoolSettings,
        SchoolPermissions.manageDigitalOps,
      ],
      departmental: false,
    ),
    'digital_ops': ModuleRule(
      view: [SchoolPermissions.manageDigitalOps],
      manage: [SchoolPermissions.manageDigitalOps],
      departmental: false,
    ),
    // School owner configures role → module checkboxes.
    'staff_roles': ModuleRule(adminOnly: true),
    // Personal app settings (language, security, appearance) — shared screen,
    // available to everyone in the shell. School-level settings are gated
    // separately via manage_school_settings inside their own pages.
    'settings': ModuleRule(open: true),
  };

  /// Chrome every staff login keeps even when a role map turns other desks off.
  static const Set<String> forcedChrome = {
    'dashboard',
    'profile',
    'settings',
    'logout',
    'support',
    'messages',
    'product_support',
  };

  /// Default staff chrome when the school has not saved a per-role module map.
  static const Set<String> defaultStaffChrome = {
    ...forcedChrome,
    'maya_assistant',
  };

  /// Every built-in staff role (used for "wire with all roles" modules).
  static const Set<String> _everyStaffRole = {
    StaffRoles.schoolBoard,
    StaffRoles.generalManager,
    StaffRoles.deputyGeneralManager,
    StaffRoles.principal,
    StaffRoles.vicePresident,
    StaffRoles.qualityAssurance,
    StaffRoles.sectionDirector,
    StaffRoles.departmentHead,
    StaffRoles.studentAffairs,
    StaffRoles.registrar,
    StaffRoles.accountant,
    StaffRoles.humanResource,
    StaffRoles.librarian,
    StaffRoles.procurement,
    StaffRoles.storekeeper,
    StaffRoles.transportAdmin,
    StaffRoles.staffs,
    StaffRoles.assistantPrincipal,
    StaffRoles.unitLeader,
    StaffRoles.kgCoordinator,
    StaffRoles.curriculumCoordinator,
    StaffRoles.examOfficer,
    StaffRoles.assistantTeacher,
    StaffRoles.counselor,
    StaffRoles.disciplineOfficer,
    StaffRoles.specialNeeds,
    StaffRoles.nurse,
    StaffRoles.it,
    StaffRoles.laboratory,
    StaffRoles.secretary,
    StaffRoles.receptionist,
    StaffRoles.cashier,
    StaffRoles.dataClerk,
    StaffRoles.sportsCoordinator,
    StaffRoles.security,
    StaffRoles.driver,
    StaffRoles.maintenance,
    StaffRoles.cafeteria,
  };

  /// Executive oversight — read-only on operational modules (not in manageBy).
  static const Set<String> _executiveOversight = {
    StaffRoles.schoolBoard,
    StaffRoles.generalManager,
    StaffRoles.deputyGeneralManager,
    StaffRoles.principal,
  };

  /// EDUABA dashboard allocation — each role's login dashboard shows ONLY the
  /// modules allocated to it here (owner / Full Access see everything).
  ///
  /// 1 AI assistant → everyone (staff chrome). 2 Examinations → VP + Section
  /// Director. 3 Academic management → VP + SD + Department Head. 4 Students → Registrar
  /// (enroll) + SD (assign), VP + Student Affairs read-only. 5 Transfers →
  /// SD requests, VP approves. 6 HR & admin directory → VP + HR.
  /// 7 Classroom teachers → VP + HR + SD. 8 Finance → Finance Manager + VP.
  /// 9 Transport & buses → VP + HR (+ Transport Head, the unit operator).
  /// 10 Attendance → VP + SD, QA read-only. 11 Parent link approvals → VP +
  /// SD + Student Affairs (+ homeroom teachers on their own dashboard).
  /// 12 Inventory → Procurement + VP (+ Store Keeper, the counter side).
  /// 13–14 Library & e-books → VP + SD (+ Librarian); teachers/students/parents
  /// use their own dashboard tiles. 15 Announcements → all roles. 16 Events &
  /// calendar → SD manages; VP + executives read-only. 17 QA findings → QA +
  /// VP. 18 Messages → all roles. 19–20 Settings & profile → everyone (open
  /// chrome). Homework on the ERP is office read-only; teachers still post
  /// from teacher tiles.
  static const Map<String, ModuleRoleAllocation> roleAllocations = {
    'examinations': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.examOfficer,
        StaffRoles.curriculumCoordinator,
        StaffRoles.assistantPrincipal,
        ..._executiveOversight,
      },
      manageBy: {
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.examOfficer,
      },
    ),
    'academic': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.departmentHead,
        StaffRoles.unitLeader,
        StaffRoles.kgCoordinator,
        StaffRoles.curriculumCoordinator,
        StaffRoles.assistantPrincipal,
        ..._executiveOversight,
      },
      manageBy: {
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.departmentHead,
        StaffRoles.unitLeader,
        StaffRoles.kgCoordinator,
      },
    ),
    'timetable': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.departmentHead,
        ..._executiveOversight,
      },
      manageBy: {
        StaffRoles.principal,
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.departmentHead,
      },
    ),
    'approvals': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.departmentHead,
        StaffRoles.unitLeader,
        StaffRoles.assistantPrincipal,
        ..._executiveOversight,
      },
      manageBy: {
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.departmentHead,
      },
    ),
    'students': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.registrar,
        StaffRoles.sectionDirector,
        StaffRoles.vicePresident,
        StaffRoles.studentAffairs,
        StaffRoles.counselor,
        StaffRoles.nurse,
        StaffRoles.disciplineOfficer,
        StaffRoles.specialNeeds,
        StaffRoles.secretary,
        StaffRoles.dataClerk,
        StaffRoles.assistantTeacher,
        StaffRoles.unitLeader,
        StaffRoles.kgCoordinator,
        ..._executiveOversight,
      },
      manageBy: {StaffRoles.registrar, StaffRoles.sectionDirector},
    ),
    'admissions': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.registrar,
        StaffRoles.sectionDirector,
        StaffRoles.vicePresident,
        StaffRoles.studentAffairs,
        StaffRoles.secretary,
        StaffRoles.dataClerk,
        StaffRoles.receptionist,
        ..._executiveOversight,
      },
      manageBy: {
        StaffRoles.registrar,
        StaffRoles.sectionDirector,
        StaffRoles.vicePresident,
      },
    ),
    'alumni': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.registrar,
        StaffRoles.sectionDirector,
        StaffRoles.vicePresident,
        StaffRoles.studentAffairs,
        ..._executiveOversight,
      },
      manageBy: {StaffRoles.registrar},
    ),
    'student_affairs': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.studentAffairs,
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.counselor,
        StaffRoles.disciplineOfficer,
        StaffRoles.specialNeeds,
        StaffRoles.nurse,
        ..._executiveOversight,
      },
      // VP stays a manager of the aliased care / DoSA desks that share this
      // module id. The discipline page itself still gates actions on the
      // Student Affairs staff role, not this allocation.
      manageBy: {StaffRoles.studentAffairs, StaffRoles.vicePresident},
    ),
    'safeguarding': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.studentAffairs,
        StaffRoles.vicePresident,
        StaffRoles.counselor,
        StaffRoles.nurse,
        StaffRoles.disciplineOfficer,
        StaffRoles.specialNeeds,
        ..._executiveOversight,
      },
      manageBy: {
        StaffRoles.studentAffairs,
        StaffRoles.vicePresident,
        StaffRoles.principal,
      },
    ),
    'transfers': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        ..._executiveOversight,
      },
      manageBy: {StaffRoles.vicePresident, StaffRoles.sectionDirector},
    ),
    'hr': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.vicePresident,
        StaffRoles.humanResource,
        ..._executiveOversight,
      },
      manageBy: {StaffRoles.vicePresident, StaffRoles.humanResource},
    ),
    'teachers': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.vicePresident,
        StaffRoles.humanResource,
        ..._executiveOversight,
      },
      manageBy: {StaffRoles.vicePresident, StaffRoles.humanResource},
    ),
    'classroom_teachers': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.vicePresident,
        StaffRoles.humanResource,
        StaffRoles.sectionDirector,
        ..._executiveOversight,
      },
      manageBy: {
        StaffRoles.vicePresident,
        StaffRoles.humanResource,
        StaffRoles.sectionDirector,
      },
    ),
    'finance': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.accountant,
        StaffRoles.vicePresident,
        StaffRoles.cashier,
        ..._executiveOversight,
      },
      manageBy: {StaffRoles.accountant, StaffRoles.vicePresident},
    ),
    'transport': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.vicePresident,
        StaffRoles.humanResource,
        StaffRoles.transportAdmin,
        StaffRoles.driver,
        StaffRoles.security,
        ..._executiveOversight,
      },
      manageBy: {
        StaffRoles.vicePresident,
        StaffRoles.humanResource,
        StaffRoles.transportAdmin,
      },
    ),
    'cctv': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.staffs,
        StaffRoles.it,
        StaffRoles.security,
        StaffRoles.humanResource,
        StaffRoles.vicePresident,
        ..._executiveOversight,
      },
      manageBy: {
        StaffRoles.staffs,
        StaffRoles.it,
        StaffRoles.generalManager,
        StaffRoles.principal,
      },
    ),
    'attendance': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.qualityAssurance,
        StaffRoles.unitLeader,
        StaffRoles.kgCoordinator,
        StaffRoles.assistantPrincipal,
        ..._executiveOversight,
      },
      manageBy: {StaffRoles.vicePresident, StaffRoles.sectionDirector},
    ),
    'homework': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.qualityAssurance,
        StaffRoles.assistantTeacher,
        StaffRoles.unitLeader,
        ..._executiveOversight,
      },
      manageBy: {StaffRoles.vicePresident, StaffRoles.sectionDirector},
    ),
    'parents': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.studentAffairs,
        StaffRoles.counselor,
        StaffRoles.specialNeeds,
        ..._executiveOversight,
      },
      manageBy: {
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.studentAffairs,
      },
    ),
    'inventory': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.procurement,
        StaffRoles.storekeeper,
        StaffRoles.vicePresident,
        StaffRoles.laboratory,
        StaffRoles.maintenance,
        StaffRoles.cafeteria,
        ..._executiveOversight,
      },
      manageBy: {
        StaffRoles.procurement,
        StaffRoles.storekeeper,
        StaffRoles.vicePresident,
      },
    ),
    'library': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.librarian,
        ..._executiveOversight,
      },
      manageBy: {
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.librarian,
      },
    ),
    'learning_materials': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.librarian,
        StaffRoles.assistantTeacher,
        StaffRoles.laboratory,
        StaffRoles.curriculumCoordinator,
        ..._executiveOversight,
      },
      manageBy: {
        StaffRoles.vicePresident,
        StaffRoles.sectionDirector,
        StaffRoles.librarian,
      },
    ),
    'announcements': ModuleRoleAllocation(visibleTo: _everyStaffRole),
    'support': ModuleRoleAllocation(
      visibleTo: _everyStaffRole,
      manageBy: _everyStaffRole,
    ),
    'events': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.sectionDirector,
        StaffRoles.vicePresident,
        StaffRoles.sportsCoordinator,
        StaffRoles.unitLeader,
        ..._executiveOversight,
      },
      manageBy: {StaffRoles.sectionDirector, StaffRoles.sportsCoordinator},
    ),
    'calendar': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.sectionDirector,
        StaffRoles.vicePresident,
        StaffRoles.sportsCoordinator,
        StaffRoles.unitLeader,
        ..._executiveOversight,
      },
      manageBy: {StaffRoles.sectionDirector},
    ),
    'quality_assurance': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.qualityAssurance,
        StaffRoles.vicePresident,
        ..._executiveOversight,
      },
      manageBy: {StaffRoles.qualityAssurance, StaffRoles.vicePresident},
    ),
    // Oversight executives + VP/QA/section directors can open reports
    // (export is read-only). Academic directors use the Section Director role.
    'reports': ModuleRoleAllocation(
      visibleTo: {
        ..._executiveOversight,
        StaffRoles.vicePresident,
        StaffRoles.qualityAssurance,
        StaffRoles.sectionDirector,
      },
      manageBy: <String>{},
    ),
    // QA already holds view_audit_log; VP is leadership oversight.
    'audit_log': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.schoolBoard,
        StaffRoles.generalManager,
        StaffRoles.deputyGeneralManager,
        StaffRoles.qualityAssurance,
        StaffRoles.vicePresident,
      },
      manageBy: <String>{},
    ),
    'system_health': ModuleRoleAllocation(
      visibleTo: {StaffRoles.staffs, StaffRoles.it},
    ),
    'go_live': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.staffs,
        StaffRoles.it,
        StaffRoles.vicePresident,
        StaffRoles.registrar,
        ..._executiveOversight,
      },
      manageBy: {
        StaffRoles.staffs,
        StaffRoles.it,
        StaffRoles.principal,
        StaffRoles.vicePresident,
        StaffRoles.registrar,
        StaffRoles.generalManager,
      },
    ),
    'digital_ops': ModuleRoleAllocation(
      visibleTo: {
        StaffRoles.staffs,
        StaffRoles.it,
        StaffRoles.humanResource,
        StaffRoles.vicePresident,
        ..._executiveOversight,
      },
      manageBy: {StaffRoles.staffs, StaffRoles.it, StaffRoles.principal},
    ),
  };

  static String normalize(String moduleId) => normalizeModuleId(moduleId);

  static ModuleRule? ruleFor(String moduleId) => rules[normalize(moduleId)];

  static bool get _isAdmin =>
      AuthService.currentUser?.roleKey == AuthService.roleAdmin;

  /// Whether the signed-in user may open [moduleId] at all.
  static bool canView(String moduleId) {
    if (!SchoolModuleCatalog.isEnabled(moduleId)) return false;
    if (_isAdmin) return true;
    final raw = moduleId.trim();
    final id = normalize(raw);
    if (id == 'staff_roles' || raw == 'staff_roles') {
      return AuthService.canConfigureRolePermissions;
    }
    final rule = ruleFor(moduleId);
    if (rule == null) return false;
    if (rule.adminOnly) return _canOpenOwnerDesk(raw, id, manage: false);

    // Administration staff: only modules granted by their staff role(s),
    // plus minimal chrome (home / profile / settings / logout / Maya /
    // Messages — allocated to every role).
    if (AuthService.isAdministrationStaff) {
      if (forcedChrome.contains(id) || forcedChrome.contains(raw)) return true;
      final myRoles = _currentStaffRoleKeys();
      if (!myRoles.contains(StaffRoles.fullAccess)) {
        final configured = _combinedConfiguredRight(raw, id, myRoles);
        if (configured != null) return configured.canView;
        if (defaultStaffChrome.contains(id) ||
            defaultStaffChrome.contains(raw)) {
          return true;
        }
        // EDUABA dashboard matrix: allocated modules show only for their roles.
        final allocation = roleAllocations[id];
        if (allocation != null) {
          return _heldRolesMatch(myRoles, allocation.visibleTo);
        }
      }
      if (rule.open) return false;
      if (AuthService.hasAnyPermission(rule.view) ||
          AuthService.hasAnyPermission(rule.manage)) {
        return true;
      }
      return rule.departmental &&
          AuthService.hasPermission(SchoolPermissions.viewAllDepartments);
    }

    if (rule.open) return true;
    if (AuthService.hasAnyPermission(rule.view) ||
        AuthService.hasAnyPermission(rule.manage)) {
      return true;
    }
    return rule.departmental &&
        AuthService.hasPermission(SchoolPermissions.viewAllDepartments);
  }

  /// Whether the signed-in user may perform mutations inside [moduleId].
  static bool canManage(String moduleId) {
    if (!SchoolModuleCatalog.isEnabled(moduleId)) return false;
    if (_isAdmin) return true;
    final raw = moduleId.trim();
    final id = normalize(raw);
    if (id == 'staff_roles' || raw == 'staff_roles') {
      return AuthService.canConfigureRolePermissions;
    }
    final rule = ruleFor(moduleId);
    if (rule == null) return false;
    if (rule.adminOnly) return _canOpenOwnerDesk(raw, id, manage: true);
    if (AuthService.isAdministrationStaff &&
        (forcedChrome.contains(id) || forcedChrome.contains(raw))) {
      if (id == 'profile' ||
          id == 'settings' ||
          id == 'logout' ||
          id == 'support' ||
          id == 'messages' ||
          raw == 'support' ||
          raw == 'messages') {
        return true;
      }
      if (id == 'dashboard') return false;
    }
    if (AuthService.isAdministrationStaff) {
      final myRoles = _currentStaffRoleKeys();
      if (!myRoles.contains(StaffRoles.fullAccess)) {
        final configured = _combinedConfiguredRight(raw, id, myRoles);
        if (configured != null) return configured.canManage;
        final allocation = roleAllocations[id];
        if (allocation != null) {
          if (!_heldRolesMatch(myRoles, allocation.visibleTo)) return false;
          final managers = allocation.manageBy;
          if (managers != null) {
            if (!_heldRolesMatch(myRoles, managers)) return false;
            // Allocation-only desks (empty manage list) stay role-gated.
            // Otherwise JWT must hold a matching write permission so RLS
            // and the sidebar agree.
            if (rule.manage.isEmpty) return true;
            return AuthService.hasAnyPermission(rule.manage);
          }
          return AuthService.hasAnyPermission(rule.manage);
        }
      }
    }
    if (rule.open) return true;
    return AuthService.hasAnyPermission(rule.manage);
  }

  /// EDUABA default right for [roleKey] on [moduleId] (before owner overrides).
  static ModuleRight matrixRightForRole(
    String roleKey,
    String moduleId, {
    Set<String>? permissions,
  }) {
    final role = StaffRoles.canonicalize(roleKey);
    final source = StaffRoles.sourceKeyOf(role) ?? role;
    if (role == StaffRoles.fullAccess || source == StaffRoles.fullAccess) {
      return ModuleRight.edit;
    }

    final raw = moduleId.trim();
    final id = normalize(raw);
    if (defaultStaffChrome.contains(id) || defaultStaffChrome.contains(raw)) {
      return id == 'dashboard' ? ModuleRight.read : ModuleRight.edit;
    }

    final rule = ruleFor(raw);
    if (rule == null || rule.adminOnly) return ModuleRight.none;

    final perms =
        permissions ??
        StaffRoles.lookup(role)?.permissions ??
        StaffRoles.lookup(source)?.permissions ??
        const <String>{};

    final allocation = roleAllocations[id];
    if (allocation != null) {
      if (!allocation.visibleTo.contains(role) &&
          !allocation.visibleTo.contains(source)) {
        return ModuleRight.none;
      }
      final managers = allocation.manageBy;
      if (managers != null) {
        if (!managers.contains(role) && !managers.contains(source)) {
          return ModuleRight.read;
        }
        if (rule.manage.isEmpty) return ModuleRight.edit;
        if (rule.manage.any(perms.contains)) return ModuleRight.edit;
        return ModuleRight.read;
      }
      if (rule.manage.any(perms.contains)) return ModuleRight.edit;
      return ModuleRight.read;
    }

    if (rule.open) return ModuleRight.none;
    if (rule.manage.any(perms.contains)) return ModuleRight.edit;
    if (rule.view.any(perms.contains)) return ModuleRight.read;
    if (rule.departmental &&
        perms.contains(SchoolPermissions.viewAllDepartments)) {
      return ModuleRight.read;
    }
    return ModuleRight.none;
  }

  /// Owner-saved module map for any of [roles], unioned with EDUABA defaults
  /// for roles that have not been customized. Null when nobody has a map yet.
  static ModuleRight? _combinedConfiguredRight(
    String raw,
    String normalized,
    Set<String> roles,
  ) {
    var anyExplicit = false;
    var best = ModuleRight.none;
    for (final role in roles) {
      if (!SchoolRoleCatalogService.instance.hasModuleRights(role)) continue;
      anyExplicit = true;
      final stored =
          SchoolRoleCatalogService.instance.moduleRightFor(role, raw) ??
          SchoolRoleCatalogService.instance.moduleRightFor(role, normalized) ??
          ModuleRight.none;
      if (stored.index > best.index) best = stored;
    }
    if (!anyExplicit) return null;
    for (final role in roles) {
      if (SchoolRoleCatalogService.instance.hasModuleRights(role)) continue;
      final matrix = matrixRightForRole(role, raw);
      if (matrix.index > best.index) best = matrix;
    }
    return best;
  }

  /// True when [heldPermissions] cover every allocated manage desk for [roleKey].
  /// Empty-manage desks (reports) stay allocation-only.
  static bool allocationJwtManageIsCovered(
    String roleKey,
    Set<String> heldPermissions,
  ) {
    final role = StaffRoles.canonicalize(roleKey);
    for (final entry in roleAllocations.entries) {
      final allocation = entry.value;
      final managers = allocation.manageBy;
      if (managers == null || !managers.contains(role)) continue;
      if (!allocation.visibleTo.contains(role)) continue;
      final rule = rules[entry.key];
      if (rule == null || rule.manage.isEmpty) continue;
      if (!rule.manage.any(heldPermissions.contains)) return false;
    }
    return true;
  }

  /// Full Access always includes Institutional Management. An owner grant
  /// (All edit / the institution checkbox) does too. Role Permissions stays
  /// on [AuthService.canConfigureRolePermissions].
  static bool _holdsFullAccess() =>
      StaffRoles.holds(_currentStaffRoleKeys(), StaffRoles.fullAccess);

  static bool _canOpenOwnerDesk(
    String raw,
    String id, {
    required bool manage,
  }) {
    if (_holdsFullAccess()) return true;
    if (!AuthService.isAdministrationStaff) return false;
    final configured = _combinedConfiguredRight(
      raw,
      id,
      _currentStaffRoleKeys(),
    );
    if (configured == null) return false;
    return manage ? configured.canManage : configured.canView;
  }

  /// Signed-in staff roles, canonicalized (legacy keys → current catalog).
  static Set<String> _currentStaffRoleKeys() {
    final roles = AuthService.currentUser?.staffRoles ?? const <String>[];
    return roles.map(StaffRoles.canonicalize).toSet();
  }

  /// Titled copies (`custom_principal_kg`) count as their built-in template
  /// for the EDUABA dashboard matrix, without mixing that template's saved
  /// module map into `_combinedConfiguredRight`.
  static bool _heldRolesMatch(Set<String> held, Set<String> wanted) {
    for (final want in wanted) {
      if (StaffRoles.holds(held, want)) return true;
    }
    return false;
  }

  /// True when the user can see the module but not change anything in it
  /// (drives the read-only banner in the web ERP shell).
  static bool isReadOnly(String moduleId) {
    final rule = ruleFor(moduleId);
    if (rule == null || rule.open) return false;
    return canView(moduleId) && !canManage(moduleId);
  }

  /// Whether the account should land in the web ERP shell on web: any staff
  /// permission at all (admins always do).
  static bool get hasErpAccess =>
      _isAdmin || AuthService.currentPermissions.isNotEmpty;

  /// Human Resource (or owner): create / edit / deactivate staff & teachers.
  static bool get canHireStaff =>
      _isAdmin ||
      AuthService.hasPermission(SchoolPermissions.manageStaffAccounts);

  /// Section Director (or owner): assign / transfer teachers to classes.
  static bool get canAssignTeachers =>
      _isAdmin || AuthService.hasPermission(SchoolPermissions.assignTeachers);

  /// Link a student to a bus (HR, Transport Admin, Section Director, owner).
  static bool get canLinkStudentTransport =>
      _isAdmin ||
      AuthService.hasPermission(SchoolPermissions.assignStudentTransport);
}
