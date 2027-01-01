import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import 'package:mayabela/database/supabase/supabase_bootstrap.dart';
import 'package:mayabela/services/cloud/cloud_sync_flags.dart';
import 'package:mayabela/services/cloud/sync_cursor_store.dart';
import 'package:mayabela/services/persistence/cloud_outbox_service.dart';
import 'package:mayabela/models/announcement.dart';
import 'package:mayabela/models/app_notification.dart';
import 'package:mayabela/models/class_timetable.dart';
import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/models/cloud/app_data_maps.dart';
import 'package:mayabela/models/cloud/conversation_document.dart';
import 'package:mayabela/models/message.dart';
import 'package:mayabela/models/platform_audit_entry.dart';
import 'package:mayabela/models/grade_workflow.dart';
import 'package:mayabela/models/inventory_models.dart';
import 'package:mayabela/models/procurement_models.dart';
import 'package:mayabela/models/bus_record.dart';
import 'package:mayabela/models/discipline_case.dart';
import 'package:mayabela/models/leave_request.dart';
import 'package:mayabela/models/admission_application.dart';
import 'package:mayabela/models/exam_models.dart';
import 'package:mayabela/models/lesson_plan_models.dart';
import 'package:mayabela/models/curriculum_models.dart';
import 'package:mayabela/models/student_support_models.dart';
import 'package:mayabela/models/dosa_models.dart';
import 'package:mayabela/models/qa_monitor_models.dart';
import 'package:mayabela/models/golive_models.dart';
import 'package:mayabela/models/digital_ops_models.dart';
import 'package:mayabela/models/qa_finding.dart';
import 'package:mayabela/models/institution_models.dart';
import 'package:mayabela/models/school_audit_entry.dart';
import 'package:mayabela/models/teacher_features.dart';
import 'package:mayabela/models/transport_passenger.dart';
import 'package:mayabela/services/bus_live_location_service.dart';
import 'package:mayabela/services/demo_content.dart';
import 'package:mayabela/services/notification_audience.dart';
import 'package:mayabela/services/notification_service.dart';
import 'package:mayabela/services/transport_service.dart';
import 'package:mayabela/utils/short_registry_id.dart';
import 'package:mayabela/utils/student_id_utils.dart';
import 'package:mayabela/services/cloud/school_account_ids.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/utils/phone_utils.dart';
import 'package:mayabela/services/school_auth_cloud_service.dart';
import 'package:mayabela/services/cloud_sync_progress_service.dart';
import 'package:mayabela/services/enrollment_service.dart';
import 'package:mayabela/services/inventory_service.dart';
import 'package:mayabela/services/persistence/auth_persistence_service.dart';
import 'package:mayabela/services/persistence/driver_persistence_service.dart';
import 'package:mayabela/services/persistence/employee_persistence_service.dart';
import 'package:mayabela/services/employee_registry_service.dart';
import 'package:mayabela/services/persistence/enrollment_persistence_service.dart';
import 'package:mayabela/services/persistence/grade_persistence_service.dart';
import 'package:mayabela/services/grade_audit_service.dart';
import 'package:mayabela/services/persistence/grade_audit_persistence_service.dart';
import 'package:mayabela/services/persistence/homework_persistence_service.dart';
import 'package:mayabela/services/persistence/inventory_persistence_service.dart';
import 'package:mayabela/services/persistence/procurement_persistence_service.dart';
import 'package:mayabela/services/persistence/transfer_persistence_service.dart';
import 'package:mayabela/services/persistence/discipline_persistence_service.dart';
import 'package:mayabela/services/persistence/leave_request_persistence_service.dart';
import 'package:mayabela/services/persistence/admission_persistence_service.dart';
import 'package:mayabela/services/persistence/qa_findings_persistence_service.dart';
import 'package:mayabela/services/persistence/institution_persistence_service.dart';
import 'package:mayabela/services/persistence/bus_persistence_service.dart';
import 'package:mayabela/services/persistence/school_audit_persistence_service.dart';
import 'package:mayabela/services/procurement_service.dart';
import 'package:mayabela/services/discipline_service.dart';
import 'package:mayabela/services/leave_request_service.dart';
import 'package:mayabela/services/admission_service.dart';
import 'package:mayabela/services/exam_service.dart';
import 'package:mayabela/services/persistence/exam_persistence_service.dart';
import 'package:mayabela/services/lesson_plan_service.dart';
import 'package:mayabela/services/persistence/lesson_plan_persistence_service.dart';
import 'package:mayabela/services/curriculum_service.dart';
import 'package:mayabela/services/persistence/curriculum_persistence_service.dart';
import 'package:mayabela/services/student_support_service.dart';
import 'package:mayabela/services/persistence/student_support_persistence_service.dart';
import 'package:mayabela/services/dosa_service.dart';
import 'package:mayabela/services/persistence/dosa_persistence_service.dart';
import 'package:mayabela/services/persistence/qa_monitor_persistence_service.dart';
import 'package:mayabela/services/persistence/golive_persistence_service.dart';
import 'package:mayabela/services/persistence/digital_ops_persistence_service.dart';
import 'package:mayabela/services/persistence/payroll_persistence_service.dart';
import 'package:mayabela/services/qa_monitor_service.dart';
import 'package:mayabela/services/golive_service.dart';
import 'package:mayabela/services/digital_ops_service.dart';
import 'package:mayabela/services/payroll_service.dart';
import 'package:mayabela/models/payroll_models.dart';
import 'package:mayabela/services/qa_findings_service.dart';
import 'package:mayabela/services/institution_service.dart';
import 'package:mayabela/services/transfer_workflow_service.dart';
import 'package:mayabela/services/bus_registry_service.dart';
import 'package:mayabela/services/school_audit_log_service.dart';
import 'package:mayabela/services/material_purchase_service.dart';
import 'package:mayabela/models/transfer_models.dart';
import 'package:mayabela/models/material_purchase_models.dart';
import 'package:mayabela/services/persistence/learning_materials_persistence_service.dart';
import 'package:mayabela/services/persistence/material_purchase_persistence_service.dart';
import 'package:mayabela/services/persistence/daily_activity_persistence_service.dart';
import 'package:mayabela/services/persistence/message_persistence_service.dart';
import 'package:mayabela/services/persistence/platform_audit_persistence_service.dart';
import 'package:mayabela/services/persistence/school_content_persistence_service.dart';
import 'package:mayabela/services/persistence/school_registry_persistence_service.dart';
import 'package:mayabela/services/persistence/student_persistence_service.dart';
import 'package:mayabela/services/persistence/teacher_persistence_service.dart';
import 'package:mayabela/services/persistence/timetable_persistence_service.dart';
import 'package:mayabela/services/cloud/app_collections.dart';
import 'package:mayabela/services/cloud/document_store.dart';
import 'package:mayabela/services/cloud/user_cloud_preferences.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/school_content_sync_service.dart';
import 'package:mayabela/services/staff_registry_notifier.dart';
import 'package:mayabela/services/platform_audit_log_service.dart';
import 'package:mayabela/services/profile_photo_codec.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/services/driver_photo_service.dart';
import 'package:mayabela/services/driver_registry_service.dart';
import 'package:mayabela/services/student_photo_service.dart';
import 'package:mayabela/services/gallery_media_service.dart';
import 'package:mayabela/services/teacher_photo_service.dart';
import 'package:mayabela/services/campus_room_service.dart';
import 'package:mayabela/services/cctv/cctv_catalog_service.dart';
import 'package:mayabela/services/library_rental_service.dart';
import 'package:mayabela/services/material_access_service.dart';
import 'package:mayabela/services/student_password_reset_store.dart';
import 'package:mayabela/models/student_portal.dart';
import 'package:mayabela/services/timetable_service.dart';
import 'package:mayabela/utils/startup_profiler.dart';

/// Whether a queued mutation should hit PostgREST on this flush.
enum OutboxWriteDecision { post, hold, drop }

/// Syncs app data between local services and Firestore.
class CloudAppStore {
  CloudAppStore._();
  static final instance = CloudAppStore._();

  static Future<void>? _pullChain;

  final DocumentStore _crud = DocumentStore();

  bool get available =>
      CloudSyncFlags.enabled && SupabaseBootstrap.isInitialized;

  Future<T> _serializedPull<T>(Future<T> Function() action) {
    final generation = AuthService.sessionGeneration;
    final previous = (_pullChain ?? Future<void>.value()).catchError(
      (_) => null,
    );
    late final Future<T> run;
    run = previous
        .then((_) {
          if (!AuthService.isLiveGeneration(generation)) {
            return Future<T>.error(
              StateError('Skipped cloud pull for ended session'),
            );
          }
          return action();
        })
        .whenComplete(() {
          if (identical(_pullChain, run)) {
            _pullChain = null;
          }
        });
    _pullChain = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<void> _prepareCloudRead() async {
    if (!available) return;
    if (AuthService.currentUser == null) {
      throw StateError('School cloud sign-in required. Sign in again to sync.');
    }
    final generation = AuthService.sessionGeneration;
    final authed = await SupabaseBootstrap.ensureReadyForFirestore();
    if (!AuthService.isLiveGeneration(generation)) {
      throw StateError('Skipped cloud read for ended session');
    }
    if (!authed) {
      throw StateError(
        SupabaseBootstrap.lastAuthError ??
            'School cloud sign-in required. Sign in again to sync.',
      );
    }
  }

  Future<List<Map<String, dynamic>>> _schoolRead(
    String collection, {
    String? whereInField,
    List<String>? whereInValues,
    String? arrayContainsAnyField,
    List<String>? arrayContainsAnyValues,
    Map<String, Object?> equals = const {},
    DateTime? updatedSince,
  }) async {
    try {
      return await _crud.readBySchool(
        collection,
        schoolId: AuthService.activeSchoolId,
        whereInField: whereInField,
        whereInValues: whereInValues,
        arrayContainsAnyField: arrayContainsAnyField,
        arrayContainsAnyValues: arrayContainsAnyValues,
        equals: equals,
        updatedSince: updatedSince,
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint('[CloudAppStore] read $collection failed: $e');
      }
      return const [];
    }
  }

  /// EDUABA CloudSyncEngine — flush write-behind outbox each tick.
  Future<void> flushOutboxForSyncEngine() async {
    if (!available) return;
    await uploadLocalLeftoversToCloud();
  }

  /// EDUABA CloudSyncEngine — cheap delta probe, then collection-scoped apply.
  ///
  /// First boot (no cursor): full role download once.
  /// Later ticks: probe collections with `updated_at > cursor` and re-pull
  /// only the collections that have new rows. A GPS ping no longer downloads
  /// the whole school.
  Future<bool> pullRoleDeltaForSyncEngine({
    required List<String> collections,
  }) async {
    if (!available) return false;
    await _prepareCloudRead();
    final cursors = SyncCursorStore.instance;
    await cursors.ensureLoaded();

    if (cursors.cursorFor(SyncCursorStore.bootCursorKey) == null) {
      await _pullCurrentRolePack();
      await cursors.markRoleBoot(collections);
      return true;
    }

    final changed = <String>[];
    for (final collection in collections) {
      final raw = cursors.cursorFor(collection);
      final since = raw == null ? null : DateTime.tryParse(raw);
      final rows = await _schoolRead(collection, updatedSince: since);
      if (rows.isEmpty) continue;
      changed.add(collection);
    }

    if (changed.isEmpty) return false;

    await pullMappedCollections(changed);
    final now = DateTime.now().toUtc();
    for (final collection in changed) {
      await cursors.setCursor(collection, now);
    }
    return true;
  }

  /// Apply only the named collections (realtime / targeted refresh).
  Future<void> pullMappedCollections(Iterable<String> collections) {
    return _serializedPull(() async {
      if (!available) return;
      await _prepareCloudRead();
      await _applyMappedCollections(collections);
    });
  }

  Future<void> _applyMappedCollections(Iterable<String> collections) async {
    final seen = <String>{};
    for (final collection in collections) {
      final key = _pullGroupKey(collection);
      if (key == null || !seen.add(key)) continue;
      await _runPullGroup(key);
    }
  }

  @visibleForTesting
  String? pullGroupKeyForTest(String collection) => _pullGroupKey(collection);

  @visibleForTesting
  bool classReadsAreSchoolWideForTest() => !AuthService.usesScopedCloudReads;

  @visibleForTesting
  bool studentIdReadsAreSchoolWideForTest() {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleParent || role == AuthService.roleStudent) {
      return false;
    }
    if (role == AuthService.roleTeacher) {
      return !AuthService.usesScopedCloudReads;
    }
    return true;
  }

  /// Classroom teachers may only upsert class-scoped docs. Dumping demo seed
  /// for other classes used to fail the whole batch under RLS.
  @visibleForTesting
  static List<T> teacherWritableByClass<T>({
    required List<T> items,
    required String Function(T item) classNameOf,
    String? roleKey,
    bool mayWriteAllSchool = false,
    List<String> assignedClasses = const [],
  }) {
    if (roleKey != AuthService.roleTeacher || mayWriteAllSchool) {
      return items;
    }
    final classes = assignedClasses
        .map((c) => c.trim())
        .where((c) => c.isNotEmpty)
        .toList();
    // No assigned class means the SQL class check is false. Returning every
    // local row here is the batch `write_denied` storm.
    if (classes.isEmpty) return [];
    return items
        .where(
          (item) => classes.any(
            (assigned) => StudentRegistryService.classNamesMatch(
              assigned,
              classNameOf(item),
            ),
          ),
        )
        .toList();
  }

  List<T> _teacherWritableByClass<T>(
    List<T> items,
    String Function(T item) classNameOf,
  ) {
    return teacherWritableByClass(
      items: items,
      classNameOf: classNameOf,
      roleKey: AuthService.currentUser?.roleKey,
      mayWriteAllSchool: AuthService.mayReadAllSchoolData,
      assignedClasses: [
        ...AuthService.accessClassNamesForSync(),
        ...AuthService.cloudAssignedClassNames,
      ],
    );
  }

  @visibleForTesting
  static String gradeDocIdForTest(Map<String, dynamic> map) =>
      _gradeDocIdFromMap(map);

  @visibleForTesting
  Map<String, dynamic> homeworkCloudMapForTest(HomeworkItem item) =>
      _homeworkCloudMap(item);

  String? _pullGroupKey(String collection) {
    switch (collection) {
      case AppCollections.conversations:
        return 'conversations';
      case AppCollections.appNotifications:
        return 'notifications';
      case AppCollections.attendanceSessions:
        return 'attendance';
      case AppCollections.gradeReports:
        return 'grades';
      case AppCollections.busLivePositions:
        return 'bus_gps';
      case AppCollections.transportPassengerStatus:
        return 'passenger_status';
      case AppCollections.transportScans:
        return 'transport_scans';
      case AppCollections.parentLinkRequests:
        return 'parent_links';
      case AppCollections.studentRegistry:
        return 'students';
      case AppCollections.teacherRegistry:
        return 'teachers';
      case AppCollections.driverRegistry:
        return 'drivers';
      case AppCollections.employeeRegistry:
        return 'employees';
      case AppCollections.studentMedical:
        return 'medical';
      case AppCollections.schoolRegistry:
        return 'school_registry';
      case AppCollections.gradeAuditLog:
        return 'grade_audit';
      case AppCollections.homework:
        return 'homework';
      case AppCollections.dailyActivities:
        return 'daily_activities';
      case AppCollections.announcements:
        return 'announcements';
      case AppCollections.learningMaterials:
        return 'learning_materials';
      case AppCollections.calendarEvents:
        return 'calendar';
      case AppCollections.galleryPosts:
        return 'gallery';
      case AppCollections.qrScans:
        return 'qr_scans';
      case AppCollections.classTimetables:
        return 'timetables';
      case AppCollections.fees:
        return 'fees';
      case AppCollections.buses:
        return 'buses';
      case AppCollections.disciplineCases:
        return 'discipline';
      case AppCollections.leaveRequests:
        return 'leave';
      case AppCollections.qaFindings:
        return 'qa_findings';
      case AppCollections.institutionRecords:
        return 'institution';
      case AppCollections.admissionApplications:
        return 'admissions';
      case AppCollections.examQuestions:
      case AppCollections.examPapers:
      case AppCollections.examAttempts:
        return 'exam_bank';
      case AppCollections.lessonPlans:
        return 'lesson_plans';
      case AppCollections.curriculumUnits:
      case AppCollections.curriculumFeedback:
      case AppCollections.lessonPlanReviews:
      case AppCollections.teacherEvaluations:
      case AppCollections.academicMeetings:
        return 'curriculum';
      case AppCollections.healthRecords:
      case AppCollections.counselingRecords:
      case AppCollections.iepPlans:
      case AppCollections.collegeGuidance:
      case AppCollections.supportRequests:
      case AppCollections.safeguardingCases:
      case AppCollections.studentDocuments:
      case AppCollections.medicationStock:
      case AppCollections.selObservations:
        return 'student_support';
      case AppCollections.extracurricularClubs:
      case AppCollections.clubMemberships:
      case AppCollections.scholarships:
      case AppCollections.grievances:
      case AppCollections.internships:
      case AppCollections.dosaMeetings:
      case AppCollections.leadershipTasks:
        return 'dosa';
      case AppCollections.teachingObservations:
      case AppCollections.academicAudits:
      case AppCollections.qaSurveys:
      case AppCollections.qaSurveyResponses:
      case AppCollections.actionResearch:
        return 'qa_monitor';
      case AppCollections.mfaEnrollments:
      case AppCollections.privacyConsents:
      case AppCollections.dataRightsRequests:
      case AppCollections.schoolBackups:
      case AppCollections.mfaPolicies:
      case AppCollections.goliveSignoffs:
        return 'golive';
      case AppCollections.ictDevices:
      case AppCollections.ictWeeklyReviews:
        return 'digital_ops';
      case AppCollections.payrollProfiles:
      case AppCollections.payrollRuns:
        return 'payroll';
      case AppCollections.inventoryItems:
      case AppCollections.classroomInventory:
      case AppCollections.stockTransactions:
      case AppCollections.studentIssuedItems:
      case AppCollections.assets:
      case AppCollections.suppliers:
      case AppCollections.maintenanceReports:
        return 'inventory';
      case AppCollections.purchaseRequests:
        return 'procurement';
      case AppCollections.materialPurchaseRequests:
        return 'material_purchases';
      case AppCollections.transferRequests:
        return 'transfers';
      case AppCollections.schoolAuditLog:
        return 'school_audit';
      case AppCollections.libraryRentals:
        return 'library_rentals';
      case AppCollections.libraryCopies:
        return 'library_copies';
      case AppCollections.campusRooms:
        return 'campus_rooms';
      case AppCollections.campusCameras:
        return 'campus_cameras';
      case AppCollections.materialAccess:
        return 'material_access';
      case AppCollections.studentPasswordResets:
        return 'student_password_resets';
      case AppCollections.authAccounts:
        return 'auth_accounts';
      case AppCollections.userPreferences:
        return 'user_preferences';
      default:
        return null;
    }
  }

  Future<void> _runPullGroup(String key) async {
    switch (key) {
      case 'conversations':
        await _pullConversations();
      case 'notifications':
        await _pullAppNotifications();
      case 'attendance':
        await _pullAttendanceSessions();
      case 'grades':
        await _pullGradeReports();
      case 'bus_gps':
        await _pullBusLivePositions();
      case 'passenger_status':
        await _pullTransportPassengerStatus();
      case 'transport_scans':
        await _pullTransportScans();
      case 'parent_links':
        await _pullParentLinks();
      case 'students':
        await _pullStudentRegistry();
      case 'teachers':
        await _pullTeacherRegistry();
      case 'drivers':
        await _pullDriverRegistry();
      case 'employees':
        await _pullEmployeeRegistry();
      case 'medical':
        await _pullStudentMedical();
      case 'school_registry':
        await _pullSchoolRegistry();
      case 'grade_audit':
        await _pullGradeAuditLog();
      case 'homework':
        await _pullHomework();
      case 'daily_activities':
        await _pullDailyActivities();
      case 'announcements':
        await _pullAnnouncements();
      case 'learning_materials':
        await _pullLearningMaterials();
      case 'calendar':
        await _pullCalendarEvents();
      case 'gallery':
        await _pullGalleryPosts();
      case 'qr_scans':
        await _pullQrScans();
      case 'timetables':
        await _pullClassTimetables();
      case 'fees':
        await _pullFees();
      case 'buses':
        await _pullBuses();
      case 'discipline':
        await _pullDisciplineCases();
      case 'leave':
        await _pullLeaveRequests();
      case 'qa_findings':
        await _pullQaFindings();
      case 'institution':
        await _pullInstitutionRecords();
      case 'admissions':
        await _pullAdmissionApplications();
      case 'exam_bank':
        await _pullExamBank();
      case 'lesson_plans':
        await _pullLessonPlans();
      case 'curriculum':
        await _pullCurriculumOffice();
      case 'student_support':
        await _pullStudentSupport();
      case 'dosa':
        await _pullDosa();
      case 'qa_monitor':
        await _pullQaMonitor();
      case 'golive':
        await _pullGoLive();
      case 'digital_ops':
        await _pullDigitalOps();
      case 'payroll':
        await _pullPayroll();
      case 'inventory':
        await _pullInventory();
      case 'procurement':
        await _pullProcurement();
      case 'material_purchases':
        await _pullMaterialPurchases();
      case 'transfers':
        await _pullTransferRequests();
      case 'school_audit':
        await _pullSchoolAudit();
      case 'library_rentals':
        await _pullLibraryRentals();
      case 'library_copies':
        await _pullLibraryCopies();
      case 'campus_rooms':
        await _pullCampusRooms();
      case 'campus_cameras':
        await _pullCampusCameras();
      case 'material_access':
        await _pullMaterialAccess();
      case 'student_password_resets':
        await _pullStudentPasswordResets();
      case 'auth_accounts':
        await _pullAuthAccounts();
      case 'user_preferences':
        await _pullUserPreferences();
    }
  }

  Future<void> _pullCurrentRolePack() async {
    final role = AuthService.currentUser?.roleKey;
    switch (role) {
      case AuthService.roleAdmin:
        await pullForAdminSession();
      case AuthService.roleTeacher:
        await pullForTeacherSession();
      case AuthService.roleParent:
        await pullForParentSession();
      case AuthService.roleDriver:
        await pullForDriverSession();
      case AuthService.roleStudent:
        await pullForStudentSession();
      default:
        break;
    }
  }

  List<String> _localStudentIdsForTeacherScope() {
    final classes = AuthService.accessClassNamesForSync();
    if (classes.isEmpty) return const [];
    return StudentRegistryService.instance
        .registrySnapshot()
        .where(
          (s) => classes.any(
            (c) => StudentRegistryService.classNamesMatch(c, s.className),
          ),
        )
        .map((s) => s.studentId)
        .toList();
  }

  List<String> _studentIdQueryValues(List<String> ids) {
    final out = <String>{};
    for (final raw in ids) {
      final id = raw.trim().toUpperCase();
      if (id.isEmpty) continue;
      out.add(id);
      if (id.startsWith('STU-')) {
        final rest = id.substring(4).trim();
        if (rest.isNotEmpty) out.add(rest);
      } else if (RegExp(r'^\d{3,}$').hasMatch(id)) {
        out.add('STU-$id');
      }
    }
    return out.toList();
  }

  /// Parent keeps linked-student scope. Staff/admin always get school-wide
  /// students so integration sync works across roles and browsers.
  Future<List<Map<String, dynamic>>> _scopedStudentRead(String collection) {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleParent || role == AuthService.roleStudent) {
      return _schoolRead(
        collection,
        whereInField: 'studentId',
        whereInValues: _studentIdQueryValues(
          AuthService.activeLinkedStudentIds(),
        ),
      );
    }
    // Admin + teacher/staff: full school directory (clear sync route).
    return _schoolRead(collection);
  }

  /// Parent / student stay linked-id scoped. Classroom teachers stay on
  /// assigned classes. Office desks with [AuthService.mayReadAllSchoolData]
  /// read the whole school (same rule as JWT RLS).
  Future<List<Map<String, dynamic>>> _scopedStudentIdRead(String collection) {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleParent || role == AuthService.roleStudent) {
      // RLS already limits rows to linked students. An exact `studentId`
      // whereIn used to drop daily activities / grades when the JWT id
      // casing differed or the doc only had a `studentIds` array.
      return _schoolRead(collection);
    }
    if (role == AuthService.roleTeacher && AuthService.usesScopedCloudReads) {
      return _schoolRead(
        collection,
        whereInField: 'studentId',
        whereInValues: _localStudentIdsForTeacherScope(),
      );
    }
    return _schoolRead(collection);
  }

  Future<List<Map<String, dynamic>>> _scopedClassRead(String collection) async {
    // RLS already hides other classes. An empty exact `whereIn` used to
    // return [] and hide live attendance/homework on a fresh parent phone.
    final rows = await _schoolRead(collection);
    if (!AuthService.usesScopedCloudReads) return rows;
    final classes = AuthService.accessClassNamesForSync();
    if (classes.isEmpty) return rows;
    return rows.where((doc) {
      final name = '${doc['className'] ?? ''}';
      return classes.any(
        (assigned) => StudentRegistryService.classNamesMatch(assigned, name),
      );
    }).toList();
  }

  void _trackStep(bool track, String message) {
    if (track) CloudSyncProgressService.instance.step(message);
  }

  /// Pull all cloud data into local services (cloud wins on conflict).
  Future<void> pullIntoLocalServices({bool trackProgress = false}) {
    return _serializedPull(() async {
      if (!available) return;
      _trackStep(trackProgress, 'Connecting to cloud…');
      await _prepareCloudRead();
      if (AuthService.usesScopedCloudReads) {
        try {
          await SchoolAuthCloudService.instance.refreshAccessClaims();
        } catch (_) {}
      }

      _trackStep(trackProgress, 'Loading accounts…');
      await Future.wait([_pullAuthAccounts(), _pullParentLinks()]);
      // Students before class-scoped content so parent class names resolve.
      _trackStep(trackProgress, 'Loading students & staff…');
      await _pullTeacherRegistry();
      await Future.wait([
        _pullStudentRegistry(),
        _pullDriverRegistry(),
        _pullEmployeeRegistry(),
        _pullSchoolRegistry(),
      ]);
      await _pullStudentMedical();
      _trackStep(trackProgress, 'Loading grades & homework…');
      await Future.wait([
        _pullGradeReports(),
        _pullHomework(),
        _pullLearningMaterials(),
        _pullLessonPlans(),
        _pullCurriculumOffice(),
        _pullStudentSupport(),
        _pullDosa(),
        _pullQaMonitor(),
        _pullGoLive(),
        _pullDigitalOps(),
        _pullGradeAuditLog(),
        _pullDailyActivities(),
        _pullConversations(),
      ]);
      _trackStep(trackProgress, 'Loading announcements & fees…');
      await Future.wait([
        _pullAnnouncements(),
        _pullAttendanceSessions(),
        _pullFees(),
        _pullCalendarEvents(),
        _pullClassTimetables(),
        _pullGalleryPosts(),
        _pullQrScans(),
        _pullInventory(),
        _pullPlatformAudit(),
      ]);
      _trackStep(trackProgress, 'Loading transport…');
      await pullTransportStateIntoServices();
      _trackStep(trackProgress, 'Finalizing…');
      await AuthService.persistRegistryLoginAccounts(pushCloud: false);
      StaffRegistryNotifier.instance.notifyChanged();
      SchoolContentSyncService.instance.markDataChanged();
    });
  }

  /// Pre-login bootstrap — credentials are verified server-side; no password pull.
  Future<void> pullLoginBootstrapData() async {
    // Intentionally empty: schoolLogin Cloud Function authenticates users.
    // Pulling auth accounts before login is no longer permitted by security rules.
  }

  /// Push local registries to Firestore so other devices can pull them.
  Future<void> pushRegistriesToCloud() async {
    if (!available) return;
    await _prepareCloudRead();

    await pushAllSchools();

    final students = StudentRegistryService.instance.registrySnapshot();
    if (students.isNotEmpty) {
      await _pushSafe(
        () => _crud.writeBatch(
          collection: AppCollections.studentRegistry,
          items: students.map((s) => s.toMap()).toList(),
          docIdFor: (item) => item['studentId'] as String,
        ),
      );
    }

    final teachers = TeacherRegistryService.instance.registrySnapshot();
    if (teachers.isNotEmpty) {
      await _pushSafe(
        () => _crud.writeBatch(
          collection: AppCollections.teacherRegistry,
          items: teachers.map((t) => t.toMap()).toList(),
          docIdFor: (item) => item['teacherId'] as String,
        ),
      );
    }

    final drivers = DriverRegistryService.instance.registrySnapshot();
    if (drivers.isNotEmpty) {
      await _pushSafe(
        () => _crud.writeBatch(
          collection: AppCollections.driverRegistry,
          items: drivers.map((d) => d.toMap()).toList(),
          docIdFor: (item) => item['driverId'] as String,
        ),
      );
    }

    final employees = EmployeeRegistryService.instance.registrySnapshot();
    if (employees.isNotEmpty) {
      await _pushSafe(
        () => _crud.writeBatch(
          collection: AppCollections.employeeRegistry,
          items: employees.map((e) => e.toMap()).toList(),
          docIdFor: (item) => item['employeeId'] as String,
        ),
      );
    }

    await AuthService.persistRegistryLoginAccounts(pushCloud: false);
  }

  /// Upload all local school data to Firestore (for cross-device sync).
  Future<void> pushFullLocalStateToCloud() async {
    if (!available) return;
    await _prepareCloudRead();

    await pushRegistriesToCloud();

    final links = EnrollmentService.instance.allLinksSnapshot();
    if (links.isNotEmpty) {
      await _pushSafe(
        () => _crud.writeBatch(
          collection: AppCollections.parentLinkRequests,
          items: links.map((l) => l.toMap()).toList(),
          docIdFor: (item) => item['id'] as String,
        ),
      );
    }

    await pushAllGradeReports();
    await pushAllHomework();
    await pushAllLearningMaterials();
    await pushAllGradeAuditEntries();
    await pushAllDailyActivities();
    await pushAllConversations();
    await pushAllSchoolContent();
    await pushAllInventory();
    await pushAllProcurement();
    await pushAllTransferRequests();
    await pushAllBuses();
    await pushAllSchoolAudit();
    await pushAllMaterialPurchases();
    await pushAllDisciplineCases();
    await pushAllLeaveRequests();
    await pushAllQaFindings();
    await pushAllInstitutionRecords();
    await pushAllAdmissionApplications();
    await pushAllExamBank();
    await pushAllLessonPlans();
    await pushAllCurriculumOffice();
    await pushAllStudentSupport();
    await pushAllDosa();
    await pushAllQaMonitor();
    await pushAllGoLive();
    await pushAllDigitalOps();
    await pushAllPayroll();
  }

  /// Upload queued document mutations; full snapshot only when still needed.
  Future<void> uploadLocalLeftoversToCloud() async {
    await CloudOutboxService.instance.ensureLoaded();
    if (!available) {
      return;
    }
    if (!CloudOutboxService.instance.hasPending) return;
    if (!await SchoolAuthCloudService.instance.ensureValidSchoolJwt()) {
      if (kDebugMode) {
        debugPrint('[CloudAppStore] upload skipped: no school JWT');
      }
      return;
    }

    try {
      await _prepareCloudRead();
      await _flushQueuedMutations();
      if (CloudOutboxService.instance.hasFullPush) {
        await CloudOutboxService.instance.clearFullPush();
        // A full snapshot writes school_registry and every other collection.
        // Teachers, parents, students, and drivers are rejected by
        // app_doc_deny() (write_denied / 42501). Only the school admin may
        // run it. Their own queued rows were already flushed above.
        if (shouldRunFullLocalPush(AuthService.currentUser?.roleKey)) {
          await pushFullLocalStateToCloud();
        } else if (kDebugMode) {
          debugPrint(
            '[CloudAppStore] skipped full push for '
            '${AuthService.currentUser?.roleKey} — that dump is what raises '
            'write_denied',
          );
        }
      }
    } catch (e) {
      if (shouldEscalateToFullPush(e)) {
        await CloudOutboxService.instance.markFullPushNeeded(
          reason: 'upload failed: $e',
        );
      }
      rethrow;
    }
  }

  static const _registryCollections = {
    AppCollections.studentRegistry,
    AppCollections.teacherRegistry,
    AppCollections.driverRegistry,
    AppCollections.employeeRegistry,
  };

  Future<void> _flushQueuedMutations() async {
    final items = CloudOutboxService.instance.snapshotMutations();
    if (items.isEmpty) return;
    var jwtSchool = SchoolAuthCloudService.accessTokenSchoolId();
    if ((jwtSchool ?? '').trim().isEmpty) {
      await SchoolAuthCloudService.instance.ensureValidSchoolJwt(
        forceRefresh: true,
      );
      jwtSchool = SchoolAuthCloudService.accessTokenSchoolId();
    }
    if ((jwtSchool ?? '').trim().isEmpty) {
      if (kDebugMode) {
        debugPrint('[CloudAppStore] outbox flush skipped: JWT has no school');
      }
      return;
    }
    CloudOutboxService.instance.setFlushing(true);
    try {
      final byRegistry = <String, List<CloudOutboxMutation>>{};
      for (final m in items) {
        final decision = outboxWriteDecision(
          jwtSchoolId: jwtSchool,
          mutationSchoolId: m.resolvedSchoolId,
        );
        if (decision == OutboxWriteDecision.hold) {
          continue;
        }
        if (decision == OutboxWriteDecision.drop) {
          await CloudOutboxService.instance.ack(m.collection, m.docId);
          if (kDebugMode) {
            debugPrint(
              '[CloudAppStore] outbox dropped ${m.collection}/${m.docId} '
              '(school ${m.resolvedSchoolId} ≠ JWT $jwtSchool)',
            );
          }
          continue;
        }
        if (m.op == 'delete') {
          try {
            await _crud.deleteDoc(collection: m.collection, docId: m.docId);
            await CloudOutboxService.instance.ack(m.collection, m.docId);
          } catch (e) {
            if (DocumentStore.isRlsForbidden(e) ||
                DocumentStore.isStaleWrite(e)) {
              await CloudOutboxService.instance.ack(m.collection, m.docId);
              continue;
            }
            if (kDebugMode) {
              debugPrint('[CloudAppStore] outbox delete failed ${m.docId}: $e');
            }
          }
          continue;
        }
        if (_registryCollections.contains(m.collection) && m.data != null) {
          byRegistry.putIfAbsent(m.collection, () => []).add(m);
          continue;
        }
        if (m.data == null) {
          await CloudOutboxService.instance.ack(m.collection, m.docId);
          continue;
        }
        try {
          await _crud.createOrUpdate(
            collection: m.collection,
            docId: m.docId,
            data: m.data!,
          );
          await CloudOutboxService.instance.ack(m.collection, m.docId);
        } catch (e) {
          if (DocumentStore.isStaleWrite(e) ||
              DocumentStore.isRlsForbidden(e)) {
            // Cloud already has a newer row, or RLS will never accept this
            // token/school pair. Retrying every 5s is the 403 storm.
            await CloudOutboxService.instance.ack(m.collection, m.docId);
            continue;
          }
          if (kDebugMode) {
            debugPrint('[CloudAppStore] outbox upsert failed ${m.docId}: $e');
          }
        }
      }

      final schoolId = AuthService.activeSchoolId?.trim().toUpperCase() ?? '';
      for (final entry in byRegistry.entries) {
        if (schoolId.isEmpty) break;
        final records = entry.value
            .map((m) => m.data)
            .whereType<Map<String, dynamic>>()
            .toList();
        if (records.isEmpty) continue;
        final r = await SchoolAuthCloudService.instance.upsertRegistryBatch(
          collection: entry.key,
          schoolId: schoolId,
          records: records,
        );
        if (r.ok) {
          for (final m in entry.value) {
            await CloudOutboxService.instance.ack(m.collection, m.docId);
          }
        } else if (isPermanentAuthDenial(
              errorCode: r.errorCode,
              errorMessage: r.errorMessage,
            ) &&
            (SchoolAuthCloudService.accessTokenSchoolId() ?? '')
                .trim()
                .isNotEmpty) {
          // The edge function will keep returning 403. Ack so the 5-second
          // sync does not POST the same registry batch again.
          for (final m in entry.value) {
            await CloudOutboxService.instance.ack(m.collection, m.docId);
          }
          if (kDebugMode) {
            debugPrint(
              '[CloudAppStore] outbox registry ${entry.key} dropped: '
              '${r.errorMessage ?? r.errorCode}',
            );
          }
        } else if (kDebugMode) {
          debugPrint(
            '[CloudAppStore] outbox registry ${entry.key}: '
            '${r.errorMessage ?? r.errorCode}',
          );
        }
      }
    } finally {
      CloudOutboxService.instance.setFlushing(false);
    }
  }

  /// Upsert all students/teachers for the active school via service-role edge.
  Future<void> publishActiveSchoolDirectories() async {
    final schoolId = AuthService.activeSchoolId?.trim().toUpperCase();
    if (schoolId == null || schoolId.isEmpty || !available) return;

    final canStudents = _mayUploadDirectory(SchoolPermissions.manageStudents);
    final canStaff = _mayUploadDirectory(SchoolPermissions.manageStaffAccounts);
    if (!canStudents && !canStaff) return;

    final students = StudentRegistryService.instance
        .studentsForSchool(schoolId)
        .map((s) => s.toMap())
        .toList();
    if (canStudents && students.isNotEmpty) {
      final r = await SchoolAuthCloudService.instance.upsertRegistryBatch(
        collection: AppCollections.studentRegistry,
        schoolId: schoolId,
        records: students,
      );
      if (!r.ok) {
        await _retryDirectoryLater(
          collection: AppCollections.studentRegistry,
          schoolId: schoolId,
          records: students,
          idKey: 'studentId',
          errorCode: r.errorCode,
          errorMessage: r.errorMessage,
        );
        return;
      }
      if (kDebugMode) {
        debugPrint(
          '[CloudAppStore] uploaded ${students.length} students → cloud',
        );
      }
    }

    final teachers = TeacherRegistryService.instance
        .teachersForSchool(schoolId)
        .map(
          (t) =>
              Map<String, dynamic>.from(t.toMap())..remove('initialPassword'),
        )
        .toList();
    if (canStaff && teachers.isNotEmpty) {
      final r = await SchoolAuthCloudService.instance.upsertRegistryBatch(
        collection: AppCollections.teacherRegistry,
        schoolId: schoolId,
        records: teachers,
      );
      if (!r.ok) {
        await _retryDirectoryLater(
          collection: AppCollections.teacherRegistry,
          schoolId: schoolId,
          records: teachers,
          idKey: 'teacherId',
          errorCode: r.errorCode,
          errorMessage: r.errorMessage,
        );
        return;
      }
      if (kDebugMode) {
        debugPrint(
          '[CloudAppStore] uploaded ${teachers.length} teachers → cloud',
        );
      }
    }

    final employees = EmployeeRegistryService.instance
        .employeesForSchool(schoolId, includeInactive: true)
        .map((e) => e.toMap())
        .toList();
    if (canStaff && employees.isNotEmpty) {
      final r = await SchoolAuthCloudService.instance.upsertRegistryBatch(
        collection: AppCollections.employeeRegistry,
        schoolId: schoolId,
        records: employees,
      );
      if (!r.ok) {
        await _retryDirectoryLater(
          collection: AppCollections.employeeRegistry,
          schoolId: schoolId,
          records: employees,
          idKey: 'employeeId',
          errorCode: r.errorCode,
          errorMessage: r.errorMessage,
        );
        return;
      }
      if (kDebugMode) {
        debugPrint(
          '[CloudAppStore] uploaded ${employees.length} other staff → cloud',
        );
      }
    }
  }

  /// Push only local students/teachers that are not yet in the cloud for this school.
  Future<void> _pushMissingLocalRegistriesToCloud() async {
    final schoolId = AuthService.activeSchoolId?.trim().toUpperCase();
    if (schoolId == null || schoolId.isEmpty) return;

    final cloudStudents = await _schoolRead(AppCollections.studentRegistry);
    final cloudStudentIds = cloudStudents
        .map(
          (m) => '${m['studentId'] ?? m['_docId'] ?? ''}'.trim().toUpperCase(),
        )
        .where((id) => id.isNotEmpty)
        .toSet();
    for (final student in StudentRegistryService.instance.studentsForSchool(
      schoolId,
    )) {
      if (cloudStudentIds.contains(student.studentId.toUpperCase())) continue;
      await pushStudentRegistryRecord(student);
    }

    final cloudTeachers = await _schoolRead(AppCollections.teacherRegistry);
    final cloudTeacherIds = cloudTeachers
        .map(
          (m) => '${m['teacherId'] ?? m['_docId'] ?? ''}'.trim().toUpperCase(),
        )
        .where((id) => id.isNotEmpty)
        .toSet();
    for (final teacher in TeacherRegistryService.instance.teachersForSchool(
      schoolId,
    )) {
      if (cloudTeacherIds.contains(teacher.teacherId.toUpperCase())) continue;
      await pushTeacherRegistryRecord(teacher);
    }

    final cloudEmployees = await _schoolRead(AppCollections.employeeRegistry);
    final cloudEmployeeIds = cloudEmployees
        .map(
          (m) =>
              '${m['employeeId'] ?? m['_docId'] ?? ''}'.trim().toUpperCase(),
        )
        .where((id) => id.isNotEmpty)
        .toSet();
    for (final employee
        in EmployeeRegistryService.instance.employeesForSchool(
          schoolId,
          includeInactive: true,
        )) {
      if (cloudEmployeeIds.contains(employee.employeeId.toUpperCase())) {
        continue;
      }
      await pushEmployeeRegistryRecord(employee);
    }
  }

  /// Upload queued offline writes, then clear the outbox on success.
  Future<void> flushOutboxToCloud() => uploadLocalLeftoversToCloud();

  Future<void> pullIntoLocalServicesWithTimeout([
    Duration timeout = const Duration(seconds: 20),
    bool trackProgress = false,
  ]) async {
    if (!available) return;
    try {
      await StartupProfiler.track(
        'firestore.pullIntoLocalServices',
        () => pullIntoLocalServices(
          trackProgress: trackProgress,
        ).timeout(timeout),
      );
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          '[CloudAppStore] pullIntoLocalServices timed out/failed: $e',
        );
      }
      if (trackProgress) {
        CloudSyncProgressService.instance.fail(
          'Could not load all school data',
        );
      }
    }
  }

  /// Pull enrollment, student registry, and school content for a parent session.
  Future<void> pullForParentSession() {
    return _serializedPull(() async {
      if (!available) return;
      await _prepareCloudRead();
      try {
        await SchoolAuthCloudService.instance.refreshAccessClaims();
      } catch (_) {}
      await _pullParentLinks();
      await _pullStudentRegistry();
      await _pullAuthAccounts();
      await _pullDriverRegistry();
      await _pullTeacherRegistry();
      await Future.wait([
        _pullDailyActivities(),
        _pullHomework(),
        _pullLearningMaterials(),
        _pullGradeReports(),
        _pullSchoolRegistry(),
        _pullGradeAuditLog(),
        _pullAnnouncements(),
        _pullCalendarEvents(),
        _pullClassTimetables(),
        _pullAttendanceSessions(),
        _pullFees(),
        _pullGalleryPosts(),
        _pullMaterialPurchases(),
        _pullDisciplineCases(),
        _pullLeaveRequests(),
        _pullConversations(),
        _pullAppNotifications(),
        _pullUserPreferences(),
        _pullCurriculumOffice(),
        _pullLessonPlans(),
        _pullStudentSupport(),
        _pullDosa(),
        _pullQaMonitor(),
        _pullGoLive(),
        _pullLibraryRentals(),
        _pullMaterialAccess(),
      ]);
      await pullTransportStateIntoServices();
    });
  }

  /// Teacher: students, approvals, and content they create or parents see.
  Future<void> pullForTeacherSession() {
    return _serializedPull(() async {
      if (!available) return;
      await _prepareCloudRead();
      if (AuthService.usesScopedCloudReads) {
        try {
          await SchoolAuthCloudService.instance.refreshAccessClaims();
        } catch (_) {}
      }
      // Teachers first so class assignments exist before any class-scoped reads.
      await _pullTeacherRegistry();
      await Future.wait([
        _pullStudentRegistry(),
        _pullParentLinks(),
        _pullDriverRegistry(),
        _pullEmployeeRegistry(),
      ]);
      await Future.wait([
        _pullGradeReports(),
        _pullHomework(),
        _pullLearningMaterials(),
        _pullSchoolRegistry(),
        _pullGradeAuditLog(),
        _pullDailyActivities(),
        _pullAnnouncements(),
        _pullCalendarEvents(),
        _pullClassTimetables(),
        _pullAttendanceSessions(),
        _pullFees(),
        _pullGalleryPosts(),
        _pullMaterialPurchases(),
        _pullDisciplineCases(),
        _pullLeaveRequests(),
        _pullQaFindings(),
        _pullInstitutionRecords(),
        _pullLibraryRentals(),
        _pullLibraryCopies(),
        _pullCampusRooms(),
        _pullCampusCameras(),
        _pullMaterialAccess(),
        _pullStudentPasswordResets(),
        _pullAdmissionApplications(),
        _pullExamBank(),
        _pullLessonPlans(),
        _pullCurriculumOffice(),
        _pullStudentSupport(),
        _pullDosa(),
        _pullQaMonitor(),
        _pullGoLive(),
        _pullDigitalOps(),
        _pullInventory(),
        _pullProcurement(),
        _pullPayroll(),
        _pullQrScans(),
        _pullConversations(),
        _pullAppNotifications(),
        _pullUserPreferences(),
      ]);
      await pullTransportStateIntoServices();
      unawaited(_promoteLocalPersonPhotos());
    });
  }

  /// Admin: registries, enrollment queue, and school-wide content.
  Future<void> pullForAdminSession({bool trackProgress = false}) {
    return _serializedPull(() async {
      if (!available) return;
      _trackStep(trackProgress, 'Connecting to cloud…');
      await _prepareCloudRead();
      _trackStep(trackProgress, 'Loading accounts…');
      await _pullAuthAccounts();
      await _pullParentLinks();
      _trackStep(trackProgress, 'Loading students & staff…');
      await Future.wait([
        _pullStudentRegistry(),
        _pullTeacherRegistry(),
        _pullDriverRegistry(),
        _pullEmployeeRegistry(),
        _pullStudentMedical(),
      ]);
      _trackStep(trackProgress, 'Loading grades & homework…');
      await Future.wait([
        _pullGradeReports(),
        _pullHomework(),
        _pullLearningMaterials(),
        _pullSchoolRegistry(),
        _pullGradeAuditLog(),
        _pullDailyActivities(),
      ]);
      _trackStep(trackProgress, 'Loading fees & inventory…');
      await Future.wait([
        _pullAnnouncements(),
        _pullAttendanceSessions(),
        _pullFees(),
        _pullCalendarEvents(),
        _pullClassTimetables(),
        _pullGalleryPosts(),
        _pullInventory(),
        _pullProcurement(),
        _pullTransferRequests(),
        _pullBuses(),
        _pullSchoolAudit(),
        _pullMaterialPurchases(),
        _pullDisciplineCases(),
        _pullLeaveRequests(),
        _pullQaFindings(),
        _pullInstitutionRecords(),
        _pullLibraryRentals(),
        _pullLibraryCopies(),
        _pullCampusRooms(),
        _pullCampusCameras(),
        _pullMaterialAccess(),
        _pullStudentPasswordResets(),
        _pullAdmissionApplications(),
        _pullExamBank(),
        _pullLessonPlans(),
        _pullCurriculumOffice(),
        _pullStudentSupport(),
        _pullDosa(),
        _pullQaMonitor(),
        _pullGoLive(),
        _pullDigitalOps(),
        _pullPayroll(),
        _pullQrScans(),
        _pullConversations(),
        _pullAppNotifications(),
        _pullUserPreferences(),
      ]);
      _trackStep(trackProgress, 'Loading transport…');
      await pullTransportStateIntoServices();
      _trackStep(trackProgress, 'Finalizing…');
      unawaited(_promoteLocalPersonPhotos());
    });
  }

  /// Driver: roster assignments and student transport flags.
  Future<void> pullForDriverSession() {
    return _serializedPull(() async {
      if (!available) return;
      await _prepareCloudRead();
      await Future.wait([
        _pullDriverRegistry(),
        _pullStudentRegistry(),
        _pullSchoolRegistry(),
        _pullConversations(),
        _pullAppNotifications(),
        _pullUserPreferences(),
      ]);
      await pullTransportStateIntoServices();
      unawaited(_promoteLocalPersonPhotos());
    });
  }

  /// Student: class content from homeroom teacher and school-wide updates.
  Future<void> pullForStudentSession() {
    return _serializedPull(() async {
      if (!available) return;
      await _prepareCloudRead();
      if (AuthService.usesScopedCloudReads) {
        try {
          await SchoolAuthCloudService.instance.refreshAccessClaims();
        } catch (_) {}
      }
      await Future.wait([
        _pullStudentRegistry(),
        _pullTeacherRegistry(),
        _pullSchoolRegistry(),
      ]);
      await Future.wait([
        _pullHomework(),
        _pullLearningMaterials(),
        _pullGradeReports(),
        _pullDailyActivities(),
        _pullAnnouncements(),
        _pullCalendarEvents(),
        _pullClassTimetables(),
        _pullAttendanceSessions(),
        _pullConversations(),
        _pullAppNotifications(),
        _pullUserPreferences(),
        _pullMaterialPurchases(),
        _pullLibraryRentals(),
        _pullMaterialAccess(),
        _pullExamBank(),
        _pullLessonPlans(),
        _pullCurriculumOffice(),
        _pullStudentSupport(),
        _pullDosa(),
        _pullQaMonitor(),
        _pullGoLive(),
      ]);
      await pullTransportStateIntoServices();
    });
  }

  /// Targeted inventory refresh (realtime listeners).
  Future<void> pullInventoryIntoService() async {
    if (!available) return;
    await _prepareCloudRead();
    await _pullInventory();
  }

  Future<void> _pushSafe(
    Future<void> Function() action, {
    bool rethrowOnError = false,
    bool immediate = false,
  }) async {
    // Any intended cloud write while offline/unavailable is queued for later
    // flush (students, teachers, grades, announcements, calendar, etc.).
    if (!available) {
      if (rethrowOnError) {
        throw StateError(
          CloudSyncFlags.enabled
              ? 'Cloud not available — sign in again and wait for Ready.'
              : 'Cloud sync is disabled.',
        );
      }
      return;
    }

    // Refresh claims when missing. Do not block an explicit Send on a
    // false-negative claims check — the JWT may still be valid for RLS.
    // Background sync must still not POST when the access token has no school.
    final tokenSchool = SchoolAuthCloudService.accessTokenSchoolId();
    if (!await SchoolAuthCloudService.hasSchoolClaims() ||
        (tokenSchool ?? '').trim().isEmpty) {
      final ok = await SchoolAuthCloudService.instance.ensureValidSchoolJwt();
      final after = SchoolAuthCloudService.accessTokenSchoolId();
      if ((!ok || (after ?? '').trim().isEmpty) && !immediate) {
        if (rethrowOnError) {
          throw StateError(
            'Cloud session expired — sign out, sign in as Admin, wait for Ready.',
          );
        }
        return;
      }
    }

    var deviceLooksOffline = false;
    try {
      final links = await Connectivity().checkConnectivity();
      deviceLooksOffline =
          links.isEmpty || links.every((r) => r == ConnectivityResult.none);
    } catch (_) {
      // Connectivity plugin failures should not block an attempted push.
    }

    if (deviceLooksOffline && !immediate) {
      await CloudOutboxService.instance.markFullPushNeeded(
        reason: 'device offline',
      );
      // Flutter web often mis-reports connectivity as "none" while online.
      // Still attempt the write there; only skip the network call on mobile
      // unless the caller asked for an immediate user-triggered upload.
      if (!kIsWeb) {
        if (rethrowOnError) {
          throw StateError(
            'Offline — saved on this device; will upload when online.',
          );
        }
        return;
      }
    }

    try {
      await action().timeout(const Duration(seconds: 45));
    } catch (e) {
      if (shouldEscalateToFullPush(e)) {
        await CloudOutboxService.instance.markFullPushNeeded(
          reason: e.toString(),
        );
      }
      if (kDebugMode) {
        debugPrint('[CloudAppStore] push failed: $e');
      }
      if (rethrowOnError) rethrow;
    }
  }

  /// Hold = JWT has no school (retry later, do not POST).
  /// Drop = row school can never pass this token's RLS (ack, do not retry).
  /// Post = school matches (or is empty and createOrUpdate will fill + recheck).
  @visibleForTesting
  static OutboxWriteDecision outboxWriteDecision({
    required String? jwtSchoolId,
    required String? mutationSchoolId,
  }) {
    final jwt = jwtSchoolId?.trim().toUpperCase() ?? '';
    if (jwt.isEmpty) return OutboxWriteDecision.hold;
    final row = mutationSchoolId?.trim().toUpperCase() ?? '';
    if (row.isEmpty) return OutboxWriteDecision.post;
    if (row != jwt) return OutboxWriteDecision.drop;
    return OutboxWriteDecision.post;
  }

  /// School admin is the only role whose JWT may write `school_registry`
  /// and the rest of a full snapshot. Other roles hit `app_doc_deny()`.
  @visibleForTesting
  static bool shouldRunFullLocalPush(String? roleKey) =>
      roleKey == AuthService.roleAdmin;

  /// Direct `app_auth_accounts` upsert after the account edge function.
  ///
  /// A user-JWT insert is `write_denied` for staff rows and "new row violates
  /// row-level security policy" for the parent and student rows the trigger
  /// lets through. Only an admin may fall back, and only when the failure
  /// was not itself a refusal. [callerMayManageStaff] does not unlock it:
  /// staff managers use the edge function.
  @visibleForTesting
  static bool shouldDirectUpsertAuthAccount({
    required String? callerRole,
    required bool callerMayManageStaff,
    String? errorCode,
    String? errorMessage,
  }) {
    final role = callerRole?.trim().toLowerCase() ?? '';
    // [callerMayManageStaff] stays in the signature so staff-manager call
    // sites stay explicit. It does not permit a direct upsert.
    if (callerMayManageStaff && role != AuthService.roleAdmin) return false;
    if (role != AuthService.roleAdmin) return false;
    if (errorCode == null && errorMessage == null) return true;
    return !isPermanentAuthDenial(
      errorCode: errorCode,
      errorMessage: errorMessage,
    );
  }

  /// A 403, `write_denied`, or RLS refusal will not succeed on retry.
  @visibleForTesting
  static bool isPermanentAuthDenial({String? errorCode, String? errorMessage}) {
    final code = (errorCode ?? '').trim().toLowerCase();
    if (code == 'denied' || code == '42501') return true;
    final text = (errorMessage ?? '').toLowerCase();
    return text.contains('write_denied') ||
        text.contains('row-level security') ||
        text.contains('42501') ||
        text.contains('not allowed') ||
        RegExp(r'(^|[^0-9])403([^0-9]|$)').hasMatch(text);
  }

  bool _mayUploadDirectory(String permission) {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleAdmin) return true;
    if (role != AuthService.roleTeacher) return false;
    return AuthService.hasPermission(permission);
  }

  /// A refused directory upload must not schedule a full snapshot.
  /// A network failure is retried as individual registry rows.
  Future<void> _retryDirectoryLater({
    required String collection,
    required String schoolId,
    required List<Map<String, dynamic>> records,
    required String idKey,
    String? errorCode,
    String? errorMessage,
  }) async {
    if (isPermanentAuthDenial(
      errorCode: errorCode,
      errorMessage: errorMessage,
    )) {
      if (kDebugMode) {
        debugPrint(
          '[CloudAppStore] directory upload refused: '
          '${errorMessage ?? errorCode}',
        );
      }
      return;
    }
    for (final record in records) {
      final id = '${record[idKey] ?? ''}'.trim();
      if (id.isEmpty) continue;
      await CloudOutboxService.instance.enqueue(
        collection: collection,
        docId: id,
        schoolId: schoolId,
        data: record,
        reason: errorMessage ?? errorCode ?? 'directory upload failed',
      );
    }
  }

  /// Full-school dump is for offline catch-up, not version conflicts.
  /// `stale_write` (40001) plus JWT/deny/RLS 403 must not re-queue every
  /// fee/inventory row — that loop is what filled Postgres logs in a minute.
  @visibleForTesting
  static bool shouldEscalateToFullPush(Object error) {
    if (DocumentStore.isStaleWrite(error)) return false;
    if (DocumentStore.isRlsForbidden(error)) return false;
    if (isPermanentAuthDenial(errorMessage: error.toString())) return false;
    final text = error.toString().toLowerCase();
    return !text.contains('sub claim') &&
        !text.contains('jwt') &&
        !text.contains('denied') &&
        !text.contains('sign in') &&
        !text.contains('no school');
  }

  // —— CRUD: Auth ——

  Future<void> pushAuthUser(RegisteredUser user) async {
    // Never write password fields from the client. Secrets go through Cloud Functions.
    final plain = user.password.trim();
    final shouldSetSecret =
        plain.isNotEmpty &&
        !plain.startsWith('sha256:') &&
        plain != AuthService.passwordRedactedMarker;
    final schoolId = (user.schoolId ?? AuthService.activeSchoolId ?? '')
        .trim()
        .toUpperCase();
    final docId = schoolAccountDocId(schoolId, user.username);

    if (shouldSetSecret && schoolId.isNotEmpty) {
      if (!AuthService.meetsPasswordPolicy(plain)) {
        if (!shouldDirectUpsertAuthAccount(
          callerRole: AuthService.currentUser?.roleKey,
          callerMayManageStaff: false,
        )) {
          if (kDebugMode) {
            debugPrint(
              '[CloudAppStore] skip secret upsert: password shorter than '
              '${AuthService.minPasswordLength}',
            );
          }
          return;
        }
        await _pushSafe(
          () => _crud.createOrUpdate(
            collection: AppCollections.authAccounts,
            docId: docId,
            data: {
              'username': user.username,
              'roleKey': user.roleKey,
              if (user.email != null) 'email': user.email,
              if (user.phone != null) 'phone': user.phone,
              'schoolId': schoolId,
              if (user.fullName != null) 'fullName': user.fullName,
              'linkedStudentIds': user.linkedStudentIds,
              if (user.linkedTeacherId != null)
                'linkedTeacherId': user.linkedTeacherId,
              if (user.linkedAdminId != null)
                'linkedAdminId': user.linkedAdminId,
              if (user.linkedDriverId != null)
                'linkedDriverId': user.linkedDriverId,
              if (user.linkedStudentId != null)
                'linkedStudentId': user.linkedStudentId,
              'mustChangePassword': user.mustChangePassword,
            },
          ),
        );
        return;
      }
      await SchoolAuthCloudService.instance.upsertAccount(
        user: user,
        password: plain,
      );
      return;
    }

    // Prefer edge upsert when we have a school — keeps school-scoped doc ids.
    if (schoolId.isNotEmpty && SchoolAuthCloudService.instance.isAvailable) {
      final toUpsert = (user.schoolId ?? '').trim().isEmpty
          ? RegisteredUser(
              username: user.username,
              password: user.password,
              roleKey: user.roleKey,
              email: user.email,
              phone: user.phone,
              schoolId: schoolId,
              fullName: user.fullName,
              linkedStudentIds: user.linkedStudentIds,
              linkedTeacherId: user.linkedTeacherId,
              linkedAdminId: user.linkedAdminId,
              linkedDriverId: user.linkedDriverId,
              linkedStudentId: user.linkedStudentId,
              mustChangePassword: user.mustChangePassword,
              staffRoles: user.staffRoles,
              staffPermissions: user.staffPermissions,
            )
          : user;
      final cloud = await SchoolAuthCloudService.instance.upsertAccount(
        user: toUpsert,
      );
      if (cloud.ok) return;
      // The edge function already refused. Posting app_auth_accounts with the
      // user JWT is the sign-in burst of write_denied / RLS 42501.
      if (!shouldDirectUpsertAuthAccount(
        callerRole: AuthService.currentUser?.roleKey,
        callerMayManageStaff: _mayUploadDirectory(
          SchoolPermissions.manageStaffAccounts,
        ),
        errorCode: cloud.errorCode,
        errorMessage: cloud.errorMessage,
      )) {
        return;
      }
    }

    if (!shouldDirectUpsertAuthAccount(
      callerRole: AuthService.currentUser?.roleKey,
      callerMayManageStaff: _mayUploadDirectory(
        SchoolPermissions.manageStaffAccounts,
      ),
    )) {
      return;
    }

    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.authAccounts,
        docId: docId,
        data: {
          'username': user.username,
          'roleKey': user.roleKey,
          if (user.email != null) 'email': user.email,
          if (user.phone != null) 'phone': user.phone,
          if (schoolId.isNotEmpty) 'schoolId': schoolId,
          if (user.fullName != null) 'fullName': user.fullName,
          'linkedStudentIds': user.linkedStudentIds,
          if (user.linkedTeacherId != null)
            'linkedTeacherId': user.linkedTeacherId,
          if (user.linkedAdminId != null) 'linkedAdminId': user.linkedAdminId,
          if (user.linkedDriverId != null)
            'linkedDriverId': user.linkedDriverId,
          if (user.linkedStudentId != null)
            'linkedStudentId': user.linkedStudentId,
          'mustChangePassword': user.mustChangePassword,
          // staffRoles is intentionally omitted: the write-guard treats a
          // missing key as "no change", so ordinary profile syncs can never
          // wipe role grants. Grants flow through StaffRoleService only.
        },
      ),
    );
  }

  Future<void> deleteAuthUser(String username, {String? schoolId}) async {
    final sid = (schoolId ?? AuthService.activeSchoolId ?? '').trim();
    final ids = <String>{
      username.trim().toLowerCase(),
      if (sid.isNotEmpty) schoolAccountDocId(sid, username),
    };
    for (final id in ids) {
      await _pushSafe(
        () =>
            _crud.deleteDoc(collection: AppCollections.authAccounts, docId: id),
      );
    }
  }

  // —— CRUD: Parent links ——

  Future<void> pushParentLink(ParentLinkRequest link) async {
    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.parentLinkRequests,
        docId: link.id,
        data: link.toMap(),
      ),
    );
  }

  Future<void> deleteParentLink(String linkId) async {
    await _pushSafe(
      () => _crud.deleteDoc(
        collection: AppCollections.parentLinkRequests,
        docId: linkId,
      ),
    );
  }

  // —— CRUD: Student registry & medical ——

  Future<void> pushStudentRegistryRecord(
    AdminStudentRecord student, {
    bool requireSuccess = false,
    bool immediate = false,
  }) async {
    final force = immediate || requireSuccess;
    await _pushSafe(
      () async {
        // User hit Save — refresh session and write now (do not wait for Ready).
        if (force) {
          try {
            await SupabaseBootstrap.ensureReadyForFirestore();
          } catch (_) {}
          try {
            await SupabaseBootstrap.client.auth.refreshSession();
          } catch (_) {}
        } else {
          await _prepareCloudRead();
        }
        final schoolId =
            (student.schoolId.trim().isNotEmpty
                    ? student.schoolId
                    : AuthService.activeSchoolId ?? '')
                .trim()
                .toUpperCase();
        final record = ProfilePhotoCodec.withoutDeviceLocalPhoto(
          student.toMap(),
        );
        final edge = await SchoolAuthCloudService.instance.upsertRegistryRecord(
          collection: AppCollections.studentRegistry,
          schoolId: schoolId,
          docId: student.studentId,
          record: record,
        );
        if (edge.ok) return;
        if (edge.errorCode == 'cloud_required') {
          await _crud.createOrUpdate(
            collection: AppCollections.studentRegistry,
            docId: student.studentId,
            data: record,
          );
          return;
        }
        throw StateError(
          edge.errorMessage ??
              'Student could not sync to the cloud (${edge.errorCode}).',
        );
      },
      rethrowOnError: requireSuccess,
      immediate: force,
    );
  }

  /// Soft push of in-memory students for the active school (orphan repair).
  Future<void> _pushLocalStudentRegistryBestEffort() async {
    final schoolId = AuthService.activeSchoolId?.trim().toUpperCase();
    if (schoolId == null || schoolId.isEmpty) return;
    final students = StudentRegistryService.instance.studentsForSchool(
      schoolId,
    );
    for (final student in students) {
      await pushStudentRegistryRecord(student);
    }
  }

  /// Soft push of in-memory teachers for the active school (orphan repair).
  Future<void> _pushLocalTeacherRegistryBestEffort() async {
    final schoolId = AuthService.activeSchoolId?.trim().toUpperCase();
    if (schoolId == null || schoolId.isEmpty) return;
    final teachers = TeacherRegistryService.instance.teachersForSchool(
      schoolId,
    );
    for (final teacher in teachers) {
      await pushTeacherRegistryRecord(teacher);
    }
  }

  Future<void> deleteStudentRegistryRecord(String studentId) async {
    await _pushSafe(
      () => _crud.deleteDoc(
        collection: AppCollections.studentRegistry,
        docId: studentId,
      ),
    );
  }

  Future<void> pushStudentMedical(AdminStudentRecord student) async {
    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.studentMedical,
        docId: student.studentId,
        data: {
          'studentId': student.studentId,
          'schoolId': student.schoolId,
          'className': student.className,
          'hasMedicalCondition': student.hasMedicalCondition,
          if (student.medicalConditionDetails != null)
            'medicalConditionDetails': student.medicalConditionDetails,
          if (student.otherMedicalInfo != null)
            'otherMedicalInfo': student.otherMedicalInfo,
        },
      ),
    );
  }

  // —— CRUD: Teacher & driver registry ——

  Future<void> pushTeacherRegistryRecord(
    AdminTeacherRecord teacher, {
    bool requireSuccess = false,
  }) async {
    await _pushSafe(() async {
      await _prepareCloudRead();
      final data = ProfilePhotoCodec.withoutDeviceLocalPhoto(
        Map<String, dynamic>.from(teacher.toMap())..remove('initialPassword'),
      );
      final schoolId =
          (teacher.schoolId.trim().isNotEmpty
                  ? teacher.schoolId
                  : AuthService.activeSchoolId ?? '')
              .trim()
              .toUpperCase();
      final edge = await SchoolAuthCloudService.instance.upsertRegistryRecord(
        collection: AppCollections.teacherRegistry,
        schoolId: schoolId,
        docId: teacher.teacherId,
        record: data,
      );
      if (edge.ok) return;
      if (edge.errorCode == 'cloud_required') {
        await _crud.createOrUpdate(
          collection: AppCollections.teacherRegistry,
          docId: teacher.teacherId,
          data: data,
        );
        return;
      }
      throw StateError(
        edge.errorMessage ??
            'Staff directory could not sync to the cloud (${edge.errorCode}).',
      );
    }, rethrowOnError: requireSuccess);
  }

  Future<void> deleteTeacherRegistryRecord(String teacherId) async {
    await _pushSafe(
      () => _crud.deleteDoc(
        collection: AppCollections.teacherRegistry,
        docId: teacherId,
      ),
    );
  }

  Future<void> pushDriverRegistryRecord(AdminDriverRecord driver) async {
    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.driverRegistry,
        docId: driver.driverId,
        data: ProfilePhotoCodec.withoutDeviceLocalPhoto(driver.toMap()),
      ),
    );
  }

  Future<void> deleteDriverRegistryRecord(String driverId) async {
    await _pushSafe(
      () => _crud.deleteDoc(
        collection: AppCollections.driverRegistry,
        docId: driverId,
      ),
    );
  }

  Future<void> pushEmployeeRegistryRecord(
    EmployeeRecord employee, {
    bool requireSuccess = false,
  }) async {
    await _pushSafe(() async {
      await _prepareCloudRead();
      final data = Map<String, dynamic>.from(employee.toMap());
      final schoolId =
          (employee.schoolId.trim().isNotEmpty
                  ? employee.schoolId
                  : AuthService.activeSchoolId ?? '')
              .trim()
              .toUpperCase();
      final edge = await SchoolAuthCloudService.instance.upsertRegistryRecord(
        collection: AppCollections.employeeRegistry,
        schoolId: schoolId,
        docId: employee.employeeId,
        record: data,
      );
      if (edge.ok) return;
      if (edge.errorCode == 'cloud_required') {
        await _crud.createOrUpdate(
          collection: AppCollections.employeeRegistry,
          docId: employee.employeeId,
          data: data,
        );
        return;
      }
      throw StateError(
        edge.errorMessage ??
            'Other staff could not sync to the cloud (${edge.errorCode}).',
      );
    }, rethrowOnError: requireSuccess);
  }

  Future<void> deleteEmployeeRegistryRecord(String employeeId) async {
    await _pushSafe(
      () => _crud.deleteDoc(
        collection: AppCollections.employeeRegistry,
        docId: employeeId,
      ),
      immediate: true,
    );
  }

  // —— CRUD: Grades, homework, daily activities ——

  Map<String, dynamic> _gradeCloudMap(StudentGradeReport report) {
    final map = Map<String, dynamic>.from(report.toMap());
    var studentId = '${map['studentId'] ?? ''}'.trim();
    if (studentId.isEmpty) {
      final name = report.studentName.trim().toLowerCase();
      AdminStudentRecord? roster;
      for (final student in StudentRegistryService.instance.studentsForClass(
        report.className,
      )) {
        if (student.fullName.trim().toLowerCase() == name) {
          roster = student;
          break;
        }
      }
      roster ??= StudentRegistryService.instance.lookupByName(
        report.studentName,
      );
      studentId = roster?.studentId.trim() ?? '';
    }
    if (studentId.isNotEmpty) {
      map['studentId'] = studentId;
      map['studentIds'] = [studentId];
    }
    return map;
  }

  Future<void> pushGradeReport(StudentGradeReport report) async {
    final data = _gradeCloudMap(report);
    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.gradeReports,
        docId: _gradeDocIdFromMap(data),
        data: data,
      ),
    );
  }

  Future<void> pushAllGradeReports() async {
    final reports = _teacherWritableByClass(
      SchoolDataService.instance.gradeReportsSnapshot(),
      (report) => report.className,
    );
    if (reports.isEmpty) return;
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.gradeReports,
        items: reports.map(_gradeCloudMap).toList(),
        docIdFor: (item) => _gradeDocIdFromMap(item),
      ),
    );
  }

  Future<void> deleteGradeReport(StudentGradeReport report) async {
    await _pushSafe(
      () => _crud.deleteDoc(
        collection: AppCollections.gradeReports,
        docId: _gradeDocId(report),
      ),
    );
  }

  Map<String, dynamic> _homeworkCloudMap(HomeworkItem item) {
    final map = Map<String, dynamic>.from(item.toMap());
    map['attachmentPaths'] = item.attachmentPaths
        .where((path) => !ProfilePhotoCodec.isDeviceLocalPath(path))
        .toList();
    map['studentIds'] = StudentRegistryService.instance
        .studentsForClass(item.className, schoolId: item.schoolId)
        .map((s) => s.studentId.trim())
        .where((id) => id.isNotEmpty)
        .toList();
    return map;
  }

  Future<void> pushHomeworkItem(HomeworkItem item) async {
    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.homework,
        docId: item.id,
        data: _homeworkCloudMap(item),
      ),
    );
  }

  Future<void> pushAllHomework() async {
    final items = _teacherWritableByClass(
      SchoolDataService.instance.homeworkForSchool(),
      (item) => item.className,
    );
    if (items.isEmpty) return;
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.homework,
        items: items.map(_homeworkCloudMap).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  Future<void> deleteHomeworkItem(String id) async {
    await _pushSafe(
      () => _crud.deleteDoc(collection: AppCollections.homework, docId: id),
    );
  }

  Future<void> pushLearningMaterialItem(LearningMaterialItem item) async {
    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.learningMaterials,
        docId: item.id,
        data: item.toMap(),
      ),
    );
  }

  Future<void> pushAllLearningMaterials() async {
    final items = SchoolDataService.instance.learningMaterialsForSchool();
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.learningMaterials,
        items: items.map((i) => i.toMap()).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  // —— CRUD: Inventory ——

  Future<void> pushAllInventory() async {
    final svc = InventoryService.instance;
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.inventoryItems,
        items: svc.itemsForActiveSchool().map((e) => e.toMap()).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.stockTransactions,
        items: svc.transactionsForActiveSchool().map((e) => e.toMap()).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.studentIssuedItems,
        items: svc
            .studentIssuedForActiveSchool()
            .map((e) => e.toMap())
            .toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.classroomInventory,
        items: svc.classroomForActiveSchool().map((e) => e.toMap()).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.assets,
        items: svc.assetsForActiveSchool().map((e) => e.toMap()).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.suppliers,
        items: svc.suppliersForActiveSchool().map((e) => e.toMap()).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.maintenanceReports,
        items: svc.maintenanceForActiveSchool().map((e) => e.toMap()).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  /// Purchase / issue requests. The server-side write-guard permission-gates
  /// each row, so batch echoes from devices without procurement permissions
  /// are skipped silently instead of failing the sync.
  Future<void> pushAllProcurement() async {
    final svc = ProcurementService.instance;
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.purchaseRequests,
        items: svc.purchasesForSchool().map((e) => e.toMap()).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.issueRequests,
        items: svc.issuesForSchool().map((e) => e.toMap()).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  Future<void> pushAllTransferRequests() async {
    final svc = TransferWorkflowService.instance;
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.transferRequests,
        items: svc.requestsSnapshot().map((e) => e.toMap()).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  /// Student Affairs cases — via the service-role registry edge so a
  /// classroom teacher JWT can file a report that Student Affairs sees on
  /// another PC. Client writeBatch is class-scoped and silently drops.
  Future<void> pushAllDisciplineCases() async {
    final items = DisciplineService.instance.snapshotMaps();
    if (items.isEmpty) return;
    await _pushSafe(() async {
      final result = await SchoolAuthCloudService.instance.upsertRegistryBatch(
        collection: AppCollections.disciplineCases,
        records: items,
      );
      if (result.ok) return;
      await _crud.writeBatch(
        collection: AppCollections.disciplineCases,
        items: items,
        docIdFor: (item) => item['id'] as String,
      );
    }, immediate: true);
  }

  /// One newly filed / updated case — user action, not a background dump.
  Future<void> pushDisciplineCaseNow(Map<String, dynamic> record) async {
    final id = (record['id'] ?? '').toString().trim();
    if (id.isEmpty) return;
    await _pushSafe(() async {
      final result = await SchoolAuthCloudService.instance.upsertRegistryRecord(
        collection: AppCollections.disciplineCases,
        record: record,
        schoolId: record['schoolId']?.toString(),
        docId: id,
      );
      if (result.ok) return;
      await _crud.writeBatch(
        collection: AppCollections.disciplineCases,
        items: [record],
        docIdFor: (item) => item['id'] as String,
      );
    }, immediate: true);
  }

  /// Admissions pipeline — registrar/admin writers pass the write guard.
  Future<void> pushAllAdmissionApplications() async {
    final items = AdmissionService.instance.snapshotMaps();
    if (items.isEmpty) return;
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.admissionApplications,
        items: items,
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  /// QA findings — QA staff (teacher JWT) writers pass the write guard.
  Future<void> pushAllQaFindings() async {
    final items = QaFindingsService.instance.snapshotMaps();
    if (items.isEmpty) return;
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.qaFindings,
        items: items,
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  Future<void> pushAllInstitutionRecords() async {
    final items = InstitutionService.instance.snapshotMaps();
    if (items.isEmpty) return;
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.institutionRecords,
        items: items,
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  /// Leave requests — via the service-role registry edge because parents
  /// (the submitters) are not in the client write-guard allowlist.
  Future<void> pushAllLeaveRequests() async {
    final items = LeaveRequestService.instance.snapshotMaps();
    if (items.isEmpty) return;
    await _pushSafe(() async {
      final result = await SchoolAuthCloudService.instance.upsertRegistryBatch(
        collection: AppCollections.leaveRequests,
        records: items,
      );
      if (!result.ok) {
        throw StateError(result.errorMessage ?? 'Leave request sync failed.');
      }
    });
  }

  /// Question bank + papers (staff writeBatch) and attempts (upsert so
  /// students can submit without a client write-guard allowlist).
  Future<void> pushAllExamBank() async {
    final role = AuthService.currentUser?.roleKey;
    final isStudent = role == AuthService.roleStudent;
    if (!isStudent) {
      final questions = ExamService.instance.questionMaps();
      if (questions.isNotEmpty) {
        await _pushSafe(
          () => _crud.writeBatch(
            collection: AppCollections.examQuestions,
            items: questions,
            docIdFor: (item) => item['id'] as String,
          ),
        );
      }
      final papers = ExamService.instance.paperMaps();
      if (papers.isNotEmpty) {
        await _pushSafe(
          () => _crud.writeBatch(
            collection: AppCollections.examPapers,
            items: papers,
            docIdFor: (item) => item['id'] as String,
          ),
        );
      }
    }
    final attempts = ExamService.instance.attemptMaps();
    if (attempts.isEmpty) return;
    await _pushSafe(() async {
      final result = await SchoolAuthCloudService.instance.upsertRegistryBatch(
        collection: AppCollections.examAttempts,
        records: attempts,
      );
      if (!result.ok) {
        throw StateError(result.errorMessage ?? 'Exam attempt sync failed.');
      }
    });
  }

  Future<void> pushAllLessonPlans() async {
    final items = LessonPlanService.instance.snapshotMaps();
    if (items.isEmpty) return;
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.lessonPlans,
        items: items,
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  /// Staff write units / reviews / evals / meetings. Feedback uses
  /// school-upsert-registry so students and parents can submit comments.
  Future<void> pushAllCurriculumOffice() async {
    final svc = CurriculumService.instance;
    final role = AuthService.currentUser?.roleKey;
    final publicReader =
        role == AuthService.roleStudent || role == AuthService.roleParent;
    if (!publicReader) {
      final units = svc.unitMaps();
      if (units.isNotEmpty) {
        await _pushSafe(
          () => _crud.writeBatch(
            collection: AppCollections.curriculumUnits,
            items: units,
            docIdFor: (item) => item['id'] as String,
          ),
        );
      }
      final reviews = svc.reviewMaps();
      if (reviews.isNotEmpty) {
        await _pushSafe(
          () => _crud.writeBatch(
            collection: AppCollections.lessonPlanReviews,
            items: reviews,
            docIdFor: (item) => item['id'] as String,
          ),
        );
      }
      final evals = svc.evaluationMaps();
      if (evals.isNotEmpty) {
        await _pushSafe(
          () => _crud.writeBatch(
            collection: AppCollections.teacherEvaluations,
            items: evals,
            docIdFor: (item) => item['id'] as String,
          ),
        );
      }
      final meetings = svc.meetingMaps();
      if (meetings.isNotEmpty) {
        await _pushSafe(
          () => _crud.writeBatch(
            collection: AppCollections.academicMeetings,
            items: meetings,
            docIdFor: (item) => item['id'] as String,
          ),
        );
      }
    }
    final feedback = svc.feedbackMaps();
    if (feedback.isEmpty) return;
    await _pushSafe(() async {
      final result = await SchoolAuthCloudService.instance.upsertRegistryBatch(
        collection: AppCollections.curriculumFeedback,
        records: feedback,
      );
      if (!result.ok) {
        throw StateError(
          result.errorMessage ?? 'Curriculum feedback sync failed.',
        );
      }
    });
  }

  Future<void> pushAllBuses() async {
    final svc = BusRegistryService.instance;
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.buses,
        items: svc.registrySnapshot().map((e) => e.toMap()).toList(),
        docIdFor: (item) => item['busId'] as String,
      ),
    );
  }

  Future<void> pushAllSchoolAudit() async {
    final entries = SchoolAuditLogService.instance.snapshot();
    if (entries.isEmpty) return;
    // Append-only collection: never upsert (updates are blocked by SQL).
    for (final entry in entries) {
      await _pushSafe(
        () => _crud.insertIfAbsent(
          collection: AppCollections.schoolAuditLog,
          docId: entry.id,
          data: entry.toMap(),
        ),
      );
    }
  }

  Future<void> pushAllMaterialPurchases() async {
    final items = MaterialPurchaseService.instance
        .snapshot()
        .map((e) => e.toMap())
        .toList();
    if (items.isEmpty) return;
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.materialPurchaseRequests,
        items: items,
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  Future<void> pushSchoolAuditEntry(SchoolAuditEntry entry) async {
    await _pushSafe(
      () => _crud.insertIfAbsent(
        collection: AppCollections.schoolAuditLog,
        docId: entry.id,
        data: entry.toMap(),
      ),
    );
  }

  Future<void> deleteLearningMaterialItem(String id) async {
    await _pushSafe(
      () => _crud.deleteDoc(
        collection: AppCollections.learningMaterials,
        docId: id,
      ),
    );
  }

  Future<void> pushGradeAuditEntry(GradeAuditEntry entry) async {
    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.gradeAuditLog,
        docId: entry.id,
        data: entry.toMap(),
      ),
    );
  }

  Future<void> pushAllGradeAuditEntries() async {
    final entries = GradeAuditService.instance.snapshotMaps();
    if (entries.isEmpty) return;
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.gradeAuditLog,
        items: entries,
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  Future<void> pushDailyActivity(DailyActivityReport report) async {
    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.dailyActivities,
        docId: report.id,
        data: report.toMap(),
      ),
    );
  }

  Future<void> pushAllDailyActivities() async {
    final reports = SchoolDataService.instance.dailyActivitiesSnapshot();
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.dailyActivities,
        items: reports.map((r) => r.toMap()).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  Future<void> deleteDailyActivity(String id) async {
    await _pushSafe(
      () => _crud.deleteDoc(
        collection: AppCollections.dailyActivities,
        docId: id,
      ),
    );
  }

  // —— CRUD: Conversations ——

  Future<void> pushConversation(
    Conversation conversation, {
    String? schoolId,
    bool requireCloud = false,
  }) async {
    final sid =
        (SchoolAuthCloudService.jwtSchoolId() ??
                schoolId ??
                SchoolAuthCloudService.resolvedSchoolId() ??
                AuthService.activeSchoolId ??
                '')
            .trim()
            .toUpperCase();
    var merged = conversation;
    try {
      final existing = await _crud.readDoc(
        collection: AppCollections.conversations,
        docId: conversation.id,
      );
      if (existing != null) {
        existing['id'] = conversation.id;
        final cloud = ConversationDocument.fromMap(existing).toConversation();
        SchoolDataService.instance.mergeConversationFromCloud(cloud);
        merged =
            SchoolDataService.instance.getConversation(conversation.id) ??
            conversation;
      }
    } catch (_) {}

    final doc = ConversationDocument.fromConversation(
      merged,
      schoolId: sid.isEmpty ? null : sid,
    );
    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.conversations,
        docId: merged.id,
        data: doc.toMap(),
      ),
      rethrowOnError: requireCloud,
      immediate: true,
    );
  }

  Future<void> pushAllConversations() async {
    final conversations = SchoolDataService.instance.getConversations();
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.conversations,
        items: conversations
            .map((c) => ConversationDocument.fromConversation(c).toMap())
            .toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  Future<void> deleteConversation(String conversationId) async {
    await _pushSafe(
      () => _crud.deleteDoc(
        collection: AppCollections.conversations,
        docId: conversationId,
      ),
    );
  }

  // —— Pull helpers ——

  Future<void> _pullAuthAccounts() async {
    final role = AuthService.currentUser?.roleKey;
    final List<Map<String, dynamic>> rows;
    if (role == AuthService.roleParent || role == AuthService.roleStudent) {
      final username = AuthService.currentUser?.username.toLowerCase();
      if (username == null || username.isEmpty) return;
      final own = await _crud.readDoc(
        collection: AppCollections.authAccounts,
        docId: schoolAccountDocId(AuthService.activeSchoolId ?? '', username),
      );
      final legacy = own == null
          ? await _crud.readDoc(
              collection: AppCollections.authAccounts,
              docId: username,
            )
          : null;
      rows = (own ?? legacy) == null ? const [] : [own ?? legacy!];
    } else if (role == AuthService.roleTeacher) {
      rows = await _schoolRead(
        AppCollections.authAccounts,
        whereInField: 'roleKey',
        whereInValues: const [
          AuthService.roleTeacher,
          AuthService.roleAdmin,
          AuthService.roleDriver,
        ],
      );
    } else {
      rows = await _schoolRead(AppCollections.authAccounts);
    }
    for (final map in rows) {
      try {
        final user = RegisteredUser(
          username: map['username'] as String,
          // Passwords live in auth_secrets (Admin SDK only).
          password: AuthService.passwordRedactedMarker,
          roleKey: map['roleKey'] as String,
          email: map['email'] as String?,
          phone: map['phone'] as String?,
          schoolId: map['schoolId'] as String?,
          fullName: map['fullName'] as String?,
          linkedStudentIds:
              (map['linkedStudentIds'] as List<dynamic>?)
                  ?.map((e) => e.toString())
                  .toList() ??
              const [],
          linkedTeacherId: map['linkedTeacherId'] as String?,
          linkedAdminId: map['linkedAdminId'] as String?,
          linkedDriverId: map['linkedDriverId'] as String?,
          linkedStudentId: map['linkedStudentId'] as String?,
          mustChangePassword: map['mustChangePassword'] as bool? ?? false,
          staffRoles: StaffRoles.staffRolesFrom(map['staffRoles']),
          staffPermissions:
              (map['staffPermissions'] as List<dynamic>?)
                  ?.map((e) => e.toString())
                  .where((e) => e.trim().isNotEmpty)
                  .toList() ??
              const [],
        );
        AuthService.mergePersistedUser(user);
      } catch (_) {}
    }
    if (rows.isNotEmpty) {
      await AuthPersistenceService.instance.saveAll();
    }
    AuthService.ensureRegistryLoginAccounts();
  }

  Future<void> _pullParentLinks() async {
    final role = AuthService.currentUser?.roleKey;
    var rows = await _schoolRead(AppCollections.parentLinkRequests);
    if (role == AuthService.roleParent) {
      final user = AuthService.currentUser;
      final username = user?.username;
      if (username == null || username.trim().isEmpty) return;
      rows = rows.where((map) {
        final stored = '${map['parentUsername'] ?? ''}';
        if (_parentUsernamesMatch(stored, username)) return true;
        final phone = user?.phone;
        if (phone != null && _parentUsernamesMatch(stored, phone)) return true;
        final email = user?.email;
        if (email != null &&
            stored.trim().toLowerCase() == email.trim().toLowerCase()) {
          return true;
        }
        return false;
      }).toList();
    }
    if (rows.isEmpty) return;

    final links = <ParentLinkRequest>[];
    var maxId = EnrollmentService.instance.nextLinkIdCounter;

    for (final map in rows) {
      try {
        final link = ParentLinkRequest.fromMap(map);
        links.add(link);
        final numeric = int.tryParse(link.id.replaceAll(RegExp(r'\D'), ''));
        if (numeric != null && numeric >= maxId) maxId = numeric + 1;
      } catch (_) {}
    }

    if (links.isNotEmpty) {
      if (role == AuthService.roleParent) {
        EnrollmentService.instance.upsertLinks(links, nextId: maxId);
      } else {
        EnrollmentService.instance.replaceLinks(links, nextId: maxId);
      }
      await EnrollmentPersistenceService.instance.saveFromEnrollmentService(
        pushCloud: false,
      );
    }
  }

  Future<void> _pullStudentRegistry() async {
    final rows = await _scopedStudentRead(AppCollections.studentRegistry);
    if (rows.isEmpty) return;

    final students = <AdminStudentRecord>[];
    var maxId = StudentRegistryService.instance.nextStudentIdCounter;

    for (final map in rows) {
      try {
        final student = AdminStudentRecord.fromMap(map);
        students.add(student);
        final numeric = ShortRegistryId.parseNumber(student.studentId);
        if (numeric != null && numeric >= maxId) maxId = numeric + 1;
      } catch (_) {}
    }

    if (students.isNotEmpty) {
      StudentRegistryService.instance.applyPersistedStudents(
        students,
        nextId: maxId,
      );
      await StudentPersistenceService.instance.saveRegistryFromService(
        pushCloud: false,
      );
      SchoolDataService.instance.ensureLinkedChildrenVisible();
    }
  }

  bool _parentUsernamesMatch(String stored, String incoming) {
    final a = stored.trim().toLowerCase();
    final b = incoming.trim().toLowerCase();
    if (a.isEmpty || b.isEmpty) return false;
    if (a == b) return true;
    return PhoneUtils.matches(stored, incoming);
  }

  /// Upload photos that still only exist as a path on this device.
  Future<void> _promoteLocalPersonPhotos() async {
    try {
      await StudentPhotoService.instance.promotePendingToCloud();
      await TeacherPhotoService.instance.promotePendingToCloud();
      await DriverPhotoService.instance.promotePendingToCloud();
      await GalleryMediaService.instance.promotePendingToCloud();
    } catch (e) {
      if (kDebugMode) {
        debugPrint('CloudAppStore promote local photos: $e');
      }
    }
  }

  Future<void> _pullTeacherRegistry() async {
    final rows = await _schoolRead(AppCollections.teacherRegistry);
    if (rows.isEmpty) return;

    final teachers = <AdminTeacherRecord>[];
    var maxId = TeacherRegistryService.instance.nextTeacherIdCounter;

    for (final map in rows) {
      try {
        final teacher = AdminTeacherRecord.fromMap(map);
        teachers.add(teacher);
        final numeric = ShortRegistryId.parseNumber(teacher.teacherId);
        if (numeric != null && numeric >= maxId) maxId = numeric + 1;
      } catch (_) {}
    }

    final realSchool = DemoContent.isRealSchool(AuthService.activeSchoolId);
    final keptTeachers = <AdminTeacherRecord>[];
    for (final teacher in teachers) {
      if (realSchool && TeacherRegistryService.isBuiltInDemoTeacher(teacher)) {
        TeacherRegistryService.instance.removeTeacher(
          teacher.teacherId,
          schoolId: teacher.schoolId,
        );
        await deleteTeacherRegistryRecord(teacher.teacherId);
        continue;
      }
      keptTeachers.add(teacher);
    }

    if (keptTeachers.isNotEmpty) {
      final healedAssignments = TeacherRegistryService.instance
          .applyPersistedTeachers(keptTeachers, nextId: maxId);
      final restored = TeacherRegistryService.instance
          .restoreMissingStaffRoles();
      SchoolDataService.instance.syncEnrollmentFromRegistry();
      final mayRepair =
          AuthService.currentUser?.roleKey == AuthService.roleAdmin ||
          AuthService.canAssignStaffRoles;
      await TeacherPersistenceService.instance.saveRegistryFromService(
        pushCloud: (healedAssignments || restored) && mayRepair,
        notifyStaff: healedAssignments || restored,
      );
    }
    if (keptTeachers.length != teachers.length) {
      StaffRegistryNotifier.instance.notifyChanged();
    }
  }

  Future<void> _pullDriverRegistry() async {
    final rows = await _schoolRead(AppCollections.driverRegistry);
    if (rows.isEmpty) return;

    final drivers = <AdminDriverRecord>[];
    var maxId = DriverRegistryService.instance.nextDriverIdCounter;

    for (final map in rows) {
      try {
        final driver = AdminDriverRecord.fromMap(map);
        drivers.add(driver);
        final numeric = ShortRegistryId.parseNumber(driver.driverId);
        if (numeric != null && numeric >= maxId) maxId = numeric + 1;
      } catch (_) {}
    }

    if (drivers.isNotEmpty) {
      DriverRegistryService.instance.applyPersistedDrivers(
        drivers,
        nextId: maxId,
      );
      await DriverPersistenceService.instance.saveRegistryFromService(
        pushCloud: false,
        notifyStaff: false,
      );
    }
  }

  Future<void> _pullEmployeeRegistry() async {
    await EmployeePersistenceService.instance.applyQueuedEmployeesToRegistry();
    final rows = await _schoolRead(AppCollections.employeeRegistry);
    if (rows.isEmpty) {
      await EmployeePersistenceService.instance.applyQueuedEmployeeDeletes();
      return;
    }

    final employees = <EmployeeRecord>[];
    var maxId = EmployeeRegistryService.instance.nextEmployeeIdCounter;

    for (final map in rows) {
      try {
        final employee = EmployeeRecord.fromMap(map);
        employees.add(employee);
        final numeric = ShortRegistryId.parseNumber(employee.employeeId);
        if (numeric != null && numeric >= maxId) maxId = numeric + 1;
      } catch (_) {}
    }

    if (employees.isNotEmpty) {
      EmployeeRegistryService.instance.applyPersistedEmployees(
        employees,
        nextId: maxId,
      );
      await EmployeePersistenceService.instance.saveRegistryFromService(
        pushCloud: false,
        notifyStaff: false,
      );
    }
    await EmployeePersistenceService.instance.applyQueuedEmployeeDeletes();
  }

  Future<void> _pullStudentMedical() async {
    final rows = await _scopedStudentIdRead(AppCollections.studentMedical);
    for (final map in rows) {
      final studentId = (map['studentId'] as String?)?.toUpperCase();
      if (studentId == null) continue;
      final record = StudentRegistryService.instance.lookupById(studentId);
      if (record == null) continue;

      final updated = record.copyWith(
        hasMedicalCondition: map['hasMedicalCondition'] as bool? ?? false,
        medicalConditionDetails: map['medicalConditionDetails'] as String?,
        otherMedicalInfo: map['otherMedicalInfo'] as String?,
      );
      StudentRegistryService.instance.updateStudent(updated);
      await StudentPersistenceService.instance.saveMedicalForStudent(
        updated,
        pushCloud: false,
      );
    }
  }

  Future<void> _pullGradeReports() async {
    final role = AuthService.currentUser?.roleKey;
    List<Map<String, dynamic>> rows;
    if (role == AuthService.roleStudent || role == AuthService.roleParent) {
      // RLS is own/linked-student only. Do not fall back to a class-wide read.
      rows = await _scopedStudentIdRead(AppCollections.gradeReports);
    } else if (role == AuthService.roleTeacher) {
      rows = await _scopedClassRead(AppCollections.gradeReports);
    } else {
      rows = await _schoolRead(AppCollections.gradeReports);
    }
    if (rows.isEmpty) return;

    final parsed = <StudentGradeReport>[];
    for (final map in rows) {
      try {
        parsed.add(StudentGradeReport.fromMap(map));
      } catch (_) {}
    }
    final visible = role == AuthService.roleStudent
        ? parsed.where(_gradeReportBelongsToSignedInStudent).toList()
        : parsed;
    if (visible.isNotEmpty) {
      SchoolDataService.instance.applyPersistedGradeReports(visible);
      await GradePersistenceService.instance.saveFromService(pushCloud: false);
    }
  }

  bool _gradeReportBelongsToSignedInStudent(StudentGradeReport report) {
    final ids = AuthService.activeLinkedStudentIds();
    if (ids.isEmpty) return false;
    return ids.any((id) => studentIdsMatch(id, report.studentId));
  }

  Future<void> _pullHomework() async {
    final rows = await _scopedClassRead(AppCollections.homework);
    if (rows.isEmpty) return;

    final parsed = <HomeworkItem>[];
    for (final map in rows) {
      try {
        parsed.add(HomeworkItemPersistence.fromMap(map));
      } catch (_) {}
    }
    if (parsed.isNotEmpty) {
      SchoolDataService.instance.applyPersistedHomework(parsed);
      await HomeworkPersistenceService.instance.saveFromService(
        pushCloud: false,
      );
    }
  }

  Future<void> _pullLearningMaterials() async {
    final rows = await _scopedClassRead(AppCollections.learningMaterials);
    if (rows.isNotEmpty) {
      final parsed = <LearningMaterialItem>[];
      for (final map in rows) {
        try {
          parsed.add(LearningMaterialItemPersistence.fromMap(map));
        } catch (_) {}
      }
      if (parsed.isNotEmpty) {
        SchoolDataService.instance.applyPersistedLearningMaterials(parsed);
        await LearningMaterialsPersistenceService.instance.saveFromService(
          pushCloud: false,
        );
      }
    }
    SchoolDataService.instance.ensureSampleLearningMaterials();
  }

  Future<void> _pullGradeAuditLog() async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleParent || role == AuthService.roleStudent) {
      return;
    }
    final rows = role == AuthService.roleTeacher
        ? await _scopedClassRead(AppCollections.gradeAuditLog)
        : await _schoolRead(AppCollections.gradeAuditLog);
    if (rows.isEmpty) return;

    final parsed = <GradeAuditEntry>[];
    for (final map in rows) {
      try {
        parsed.add(GradeAuditEntry.fromMap(map));
      } catch (_) {}
    }
    if (parsed.isNotEmpty) {
      GradeAuditService.instance.applyPersistedEntries(parsed);
      await GradeAuditPersistenceService.instance.saveFromService(
        pushCloud: false,
      );
    }
  }

  Future<void> _pullDailyActivities() async {
    final role = AuthService.currentUser?.roleKey;
    final rows = role == AuthService.roleTeacher
        ? await _scopedClassRead(AppCollections.dailyActivities)
        : await _scopedStudentIdRead(AppCollections.dailyActivities);
    if (rows.isEmpty) return;

    final parsed = <DailyActivityReport>[];
    for (final map in rows) {
      try {
        parsed.add(DailyActivityReport.fromMap(map));
      } catch (_) {}
    }
    if (parsed.isNotEmpty) {
      SchoolDataService.instance.applyPersistedDailyActivities(parsed);
      await DailyActivityPersistenceService.instance.saveFromService(
        pushCloud: false,
      );
    }
  }

  Future<void> _pullConversations() async {
    // Parent visibility is enforced by RLS (`app_doc_parent_conversation_visible`)
    // and then again by MessagingAccessService.canView. Do not pre-filter by
    // linkedStudentIds — username-only threads (and empty linked-student arrays)
    // would never download, so parents would never see teacher messages.
    final rows = await _schoolRead(AppCollections.conversations);
    if (rows.isEmpty) return;

    final parsed = <Conversation>[];
    for (final map in rows) {
      try {
        parsed.add(ConversationDocument.fromMap(map).toConversation());
      } catch (_) {}
    }
    if (parsed.isNotEmpty) {
      SchoolDataService.instance.applyPersistedConversations(parsed);
      await MessagePersistenceService.instance.saveFromService(
        pushCloud: false,
      );
    }
  }

  static String _gradeDocId(StudentGradeReport report) =>
      _gradeDocIdFromMap(report.toMap());

  static String _gradeDocIdFromMap(Map<String, dynamic> map) {
    final studentId = (map['studentId'] as String? ?? '').trim();
    final studentName = (map['studentName'] as String? ?? '').trim();
    final className = map['className'] as String? ?? '';
    final term = map['term'] as String? ?? '';
    final who = studentId.isNotEmpty ? studentId : studentName;
    return '${who}_${className}_$term'.replaceAll(
      RegExp(r'[^a-zA-Z0-9_-]'),
      '_',
    );
  }

  // —— Push: school content ——

  Future<void> pushAllSchoolContent() async {
    await pushAllFees();
    await pushAllCalendarEvents();
    await pushAllGalleryPosts();
    await pushAllQrScans();
    await pushAllAnnouncements();
    await pushAllAttendanceSessions();
    await pushAllClassTimetables();
  }

  Future<void> pushAllFees() async {
    final fees = SchoolDataService.instance.feesForCloudPush();
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.fees,
        items: fees.map(AppDataMaps.feeToMap).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  Future<void> pushAllCalendarEvents() async {
    final events = SchoolDataService.instance.calendarSnapshot();
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.calendarEvents,
        items: events.map(AppDataMaps.calendarEventToMap).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  Future<void> pushAllGalleryPosts() async {
    final posts = _teacherWritableByClass(
      SchoolDataService.instance.galleryForSchool(),
      (post) => post.className,
    );
    if (posts.isEmpty) return;
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.galleryPosts,
        items: posts.map(AppDataMaps.galleryPostToMap).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  Future<void> pushGalleryPost(GalleryPost post) async {
    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.galleryPosts,
        docId: post.id,
        data: AppDataMaps.galleryPostToMap(post),
      ),
    );
  }

  Future<void> pushAllQrScans() async {
    final scans = SchoolDataService.instance.qrScanSnapshot();
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.qrScans,
        items: scans.map(AppDataMaps.qrScanToMap).toList(),
        docIdFor: (item) =>
            AppDataMaps.qrScanDocId(AppDataMaps.qrScanFromMap(item)),
      ),
    );
  }

  Future<void> pushAllAnnouncements() async {
    final items = SchoolDataService.instance.getAnnouncements();
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.announcements,
        items: items.map(AppDataMaps.announcementToMap).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  Future<void> pushAttendanceSession(AttendanceSession session) async {
    if (DemoContent.isRealSchool(AuthService.activeSchoolId) &&
        DemoContent.isSampleAttendance(
          className: session.className,
          conductedBy: session.conductedBy,
          studentNames: session.entries.map((entry) => entry.studentName),
        )) {
      return;
    }
    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.attendanceSessions,
        docId: AppDataMaps.attendanceDocId(session),
        data: AppDataMaps.attendanceSessionToMap(session),
      ),
    );
  }

  Future<void> pushAllAttendanceSessions() async {
    final real = DemoContent.isRealSchool(AuthService.activeSchoolId);
    final sessions = _teacherWritableByClass(
      SchoolDataService.instance.attendanceSnapshot().where((session) {
        if (!real) return true;
        return !DemoContent.isSampleAttendance(
          className: session.className,
          conductedBy: session.conductedBy,
          studentNames: session.entries.map((entry) => entry.studentName),
        );
      }).toList(),
      (session) => session.className,
    );
    if (sessions.isEmpty) return;
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.attendanceSessions,
        items: sessions.map(AppDataMaps.attendanceSessionToMap).toList(),
        docIdFor: (item) => AppDataMaps.attendanceDocId(
          AppDataMaps.attendanceSessionFromMap(item),
        ),
      ),
    );
  }

  Future<void> pushAllClassTimetables() async {
    final timetables = _writableClassTimetables(
      TimetableService.instance.allPersistedTimetables(),
    );
    if (timetables.isEmpty) return;
    final jwtClasses = SchoolAuthCloudService.accessTokenClassNames();
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.classTimetables,
        items: [
          for (final timetable in timetables)
            _classTimetableCloudMap(timetable, jwtClasses),
        ],
        docIdFor: (item) =>
            _classTimetableDocId(item['className'] as String? ?? ''),
      ),
    );
  }

  /// Publish one homeroom save without dumping every in-memory default week.
  Future<void> pushClassTimetable(
    ClassTimetable timetable, {
    bool requireCloud = false,
  }) async {
    final jwtClasses = SchoolAuthCloudService.accessTokenClassNames();
    final payload = _classTimetableCloudMap(timetable, [
      ...jwtClasses,
      ...AuthService.accessClassNamesForSync(),
      ...AuthService.cloudAssignedClassNames,
    ]);
    final docId = _classTimetableDocId(timetable.className);
    await _pushSafe(() async {
      final viaFn = await SchoolAuthCloudService.instance.upsertClassTimetable(
        docId: docId,
        record: payload,
      );
      if (viaFn.ok) return;
      await _crud.createOrUpdate(
        collection: AppCollections.classTimetables,
        docId: docId,
        data: payload,
      );
    }, rethrowOnError: requireCloud, immediate: true);
  }

  List<ClassTimetable> _writableClassTimetables(List<ClassTimetable> items) {
    return teacherWritableByClass(
      items: items,
      classNameOf: (item) => item.className,
      roleKey: AuthService.currentUser?.roleKey,
      mayWriteAllSchool: AuthService.mayReadAllSchoolData,
      assignedClasses: [
        ...AuthService.accessClassNamesForSync(),
        ...AuthService.cloudAssignedClassNames,
        ...SchoolAuthCloudService.accessTokenClassNames(),
      ],
    );
  }

  /// Compact `5A` and roster `Grade 5A` must share one `app_documents` row.
  static String _classTimetableDocId(String className) {
    final aliases = StudentRegistryService.classNameQueryValues(className);
    var pick = className.trim();
    final gradeCompact = RegExp(
      r'^Grade\s+\d+[A-Za-z]',
      caseSensitive: false,
    );
    for (final alias in aliases) {
      if (gradeCompact.hasMatch(alias) && !gradeCompact.hasMatch(pick)) {
        pick = alias;
      }
    }
    if (pick.isEmpty && aliases.isNotEmpty) pick = aliases.first;
    return pick.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  }

  /// SQL `app_doc_teacher_class_readable` is an exact JWT class-name match.
  /// Rewrite the payload to the token spelling when it is the same class.
  static Map<String, dynamic> _classTimetableCloudMap(
    ClassTimetable timetable,
    List<String> jwtClassNames,
  ) {
    final map = AppDataMaps.classTimetableToMap(timetable);
    final current = timetable.className.trim();
    if (current.isEmpty) return map;
    for (final assigned in jwtClassNames) {
      final name = assigned.trim();
      if (name.isEmpty) continue;
      if (name.toLowerCase() == current.toLowerCase()) return map;
    }
    for (final assigned in jwtClassNames) {
      final name = assigned.trim();
      if (name.isEmpty) continue;
      if (StudentRegistryService.classNamesMatch(name, current)) {
        map['className'] = name;
        return map;
      }
    }
    return map;
  }

  @visibleForTesting
  static String classTimetableDocIdForTest(String className) =>
      _classTimetableDocId(className);

  @visibleForTesting
  static Map<String, dynamic> classTimetableCloudMapForTest(
    ClassTimetable timetable, {
    List<String> jwtClassNames = const [],
  }) => _classTimetableCloudMap(timetable, jwtClassNames);

  Future<void> pushAllSchools({bool ignoreActiveFilter = false}) async {
    if (!shouldRunFullLocalPush(AuthService.currentUser?.roleKey)) {
      if (kDebugMode) {
        debugPrint(
          '[CloudAppStore] skip school_registry push — '
          'app_doc_teacher_may_write returns false for it',
        );
      }
      return;
    }
    var schools = SchoolRegistryService.instance.allSchoolsSnapshot();
    if (!ignoreActiveFilter) {
      final active = AuthService.activeSchoolId?.trim().toUpperCase();
      if (active != null && active.isNotEmpty) {
        schools = schools
            .where((s) => s.id.trim().toUpperCase() == active)
            .toList();
      }
    }
    if (schools.isEmpty) return;
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.schoolRegistry,
        items: schools
            .map((s) => {...AppDataMaps.schoolToMap(s), 'schoolId': s.id})
            .toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  /// Push one school registry doc with correct school_id (platform create).
  Future<void> pushSchool(SchoolRecord school) async {
    final id = school.id.trim().toUpperCase();
    if (id.isEmpty) return;
    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.schoolRegistry,
        docId: id,
        data: {...AppDataMaps.schoolToMap(school), 'id': id, 'schoolId': id},
        merge: true,
      ),
    );
  }

  Future<void> pushAllAuditEntries() async {
    final entries = PlatformAuditLogService.instance.allEntriesSnapshot();
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.platformAudit,
        items: entries.map(AppDataMaps.auditEntryToMap).toList(),
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  Future<void> deleteFee(String id) async {
    await _pushSafe(
      () => _crud.deleteDoc(collection: AppCollections.fees, docId: id),
    );
  }

  Future<void> deleteCalendarEvent(String id) async {
    await _pushSafe(
      () =>
          _crud.deleteDoc(collection: AppCollections.calendarEvents, docId: id),
    );
  }

  Future<void> deleteGalleryPost(String id) async {
    await _pushSafe(
      () => _crud.deleteDoc(collection: AppCollections.galleryPosts, docId: id),
    );
  }

  Future<void> deleteAnnouncement(String id) async {
    await _pushSafe(
      () =>
          _crud.deleteDoc(collection: AppCollections.announcements, docId: id),
    );
  }

  Future<void> deleteSchool(String schoolId) async {
    await _pushSafe(
      () => _crud.deleteDoc(
        collection: AppCollections.schoolRegistry,
        docId: schoolId,
      ),
    );
  }

  // —— Transport: scans, onboard state, bus GPS ——

  Future<void> pushTransportScan(TransportScanRecord scan) async {
    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.transportScans,
        docId: AppDataMaps.transportScanDocId(scan),
        data: AppDataMaps.transportScanToMap(scan),
      ),
    );
  }

  Future<void> pushTransportPassengerStatus({
    required String studentId,
    required String driverId,
    required TransportPassengerStatus status,
    required DateTime updatedAt,
    String? updatedBy,
  }) async {
    final id = studentId.trim().toUpperCase();
    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.transportPassengerStatus,
        docId: id,
        data: AppDataMaps.transportPassengerStatusToMap(
          studentId: id,
          driverId: driverId.trim().toUpperCase(),
          status: status,
          updatedAt: updatedAt,
          updatedBy: updatedBy,
        ),
      ),
    );
  }

  Future<void> pushBusPosition(BusLivePosition position) async {
    final id = position.driverId.trim().toUpperCase();
    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.busLivePositions,
        docId: id,
        data: AppDataMaps.busPositionToMap(position),
      ),
    );
  }

  Future<void> pushAppNotification(AppNotification notification) async {
    if (DemoContent.isRealSchool(AuthService.activeSchoolId) &&
        DemoContent.isSampleNotification(
          id: notification.id,
          fromName: notification.fromName,
          title: notification.title,
          body: notification.body,
        )) {
      return;
    }
    await _pushSafe(
      () => _crud.createOrUpdate(
        collection: AppCollections.appNotifications,
        docId: notification.id,
        data: AppDataMaps.appNotificationToMap(notification),
      ),
    );
  }

  Future<void> deleteAppNotification(String id) async {
    await _pushSafe(
      () => _crud.deleteDoc(
        collection: AppCollections.appNotifications,
        docId: id,
      ),
    );
  }

  Future<void> pullTransportStateIntoServices() async {
    if (!available) return;
    await _prepareCloudRead();
    await _pullTransportPassengerStatus();
    await _pullTransportScans();
    await _pullBusLivePositions();
    await _pullAppNotifications();
  }

  Future<void> _pullBusLivePositions() async {
    final rows = await _schoolRead(AppCollections.busLivePositions);
    for (final map in rows) {
      try {
        BusLiveLocationService.instance.applyCloudPosition(
          AppDataMaps.busPositionFromMap(map),
        );
      } catch (_) {}
    }
  }

  Future<void> _pullTransportPassengerStatus() async {
    final rows = await _scopedStudentIdRead(
      AppCollections.transportPassengerStatus,
    );
    for (final map in rows) {
      try {
        final studentId = (map['studentId'] as String? ?? '').toUpperCase();
        if (studentId.isEmpty) continue;
        final status = AppDataMaps.transportPassengerStatusFromName(
          map['status'] as String?,
        );
        TransportService.instance.applyCloudPassengerStatus(studentId, status);
      } catch (_) {}
    }
  }

  Future<void> _pullTransportScans() async {
    final rows = await _scopedStudentIdRead(AppCollections.transportScans);
    if (rows.isEmpty) return;
    final parsed = <TransportScanRecord>[];
    for (final map in rows) {
      try {
        parsed.add(AppDataMaps.transportScanFromMap(map));
      } catch (_) {}
    }
    if (parsed.isNotEmpty) {
      TransportService.instance.applyCloudScanHistory(parsed);
    }
  }

  Future<void> _pullAppNotifications() async {
    final rows = await _schoolRead(AppCollections.appNotifications);
    if (rows.isEmpty) return;
    final parsed = <AppNotification>[];
    for (final map in rows) {
      try {
        final item = AppDataMaps.appNotificationFromMap(map);
        if (!notificationSchoolMatchesViewer(item.schoolId)) continue;
        parsed.add(item);
      } catch (_) {}
    }
    if (parsed.isNotEmpty) {
      NotificationService.instance.applyCloudNotifications(parsed);
    }
  }

  // —— Pull: school content ——

  Future<void> _pullAnnouncements() async {
    final rows = await _schoolRead(AppCollections.announcements);
    if (rows.isEmpty) return;
    final parsed = rows.map(AppDataMaps.announcementFromMap).toList();
    var maxId = SchoolDataService.instance.announcementNextIdSnapshot();
    for (final a in parsed) {
      final n = int.tryParse(a.id);
      if (n != null && n >= maxId) maxId = n + 1;
    }
    SchoolDataService.instance.applyPersistedAnnouncements(
      parsed,
      nextId: maxId,
    );
    await SchoolContentPersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  Future<void> _pullAttendanceSessions() async {
    final rows = await _scopedClassRead(AppCollections.attendanceSessions);
    if (rows.isEmpty) return;
    final parsed = rows.map(AppDataMaps.attendanceSessionFromMap).toList();
    SchoolDataService.instance.applyPersistedAttendance(parsed);
    await SchoolContentPersistenceService.instance.saveAttendanceFromService(
      pushCloud: false,
    );
  }

  Future<void> _pullFees() async {
    final role = AuthService.currentUser?.roleKey;
    List<Map<String, dynamic>> rows;
    if (role == AuthService.roleParent) {
      rows = await _schoolRead(
        AppCollections.fees,
        whereInField: 'studentId',
        whereInValues: AuthService.activeLinkedStudentIds(),
      );
      if (rows.isEmpty && AuthService.cloudLinkedStudentNames.isNotEmpty) {
        rows = await _schoolRead(
          AppCollections.fees,
          whereInField: 'studentName',
          whereInValues: AuthService.cloudLinkedStudentNames,
        );
      }
    } else if (role == AuthService.roleTeacher) {
      rows = await _scopedClassRead(AppCollections.fees);
    } else {
      rows = await _schoolRead(AppCollections.fees);
    }
    if (rows.isEmpty) return;
    final parsed = rows.map(AppDataMaps.feeFromMap).toList();
    SchoolDataService.instance.applyPersistedFees(parsed);
    await SchoolContentPersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  Future<void> _pullCalendarEvents() async {
    final rows = await _schoolRead(AppCollections.calendarEvents);
    if (rows.isEmpty) return;
    final parsed = rows.map(AppDataMaps.calendarEventFromMap).toList();
    var maxId = SchoolDataService.instance.calendarNextIdSnapshot();
    for (final e in parsed) {
      final n = int.tryParse(e.id.replaceAll(RegExp(r'\D'), ''));
      if (n != null && n >= maxId) maxId = n + 1;
    }
    SchoolDataService.instance.applyPersistedCalendar(parsed, nextId: maxId);
    await SchoolContentPersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  Future<void> _pullClassTimetables() async {
    final rows = await _scopedClassRead(AppCollections.classTimetables);
    if (rows.isEmpty) return;
    final parsed = <ClassTimetable>[];
    for (final map in rows) {
      try {
        parsed.add(AppDataMaps.classTimetableFromMap(map));
      } catch (_) {}
    }
    if (parsed.isEmpty) return;
    TimetableService.instance.applyPersistedTimetables(parsed);
    await TimetablePersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  Future<void> _pullGalleryPosts() async {
    final rows = await _schoolRead(AppCollections.galleryPosts);
    if (rows.isEmpty) return;
    final parsed = rows.map(AppDataMaps.galleryPostFromMap).toList();
    SchoolDataService.instance.applyPersistedGallery(parsed);
    await SchoolContentPersistenceService.instance.saveGalleryFromService(
      pushCloud: false,
    );
  }

  Future<void> _pullQrScans() async {
    final rows = await _schoolRead(AppCollections.qrScans);
    if (rows.isEmpty) return;
    final parsed = rows.map(AppDataMaps.qrScanFromMap).toList();
    SchoolDataService.instance.applyPersistedQrScans(parsed);
    await SchoolContentPersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  Future<void> _pullSchoolRegistry() async {
    final sid = AuthService.activeSchoolId?.trim();
    if (sid == null || sid.isEmpty) return;
    final map = await _crud.readDoc(
      collection: AppCollections.schoolRegistry,
      docId: sid,
    );
    if (map == null) return;
    final parsed = AppDataMaps.schoolFromMap({
      ...map,
      'id': sid,
      '_docId': sid,
    });
    // Merge — never wipe the full multi-school registry used by platform console.
    SchoolRegistryService.instance.upsertSchool(parsed);
    await SchoolRegistryPersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  Future<void> _pullPlatformAudit() async {
    final rows = await _schoolRead(AppCollections.platformAudit);
    if (rows.isEmpty) return;
    final parsed = <PlatformAuditEntry>[];
    var maxId = PlatformAuditLogService.instance.nextIdSnapshot();
    for (final map in rows) {
      try {
        final entry = AppDataMaps.auditEntryFromMap(map);
        parsed.add(entry);
        final n = int.tryParse(entry.id.replaceAll('audit-', ''));
        if (n != null && n >= maxId) maxId = n + 1;
      } catch (_) {}
    }
    if (parsed.isNotEmpty) {
      PlatformAuditLogService.instance.applyPersistedEntries(
        parsed,
        nextId: maxId,
      );
      await PlatformAuditPersistenceService.instance.saveFromService(
        pushCloud: false,
      );
    }
  }

  Future<void> _pullInventory() async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleParent || role == AuthService.roleStudent) {
      return;
    }
    final itemRows = await _schoolRead(AppCollections.inventoryItems);
    final txnRows = await _schoolRead(AppCollections.stockTransactions);
    final issuedRows = await _schoolRead(AppCollections.studentIssuedItems);
    final classroomRows = await _schoolRead(AppCollections.classroomInventory);
    final assetRows = await _schoolRead(AppCollections.assets);
    final supplierRows = await _schoolRead(AppCollections.suppliers);
    final maintenanceRows = await _schoolRead(
      AppCollections.maintenanceReports,
    );

    if (itemRows.isEmpty &&
        txnRows.isEmpty &&
        issuedRows.isEmpty &&
        classroomRows.isEmpty &&
        assetRows.isEmpty &&
        supplierRows.isEmpty &&
        maintenanceRows.isEmpty) {
      return;
    }

    final items = <InventoryItem>[];
    for (final map in itemRows) {
      try {
        items.add(InventoryItem.fromMap(map));
      } catch (_) {}
    }
    final txns = <StockTransaction>[];
    for (final map in txnRows) {
      try {
        txns.add(StockTransaction.fromMap(map));
      } catch (_) {}
    }
    final issued = <StudentIssuedItem>[];
    for (final map in issuedRows) {
      try {
        issued.add(StudentIssuedItem.fromMap(map));
      } catch (_) {}
    }
    final classroom = <ClassroomInventoryEntry>[];
    for (final map in classroomRows) {
      try {
        classroom.add(ClassroomInventoryEntry.fromMap(map));
      } catch (_) {}
    }
    final assets = <SchoolAsset>[];
    for (final map in assetRows) {
      try {
        assets.add(SchoolAsset.fromMap(map));
      } catch (_) {}
    }
    final suppliers = <InventorySupplier>[];
    for (final map in supplierRows) {
      try {
        suppliers.add(InventorySupplier.fromMap(map));
      } catch (_) {}
    }
    final maintenance = <InventoryMaintenanceReport>[];
    for (final map in maintenanceRows) {
      try {
        maintenance.add(InventoryMaintenanceReport.fromMap(map));
      } catch (_) {}
    }

    InventoryService.instance.applyPersistedData(
      items: items,
      transactions: txns,
      studentIssued: issued,
      classroom: classroom,
      assets: assets,
      suppliers: suppliers,
      maintenance: maintenance,
    );
    await InventoryPersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  Future<void> _pullProcurement() async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleParent || role == AuthService.roleStudent) {
      return;
    }
    final purchaseRows = await _schoolRead(AppCollections.purchaseRequests);
    final issueRows = await _schoolRead(AppCollections.issueRequests);
    if (purchaseRows.isEmpty && issueRows.isEmpty) return;

    final purchases = <PurchaseRequest>[];
    for (final map in purchaseRows) {
      try {
        purchases.add(PurchaseRequest.fromMap(map));
      } catch (_) {}
    }
    final issues = <IssueRequest>[];
    for (final map in issueRows) {
      try {
        issues.add(IssueRequest.fromMap(map));
      } catch (_) {}
    }
    ProcurementService.instance.mergeCloudForActiveSchool(
      purchases: purchases,
      issues: issues,
    );
    await ProcurementPersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  Future<void> _pullDisciplineCases() async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleStudent || role == AuthService.roleDriver) {
      return;
    }
    final rows = role == AuthService.roleParent
        ? await _scopedStudentIdRead(AppCollections.disciplineCases)
        : await _schoolRead(AppCollections.disciplineCases);
    if (rows.isEmpty) return;
    final cases = <DisciplineCase>[];
    for (final map in rows) {
      try {
        cases.add(DisciplineCase.fromMap(map));
      } catch (_) {}
    }
    if (cases.isEmpty) return;
    DisciplineService.instance.applyPersistedData(cases, merge: true);
    await DisciplinePersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  Future<void> _pullLeaveRequests() async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleStudent || role == AuthService.roleDriver) {
      return;
    }
    final rows = role == AuthService.roleParent
        ? await _scopedStudentIdRead(AppCollections.leaveRequests)
        : await _schoolRead(AppCollections.leaveRequests);
    if (rows.isEmpty) return;
    final requests = <LeaveRequest>[];
    for (final map in rows) {
      try {
        requests.add(LeaveRequest.fromMap(map));
      } catch (_) {}
    }
    if (requests.isEmpty) return;
    LeaveRequestService.instance.applyPersistedData(requests, merge: true);
    await LeaveRequestPersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  /// Admissions applications — staff/admin only.
  Future<void> _pullAdmissionApplications() async {
    final role = AuthService.currentUser?.roleKey;
    if (role != AuthService.roleAdmin && role != AuthService.roleTeacher) {
      return;
    }
    final rows = await _schoolRead(AppCollections.admissionApplications);
    if (rows.isEmpty) return;
    final items = <AdmissionApplication>[];
    for (final map in rows) {
      try {
        items.add(AdmissionApplication.fromMap(map));
      } catch (_) {}
    }
    if (items.isEmpty) return;
    AdmissionService.instance.applyPersistedData(items, merge: true);
    await AdmissionPersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  /// Exam bank, papers, and attempts. Students never download the vault or
  /// answer keys; they sit from published papers' sitting snapshots.
  Future<void> _pullExamBank() async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleParent || role == AuthService.roleDriver) {
      return;
    }
    final isStudent = role == AuthService.roleStudent;
    final questionRows = isStudent
        ? const <Map<String, dynamic>>[]
        : await _schoolRead(AppCollections.examQuestions);
    final paperRows = await _schoolRead(AppCollections.examPapers);
    final attemptRows = await _schoolRead(AppCollections.examAttempts);
    if (questionRows.isEmpty && paperRows.isEmpty && attemptRows.isEmpty) {
      if (isStudent) {
        ExamService.instance.applyPersistedData(
          questions: const <ExamQuestion>[],
          merge: true,
        );
      }
      return;
    }
    final questions = <ExamQuestion>[];
    for (final map in questionRows) {
      try {
        questions.add(ExamQuestion.fromMap(map));
      } catch (_) {}
    }
    final papers = <ExamPaper>[];
    for (final map in paperRows) {
      try {
        papers.add(ExamPaper.fromMap(map));
      } catch (_) {}
    }
    final attempts = <ExamAttempt>[];
    for (final map in attemptRows) {
      try {
        attempts.add(ExamAttempt.fromMap(map));
      } catch (_) {}
    }
    if (questions.isEmpty && papers.isEmpty && attempts.isEmpty) return;
    ExamService.instance.applyPersistedData(
      questions: isStudent ? const <ExamQuestion>[] : (questions.isEmpty ? null : questions),
      papers: papers.isEmpty ? null : papers,
      attempts: attempts.isEmpty ? null : attempts,
      merge: true,
    );
    await ExamPersistenceService.instance.saveFromService(pushCloud: false);
  }

  Future<void> _pullLessonPlans() async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleDriver) {
      return;
    }
    final rows = await _scopedClassRead(AppCollections.lessonPlans);
    if (rows.isEmpty) return;
    final plans = <LessonPlan>[];
    for (final map in rows) {
      try {
        plans.add(LessonPlan.fromMap(map));
      } catch (_) {}
    }
    if (plans.isEmpty) return;
    LessonPlanService.instance.applyPersistedData(plans, merge: true);
    await LessonPlanPersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  /// Curriculum office. Students/parents receive published units + own
  /// feedback only — never reviews, evaluations, or meeting notes.
  Future<void> _pullCurriculumOffice() async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleDriver) return;
    final unitRows = await _schoolRead(AppCollections.curriculumUnits);
    final feedbackRows = await _schoolRead(AppCollections.curriculumFeedback);
    final publicReader =
        role == AuthService.roleStudent || role == AuthService.roleParent;
    final reviewRows = publicReader
        ? const <Map<String, dynamic>>[]
        : await _schoolRead(AppCollections.lessonPlanReviews);
    final evalRows = publicReader
        ? const <Map<String, dynamic>>[]
        : await _schoolRead(AppCollections.teacherEvaluations);
    final meetingRows = publicReader
        ? const <Map<String, dynamic>>[]
        : await _schoolRead(AppCollections.academicMeetings);
    if (unitRows.isEmpty &&
        feedbackRows.isEmpty &&
        reviewRows.isEmpty &&
        evalRows.isEmpty &&
        meetingRows.isEmpty) {
      return;
    }
    final units = <CurriculumUnit>[];
    for (final map in unitRows) {
      try {
        units.add(CurriculumUnit.fromMap(map));
      } catch (_) {}
    }
    final feedback = <CurriculumFeedback>[];
    for (final map in feedbackRows) {
      try {
        feedback.add(CurriculumFeedback.fromMap(map));
      } catch (_) {}
    }
    final reviews = <LessonPlanReview>[];
    for (final map in reviewRows) {
      try {
        reviews.add(LessonPlanReview.fromMap(map));
      } catch (_) {}
    }
    final evals = <TeacherEvaluation>[];
    for (final map in evalRows) {
      try {
        evals.add(TeacherEvaluation.fromMap(map));
      } catch (_) {}
    }
    final meetings = <AcademicMeeting>[];
    for (final map in meetingRows) {
      try {
        meetings.add(AcademicMeeting.fromMap(map));
      } catch (_) {}
    }
    if (units.isEmpty &&
        feedback.isEmpty &&
        reviews.isEmpty &&
        evals.isEmpty &&
        meetings.isEmpty) {
      return;
    }
    CurriculumService.instance.applyPersistedData(
      units: units.isEmpty ? null : units,
      feedback: feedback.isEmpty ? null : feedback,
      reviews: publicReader ? const [] : (reviews.isEmpty ? null : reviews),
      evaluations: publicReader ? const [] : (evals.isEmpty ? null : evals),
      meetings: publicReader ? const [] : (meetings.isEmpty ? null : meetings),
      merge: true,
    );
    await CurriculumPersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  /// Staff write care files via writeBatch. Parents/students file
  /// [support_requests] through school-upsert-registry. Safeguarding never
  /// leaves the care-leadership desk.
  Future<void> pushAllStudentSupport() async {
    final svc = StudentSupportService.instance;
    final role = AuthService.currentUser?.roleKey;
    final publicReader =
        role == AuthService.roleStudent || role == AuthService.roleParent;
    if (!publicReader) {
      Future<void> pushStaff(
        String collection,
        List<Map<String, dynamic>> items,
      ) async {
        if (items.isEmpty) return;
        await _pushSafe(
          () => _crud.writeBatch(
            collection: collection,
            items: items,
            docIdFor: (item) => item['id'] as String,
          ),
        );
      }

      await pushStaff(AppCollections.healthRecords, svc.healthMaps());
      await pushStaff(AppCollections.counselingRecords, svc.counselingMaps());
      await pushStaff(AppCollections.iepPlans, svc.iepMaps());
      await pushStaff(AppCollections.collegeGuidance, svc.collegeMaps());
      await pushStaff(AppCollections.studentDocuments, svc.documentMaps());
      await pushStaff(AppCollections.medicationStock, svc.medicationMaps());
      await pushStaff(AppCollections.selObservations, svc.selMaps());
      if (role == AuthService.roleAdmin || role == AuthService.roleTeacher) {
        await pushStaff(
          AppCollections.safeguardingCases,
          svc.safeguardingMaps(),
        );
      }
    }
    final requests = svc.requestMaps();
    if (requests.isEmpty) return;
    await _pushSafe(() async {
      final result = await SchoolAuthCloudService.instance.upsertRegistryBatch(
        collection: AppCollections.supportRequests,
        records: requests,
      );
      if (!result.ok) {
        throw StateError(
          result.errorMessage ?? 'Student-support request sync failed.',
        );
      }
    });
  }

  /// Health / counseling / IEP / college / requests. Child-protection files
  /// are never pulled for parents, students, or drivers.
  Future<void> _pullStudentSupport() async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleDriver) return;

    final parent = role == AuthService.roleParent;
    final student = role == AuthService.roleStudent;
    final publicReader = parent || student;

    final healthRows = student
        ? const <Map<String, dynamic>>[]
        : await _schoolRead(AppCollections.healthRecords);
    final counselingRows = student
        ? const <Map<String, dynamic>>[]
        : await _schoolRead(AppCollections.counselingRecords);
    final iepRows = student
        ? const <Map<String, dynamic>>[]
        : await _schoolRead(AppCollections.iepPlans);
    final collegeRows = await _schoolRead(AppCollections.collegeGuidance);
    final requestRows = await _schoolRead(AppCollections.supportRequests);
    final safeguardingRows = publicReader
        ? const <Map<String, dynamic>>[]
        : await _schoolRead(AppCollections.safeguardingCases);
    final documentRows = await _schoolRead(AppCollections.studentDocuments);
    final medRows = publicReader
        ? const <Map<String, dynamic>>[]
        : await _schoolRead(AppCollections.medicationStock);
    final selRows = student
        ? const <Map<String, dynamic>>[]
        : await _schoolRead(AppCollections.selObservations);

    if (healthRows.isEmpty &&
        counselingRows.isEmpty &&
        iepRows.isEmpty &&
        collegeRows.isEmpty &&
        requestRows.isEmpty &&
        safeguardingRows.isEmpty &&
        documentRows.isEmpty &&
        medRows.isEmpty &&
        selRows.isEmpty) {
      return;
    }

    final health = <HealthRecord>[];
    for (final map in healthRows) {
      try {
        health.add(HealthRecord.fromMap(map));
      } catch (_) {}
    }
    final counseling = <CounselingRecord>[];
    for (final map in counselingRows) {
      try {
        counseling.add(CounselingRecord.fromMap(map));
      } catch (_) {}
    }
    final iep = <IepPlan>[];
    for (final map in iepRows) {
      try {
        iep.add(IepPlan.fromMap(map));
      } catch (_) {}
    }
    final college = <CollegeGuidancePlan>[];
    for (final map in collegeRows) {
      try {
        college.add(CollegeGuidancePlan.fromMap(map));
      } catch (_) {}
    }
    final requests = <SupportRequest>[];
    for (final map in requestRows) {
      try {
        requests.add(SupportRequest.fromMap(map));
      } catch (_) {}
    }
    final safeguarding = <SafeguardingCase>[];
    for (final map in safeguardingRows) {
      try {
        safeguarding.add(SafeguardingCase.fromMap(map));
      } catch (_) {}
    }
    final documents = <StudentDocument>[];
    for (final map in documentRows) {
      try {
        documents.add(StudentDocument.fromMap(map));
      } catch (_) {}
    }
    final meds = <MedicationStockItem>[];
    for (final map in medRows) {
      try {
        meds.add(MedicationStockItem.fromMap(map));
      } catch (_) {}
    }
    final sel = <SelObservation>[];
    for (final map in selRows) {
      try {
        sel.add(SelObservation.fromMap(map));
      } catch (_) {}
    }

    if (health.isEmpty &&
        counseling.isEmpty &&
        iep.isEmpty &&
        college.isEmpty &&
        requests.isEmpty &&
        safeguarding.isEmpty &&
        documents.isEmpty &&
        meds.isEmpty &&
        sel.isEmpty) {
      return;
    }

    StudentSupportService.instance.applyPersistedData(
      health: health.isEmpty ? null : health,
      counseling: counseling.isEmpty ? null : counseling,
      iep: iep.isEmpty ? null : iep,
      college: college.isEmpty ? null : college,
      requests: requests.isEmpty ? null : requests,
      safeguarding: publicReader
          ? const []
          : (safeguarding.isEmpty ? null : safeguarding),
      documents: documents.isEmpty ? null : documents,
      medication: publicReader ? const [] : (meds.isEmpty ? null : meds),
      sel: student ? const [] : (sel.isEmpty ? null : sel),
      merge: true,
    );
    await StudentSupportPersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  /// Staff write clubs / internships / meetings. Memberships, scholarships,
  /// and grievances use upsert so students and parents can apply.
  Future<void> pushAllDosa() async {
    final svc = DosaService.instance;
    final role = AuthService.currentUser?.roleKey;
    final publicReader =
        role == AuthService.roleStudent || role == AuthService.roleParent;
    if (!publicReader) {
      Future<void> pushStaff(
        String collection,
        List<Map<String, dynamic>> items,
      ) async {
        if (items.isEmpty) return;
        await _pushSafe(
          () => _crud.writeBatch(
            collection: collection,
            items: items,
            docIdFor: (item) => item['id'] as String,
          ),
        );
      }

      await pushStaff(AppCollections.extracurricularClubs, svc.clubMaps());
      await pushStaff(AppCollections.internships, svc.internshipMaps());
      await pushStaff(AppCollections.dosaMeetings, svc.meetingMaps());
      await pushStaff(AppCollections.leadershipTasks, svc.leadershipTaskMaps());
    }

    Future<void> upsertPublic(
      String collection,
      List<Map<String, dynamic>> items,
    ) async {
      if (items.isEmpty) return;
      await _pushSafe(() async {
        final result = await SchoolAuthCloudService.instance
            .upsertRegistryBatch(collection: collection, records: items);
        if (!result.ok) {
          throw StateError(
            result.errorMessage ?? 'Student-program sync failed.',
          );
        }
      });
    }

    await upsertPublic(AppCollections.clubMemberships, svc.membershipMaps());
    await upsertPublic(AppCollections.scholarships, svc.scholarshipMaps());
    await upsertPublic(AppCollections.grievances, svc.grievanceMaps());
  }

  Future<void> _pullDosa() async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleDriver) return;

    final clubRows = await _schoolRead(AppCollections.extracurricularClubs);
    final membershipRows = await _schoolRead(AppCollections.clubMemberships);
    final scholarshipRows = await _schoolRead(AppCollections.scholarships);
    final grievanceRows = await _schoolRead(AppCollections.grievances);
    final internshipRows = await _schoolRead(AppCollections.internships);
    final meetingRows = await _schoolRead(AppCollections.dosaMeetings);
    final taskRows =
        role == AuthService.roleStudent || role == AuthService.roleParent
        ? const <Map<String, dynamic>>[]
        : await _schoolRead(AppCollections.leadershipTasks);

    if (clubRows.isEmpty &&
        membershipRows.isEmpty &&
        scholarshipRows.isEmpty &&
        grievanceRows.isEmpty &&
        internshipRows.isEmpty &&
        meetingRows.isEmpty &&
        taskRows.isEmpty) {
      return;
    }

    final clubs = <ExtracurricularClub>[];
    for (final map in clubRows) {
      try {
        clubs.add(ExtracurricularClub.fromMap(map));
      } catch (_) {}
    }
    final memberships = <ClubMembership>[];
    for (final map in membershipRows) {
      try {
        memberships.add(ClubMembership.fromMap(map));
      } catch (_) {}
    }
    final scholarships = <ScholarshipRecord>[];
    for (final map in scholarshipRows) {
      try {
        scholarships.add(ScholarshipRecord.fromMap(map));
      } catch (_) {}
    }
    final grievances = <Grievance>[];
    for (final map in grievanceRows) {
      try {
        grievances.add(Grievance.fromMap(map));
      } catch (_) {}
    }
    final internships = <Internship>[];
    for (final map in internshipRows) {
      try {
        internships.add(Internship.fromMap(map));
      } catch (_) {}
    }
    final meetings = <DosaMeeting>[];
    for (final map in meetingRows) {
      try {
        meetings.add(DosaMeeting.fromMap(map));
      } catch (_) {}
    }
    final tasks = <LeadershipTask>[];
    for (final map in taskRows) {
      try {
        tasks.add(LeadershipTask.fromMap(map));
      } catch (_) {}
    }

    if (clubs.isEmpty &&
        memberships.isEmpty &&
        scholarships.isEmpty &&
        grievances.isEmpty &&
        internships.isEmpty &&
        meetings.isEmpty &&
        tasks.isEmpty) {
      return;
    }

    DosaService.instance.applyPersistedData(
      clubs: clubs.isEmpty ? null : clubs,
      memberships: memberships.isEmpty ? null : memberships,
      scholarships: scholarships.isEmpty ? null : scholarships,
      grievances: grievances.isEmpty ? null : grievances,
      internships: internships.isEmpty ? null : internships,
      meetings: meetings.isEmpty ? null : meetings,
      leadershipTasks: tasks.isEmpty ? null : tasks,
      merge: true,
    );
    await DosaPersistenceService.instance.saveFromService(pushCloud: false);
  }

  /// Staff write observations / audits / surveys / research. Responses upsert
  /// so parents, students, and teachers can submit.
  Future<void> pushAllQaMonitor() async {
    final svc = QaMonitorService.instance;
    final role = AuthService.currentUser?.roleKey;
    final publicReader =
        role == AuthService.roleStudent || role == AuthService.roleParent;
    if (!publicReader) {
      Future<void> pushStaff(
        String collection,
        List<Map<String, dynamic>> items,
      ) async {
        if (items.isEmpty) return;
        await _pushSafe(
          () => _crud.writeBatch(
            collection: collection,
            items: items,
            docIdFor: (item) => item['id'] as String,
          ),
        );
      }

      await pushStaff(
        AppCollections.teachingObservations,
        svc.observationMaps(),
      );
      await pushStaff(AppCollections.academicAudits, svc.auditMaps());
      await pushStaff(AppCollections.qaSurveys, svc.surveyMaps());
      await pushStaff(AppCollections.actionResearch, svc.researchMaps());
    }

    if (svc.responseMaps().isEmpty) return;
    await _pushSafe(() async {
      final result = await SchoolAuthCloudService.instance.upsertRegistryBatch(
        collection: AppCollections.qaSurveyResponses,
        records: svc.responseMaps(),
      );
      if (!result.ok) {
        throw StateError(result.errorMessage ?? 'Survey response sync failed.');
      }
    });
  }

  Future<void> _pullQaMonitor() async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleDriver) return;

    final observationRows = await _schoolRead(
      AppCollections.teachingObservations,
    );
    final auditRows = await _schoolRead(AppCollections.academicAudits);
    final surveyRows = await _schoolRead(AppCollections.qaSurveys);
    final responseRows = await _schoolRead(AppCollections.qaSurveyResponses);
    final researchRows = await _schoolRead(AppCollections.actionResearch);

    if (observationRows.isEmpty &&
        auditRows.isEmpty &&
        surveyRows.isEmpty &&
        responseRows.isEmpty &&
        researchRows.isEmpty) {
      return;
    }

    final observations = <TeachingObservation>[];
    for (final map in observationRows) {
      try {
        observations.add(TeachingObservation.fromMap(map));
      } catch (_) {}
    }
    final audits = <AcademicAudit>[];
    for (final map in auditRows) {
      try {
        audits.add(AcademicAudit.fromMap(map));
      } catch (_) {}
    }
    final surveys = <QaSurvey>[];
    for (final map in surveyRows) {
      try {
        surveys.add(QaSurvey.fromMap(map));
      } catch (_) {}
    }
    final responses = <QaSurveyResponse>[];
    for (final map in responseRows) {
      try {
        responses.add(QaSurveyResponse.fromMap(map));
      } catch (_) {}
    }
    final research = <ActionResearch>[];
    for (final map in researchRows) {
      try {
        research.add(ActionResearch.fromMap(map));
      } catch (_) {}
    }

    if (observations.isEmpty &&
        audits.isEmpty &&
        surveys.isEmpty &&
        responses.isEmpty &&
        research.isEmpty) {
      return;
    }

    QaMonitorService.instance.applyPersistedData(
      observations: observations.isEmpty ? null : observations,
      audits: audits.isEmpty ? null : audits,
      surveys: surveys.isEmpty ? null : surveys,
      responses: responses.isEmpty ? null : responses,
      research: research.isEmpty ? null : research,
      merge: true,
    );
    await QaMonitorPersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  /// MFA enrollments only — login awaits this before the authenticator prompt.
  Future<void> pullGoLiveMfa() => _pullGoLive(mfaOnly: true);

  /// MFA, consents, data-rights, school backup meta.
  Future<void> pullGoLive() => _pullGoLive();

  Future<void> pushAllGoLive() async {
    final svc = GoliveService.instance;
    final role = AuthService.currentUser?.roleKey;
    final publicReader =
        role == AuthService.roleStudent || role == AuthService.roleParent;

    Future<void> upsert(
      String collection,
      List<Map<String, dynamic>> items,
    ) async {
      if (items.isEmpty) return;
      await _pushSafe(() async {
        final result = await SchoolAuthCloudService.instance
            .upsertRegistryBatch(collection: collection, records: items);
        if (!result.ok) {
          throw StateError(result.errorMessage ?? 'Go-live sync failed.');
        }
      });
    }

    await upsert(AppCollections.mfaEnrollments, svc.mfaMaps(cloud: true));
    await upsert(AppCollections.privacyConsents, svc.consentMaps());
    await upsert(AppCollections.dataRightsRequests, svc.rightsMaps());

    if (publicReader) return;
    final backups = svc.backupMaps();
    if (backups.isNotEmpty) {
      await _pushSafe(
        () => _crud.writeBatch(
          collection: AppCollections.schoolBackups,
          items: backups,
          docIdFor: (item) => item['id'] as String,
        ),
      );
    }
    final policies = svc.policyMaps();
    if (policies.isNotEmpty && svc.canManageDesk) {
      await _pushSafe(
        () => _crud.writeBatch(
          collection: AppCollections.mfaPolicies,
          items: policies,
          docIdFor: (item) => item['id'] as String,
        ),
      );
    }
    final signOffs = svc.signOffMaps();
    if (signOffs.isEmpty) return;
    await _pushSafe(
      () => _crud.writeBatch(
        collection: AppCollections.goliveSignoffs,
        items: signOffs,
        docIdFor: (item) => item['id'] as String,
      ),
    );
  }

  Future<void> _pullGoLive({bool mfaOnly = false}) async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleDriver) return;
    final generation = AuthService.sessionGeneration;
    final publicReader =
        role == AuthService.roleParent || role == AuthService.roleStudent;

    final mfaFuture = _schoolRead(AppCollections.mfaEnrollments);
    final List<Map<String, dynamic>> mfaRows;
    final List<Map<String, dynamic>> consentRows;
    final List<Map<String, dynamic>> rightsRows;
    final List<Map<String, dynamic>> backupRows;
    final List<Map<String, dynamic>> policyRows;
    final List<Map<String, dynamic>> signOffRows;

    if (mfaOnly) {
      mfaRows = await mfaFuture;
      consentRows = const [];
      rightsRows = const [];
      backupRows = const [];
      policyRows = const [];
      signOffRows = const [];
    } else {
      final policyFuture = publicReader
          ? Future.value(const <Map<String, dynamic>>[])
          : _schoolRead(AppCollections.mfaPolicies);
      final backupFuture = publicReader
          ? Future.value(const <Map<String, dynamic>>[])
          : _schoolRead(AppCollections.schoolBackups);
      final signOffFuture = publicReader
          ? Future.value(const <Map<String, dynamic>>[])
          : _schoolRead(AppCollections.goliveSignoffs);
      final rows = await Future.wait([
        mfaFuture,
        _schoolRead(AppCollections.privacyConsents),
        _schoolRead(AppCollections.dataRightsRequests),
        backupFuture,
        policyFuture,
        signOffFuture,
      ]);
      mfaRows = rows[0];
      consentRows = rows[1];
      rightsRows = rows[2];
      backupRows = rows[3];
      policyRows = rows[4];
      signOffRows = rows[5];
    }

    if (!AuthService.isLiveGeneration(generation)) return;

    if (mfaRows.isEmpty &&
        consentRows.isEmpty &&
        rightsRows.isEmpty &&
        backupRows.isEmpty &&
        policyRows.isEmpty &&
        signOffRows.isEmpty) {
      return;
    }

    final enrollments = <MfaEnrollment>[];
    for (final map in mfaRows) {
      try {
        enrollments.add(MfaEnrollment.fromMap(map));
      } catch (_) {}
    }
    final consents = <PrivacyConsent>[];
    for (final map in consentRows) {
      try {
        consents.add(PrivacyConsent.fromMap(map));
      } catch (_) {}
    }
    final rights = <DataRightsRequest>[];
    for (final map in rightsRows) {
      try {
        rights.add(DataRightsRequest.fromMap(map));
      } catch (_) {}
    }
    final backups = <SchoolBackupRecord>[];
    for (final map in backupRows) {
      try {
        backups.add(SchoolBackupRecord.fromMap(map));
      } catch (_) {}
    }
    final policies = <MfaLeadershipPolicy>[];
    for (final map in policyRows) {
      try {
        policies.add(MfaLeadershipPolicy.fromMap(map));
      } catch (_) {}
    }
    final signOffs = <GoLiveSignOff>[];
    for (final map in signOffRows) {
      try {
        signOffs.add(GoLiveSignOff.fromMap(map));
      } catch (_) {}
    }

    if (enrollments.isEmpty &&
        consents.isEmpty &&
        rights.isEmpty &&
        backups.isEmpty &&
        policies.isEmpty &&
        signOffs.isEmpty) {
      return;
    }

    GoliveService.instance.applyPersistedData(
      enrollments: enrollments.isEmpty ? null : enrollments,
      consents: consents.isEmpty ? null : consents,
      rights: rights.isEmpty ? null : rights,
      backups: backups.isEmpty ? null : backups,
      policies: policies.isEmpty ? null : policies,
      signOffs: signOffs.isEmpty ? null : signOffs,
      merge: true,
    );
    await GolivePersistenceService.instance.saveFromService(pushCloud: false);
  }

  Future<void> pushAllDigitalOps() async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleParent ||
        role == AuthService.roleStudent ||
        role == AuthService.roleDriver) {
      return;
    }
    final svc = DigitalOpsService.instance;
    Future<void> push(
      String collection,
      List<Map<String, dynamic>> items,
    ) async {
      if (items.isEmpty) return;
      await _pushSafe(
        () => _crud.writeBatch(
          collection: collection,
          items: items,
          docIdFor: (item) => item['id'] as String,
        ),
      );
    }

    await push(AppCollections.ictDevices, svc.deviceMaps());
    await push(AppCollections.ictWeeklyReviews, svc.reviewMaps());
  }

  Future<void> _pullDigitalOps() async {
    final role = AuthService.currentUser?.roleKey;
    if (role != AuthService.roleAdmin && role != AuthService.roleTeacher) {
      return;
    }
    final deviceRows = await _schoolRead(AppCollections.ictDevices);
    final reviewRows = await _schoolRead(AppCollections.ictWeeklyReviews);
    if (deviceRows.isEmpty && reviewRows.isEmpty) return;

    final devices = <IctDeviceRecord>[];
    for (final map in deviceRows) {
      try {
        devices.add(IctDeviceRecord.fromMap(map));
      } catch (_) {}
    }
    final reviews = <IctWeeklyReview>[];
    for (final map in reviewRows) {
      try {
        reviews.add(IctWeeklyReview.fromMap(map));
      } catch (_) {}
    }
    if (devices.isEmpty && reviews.isEmpty) return;

    DigitalOpsService.instance.applyPersistedData(
      devices: devices.isEmpty ? null : devices,
      reviews: reviews.isEmpty ? null : reviews,
      merge: true,
    );
    await DigitalOpsPersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  Future<void> pushAllPayroll() async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleParent ||
        role == AuthService.roleStudent ||
        role == AuthService.roleDriver) {
      return;
    }
    final svc = PayrollService.instance;
    Future<void> push(
      String collection,
      List<Map<String, dynamic>> items,
    ) async {
      if (items.isEmpty) return;
      await _pushSafe(
        () => _crud.writeBatch(
          collection: collection,
          items: items,
          docIdFor: (item) => item['id'] as String,
        ),
      );
    }

    await push(
      AppCollections.payrollProfiles,
      svc.profileMaps(activeSchoolOnly: true),
    );
    await push(AppCollections.payrollRuns, svc.runMaps(activeSchoolOnly: true));
  }

  Future<void> _pullPayroll() async {
    final role = AuthService.currentUser?.roleKey;
    if (role != AuthService.roleAdmin && role != AuthService.roleTeacher) {
      return;
    }
    final profileRows = await _schoolRead(AppCollections.payrollProfiles);
    final runRows = await _schoolRead(AppCollections.payrollRuns);
    if (profileRows.isEmpty && runRows.isEmpty) return;

    final profiles = <PayrollProfile>[];
    for (final map in profileRows) {
      try {
        profiles.add(PayrollProfile.fromMap(map));
      } catch (_) {}
    }
    final runs = <PayrollRun>[];
    for (final map in runRows) {
      try {
        runs.add(PayrollRun.fromMap(map));
      } catch (_) {}
    }
    if (profiles.isEmpty && runs.isEmpty) return;

    PayrollService.instance.applyPersistedData(
      profiles: profiles.isEmpty ? null : profiles,
      runs: runs.isEmpty ? null : runs,
      merge: true,
    );
    await PayrollPersistenceService.instance.saveFromService(pushCloud: false);
  }

  /// QA findings — staff-only register (parents/students never pull it).
  Future<void> _pullQaFindings() async {
    final role = AuthService.currentUser?.roleKey;
    if (role != AuthService.roleAdmin && role != AuthService.roleTeacher) {
      return;
    }
    final rows = await _schoolRead(AppCollections.qaFindings);
    if (rows.isEmpty) return;
    final findings = <QaFinding>[];
    for (final map in rows) {
      try {
        findings.add(QaFinding.fromMap(map));
      } catch (_) {}
    }
    if (findings.isEmpty) return;
    QaFindingsService.instance.applyPersistedData(findings, merge: true);
    await QaFindingsPersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  Future<void> _pullInstitutionRecords() async {
    final role = AuthService.currentUser?.roleKey;
    if (role != AuthService.roleAdmin && role != AuthService.roleTeacher) {
      return;
    }
    final rows = await _schoolRead(AppCollections.institutionRecords);
    if (rows.isEmpty) return;
    final records = <InstitutionRecord>[];
    for (final map in rows) {
      try {
        records.add(InstitutionRecord.fromMap(map));
      } catch (_) {}
    }
    if (records.isEmpty) return;
    InstitutionService.instance.applyPersistedData(records, merge: true);
    await InstitutionPersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  Future<void> _pullTransferRequests() async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleParent || role == AuthService.roleStudent) {
      return;
    }
    final rows = await _schoolRead(AppCollections.transferRequests);
    if (rows.isEmpty) return;
    final requests = <TransferRequest>[];
    for (final map in rows) {
      try {
        requests.add(TransferRequest.fromMap(map));
      } catch (_) {}
    }
    TransferWorkflowService.instance.applyPersistedData(requests: requests);
    await TransferPersistenceService.instance.saveFromService(pushCloud: false);
  }

  Future<void> _pullMaterialPurchases() async {
    final rows = await _schoolRead(AppCollections.materialPurchaseRequests);
    if (rows.isEmpty) return;
    final requests = <MaterialPurchaseRequest>[];
    for (final map in rows) {
      try {
        requests.add(MaterialPurchaseRequest.fromMap(map));
      } catch (_) {}
    }
    MaterialPurchaseService.instance.applyPersisted(requests);
    await MaterialPurchasePersistenceService.instance.saveFromService(
      pushCloud: false,
    );
  }

  Future<void> _pullBuses() async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleParent || role == AuthService.roleStudent) {
      return;
    }
    final rows = await _schoolRead(AppCollections.buses);
    if (rows.isEmpty) {
      BusRegistryService.instance.seedFromDriversIfEmpty();
      return;
    }
    final buses = <BusRecord>[];
    var maxId = BusRegistryService.instance.nextBusIdCounter;
    for (final map in rows) {
      try {
        final bus = BusRecord.fromMap(map);
        buses.add(bus);
        final n = int.tryParse(bus.busId.replaceAll(RegExp(r'\D'), '')) ?? 0;
        if (n >= maxId) maxId = n + 1;
      } catch (_) {}
    }
    if (buses.isNotEmpty) {
      BusRegistryService.instance.applyPersistedBuses(
        buses,
        nextId: maxId,
        replace: true,
      );
      await BusPersistenceService.instance.saveFromService(pushCloud: false);
    }
  }

  Future<void> _pullSchoolAudit() async {
    final role = AuthService.currentUser?.roleKey;
    if (role == AuthService.roleParent ||
        role == AuthService.roleStudent ||
        role == AuthService.roleDriver) {
      return;
    }
    final rows = await _schoolRead(AppCollections.schoolAuditLog);
    if (rows.isEmpty) return;
    final entries = <SchoolAuditEntry>[];
    for (final map in rows) {
      try {
        entries.add(SchoolAuditEntry.fromMap(map));
      } catch (_) {}
    }
    if (entries.isNotEmpty) {
      SchoolAuditLogService.instance.applyPersistedEntries(entries);
      await SchoolAuditPersistenceService.instance.saveFromService(
        pushCloud: false,
      );
    }
  }

  Future<void> _pullLibraryRentals() async {
    final rows = await _scopedStudentIdRead(AppCollections.libraryRentals);
    if (rows.isEmpty) return;
    final rentals = <LibraryRental>[];
    for (final map in rows) {
      final rental = LibraryRental.fromMap(map);
      if (rental != null) rentals.add(rental);
    }
    if (rentals.isNotEmpty) {
      LibraryRentalService.instance.applyPersisted(rentals);
    }
  }

  Future<void> _pullLibraryCopies() async {
    final rows = await _schoolRead(AppCollections.libraryCopies);
    if (rows.isEmpty) return;
    final copies = <LibraryCopy>[];
    for (final map in rows) {
      final copy = LibraryCopy.fromMap(map);
      if (copy != null) copies.add(copy);
    }
    if (copies.isNotEmpty) {
      LibraryRentalService.instance.applyPersistedCopies(copies);
    }
  }

  Future<void> _pullCampusRooms() async {
    final rows = await _schoolRead(AppCollections.campusRooms);
    if (rows.isEmpty) return;
    final rooms = <CampusRoom>[];
    for (final map in rows) {
      final room = CampusRoom.fromMap(map);
      if (room != null) rooms.add(room);
    }
    if (rooms.isNotEmpty) {
      CampusRoomService.instance.applyPersisted(rooms);
    }
  }

  Future<void> _pullUserPreferences() async {
    await UserCloudPreferences.instance.pullFromCloud();
  }

  Future<void> _pullCampusCameras() async {
    final rows = await _schoolRead(AppCollections.campusCameras);
    if (rows.isEmpty) return;
    final sites = <CctvCameraSite>[];
    for (final map in rows) {
      final site = CctvCameraSite.fromMap(map);
      if (site != null) sites.add(site);
    }
    if (sites.isNotEmpty) {
      CctvCatalogService.instance.applyPersisted(sites);
    }
  }

  Future<void> _pullMaterialAccess() async {
    final rows = await _scopedStudentIdRead(AppCollections.materialAccess);
    if (rows.isEmpty) return;
    MaterialAccessService.instance.applyPersisted(rows);
  }

  Future<void> _pullStudentPasswordResets() async {
    final role = AuthService.currentUser?.roleKey;
    if (role != AuthService.roleAdmin &&
        role != AuthService.roleTeacher &&
        !AuthService.mayReadAllSchoolData) {
      return;
    }
    final rows = await _schoolRead(AppCollections.studentPasswordResets);
    if (rows.isEmpty) return;
    final requests = <StudentPasswordResetRequest>[];
    for (final map in rows) {
      try {
        requests.add(StudentPasswordResetRequest.fromMap(map));
      } catch (_) {}
    }
    if (requests.isNotEmpty) {
      StudentPasswordResetStore.instance.applyPersisted(requests);
    }
  }
}
