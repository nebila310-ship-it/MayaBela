import 'dart:async';

import 'package:mayabela/database/supabase/supabase_bootstrap.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/cloud/app_collections.dart';
import 'package:mayabela/services/persistence/cloud_app_store.dart';
import 'package:mayabela/services/persistence/cloud_outbox_service.dart';
import 'package:mayabela/services/persistence/cloud_save_honesty.dart';
import 'package:mayabela/services/persistence/local_json_store.dart';
import 'package:mayabela/services/profile_photo_codec.dart';
import 'package:mayabela/services/school_auth_cloud_service.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/staff_registry_notifier.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

/// Persists admin-created teacher records and class assignments.
class TeacherPersistenceService {
  TeacherPersistenceService._();
  static final instance = TeacherPersistenceService._();

  static const _registryKey = 'persisted_teacher_registry';
  static const _nextIdKey = 'persisted_teacher_next_id';

  Future<void> loadRegistryIntoService() async {
    final rows = await LocalJsonStore.readList(_registryKey);
    final nextId = await LocalJsonStore.readInt(_nextIdKey);
    if (rows.isEmpty) return;

    final parsed = <AdminTeacherRecord>[];
    for (final map in rows) {
      try {
        parsed.add(AdminTeacherRecord.fromMap(map));
      } catch (_) {}
    }
    if (parsed.isNotEmpty) {
      TeacherRegistryService.instance.applyPersistedTeachers(
        parsed,
        nextId: nextId,
      );
    }
  }

  /// Writes class/subject rows to the school registry in the cloud.
  ///
  /// The outbox is only a safety net if the upsert cannot finish. Login
  /// reapplies queued teacher rows so a later pull cannot blank them.
  Future<CloudSaveOutcome> saveClassAssignments(
    AdminTeacherRecord teacher,
  ) async {
    await saveRegistryFromService(
      syncTeacherId: teacher.teacherId,
      pushCloud: false,
    );
    final data = ProfilePhotoCodec.withoutDeviceLocalPhoto(
      Map<String, dynamic>.from(teacher.toMap())..remove('initialPassword'),
    );
    await CloudOutboxService.instance.enqueue(
      collection: AppCollections.teacherRegistry,
      docId: teacher.teacherId,
      schoolId: teacher.schoolId,
      data: data,
      reason: 'class assignment save',
    );

    await SupabaseBootstrap.tryInitialize(deferAnonymousAuth: true);
    var jwtOk = await SchoolAuthCloudService.instance.ensureValidSchoolJwt();
    if ((SchoolAuthCloudService.accessTokenSchoolId() ?? '').trim().isEmpty) {
      jwtOk = await SchoolAuthCloudService.instance.ensureValidSchoolJwt(
        forceRefresh: true,
      );
    }
    if (!jwtOk &&
        (SchoolAuthCloudService.accessTokenSchoolId() ?? '').trim().isEmpty) {
      unawaited(CloudAppStore.instance.flushOutboxForSyncEngine());
      return CloudSaveOutcome.waiting;
    }

    final result = await SchoolAuthCloudService.instance.upsertRegistryRecord(
      collection: AppCollections.teacherRegistry,
      schoolId: teacher.schoolId,
      docId: teacher.teacherId,
      record: data,
    );
    if (result.ok) {
      await CloudOutboxService.instance.ack(
        AppCollections.teacherRegistry,
        teacher.teacherId,
      );
      return CloudSaveOutcome.synced;
    }
    unawaited(CloudAppStore.instance.flushOutboxForSyncEngine());
    return CloudSaveOutcome.waiting;
  }

  /// Puts queued teacher registry rows back into RAM before a cloud pull.
  ///
  /// Logout clears the in-memory directory. If the outbox still holds the
  /// assigned classes, mergePersisted can keep them when login downloads
  /// older cloud rows.
  Future<bool> applyQueuedTeachersToRegistry() async {
    await CloudOutboxService.instance.ensureLoaded();
    final parsed = <AdminTeacherRecord>[];
    for (final mutation in CloudOutboxService.instance.snapshotMutations()) {
      if (mutation.collection != AppCollections.teacherRegistry) continue;
      if (mutation.op == 'delete' || mutation.data == null) continue;
      try {
        parsed.add(AdminTeacherRecord.fromMap(mutation.data!));
      } catch (_) {}
    }
    if (parsed.isEmpty) return false;
    TeacherRegistryService.instance.applyPersistedTeachers(parsed);
    SchoolDataService.instance.syncEnrollmentFromRegistry();
    StaffRegistryNotifier.instance.notifyChanged();
    return true;
  }

  Future<void> saveRegistryFromService({
    bool pushCloud = true,
    bool notifyStaff = true,
    String? syncTeacherId,
    bool requireCloudSuccess = false,
  }) async {
    final teachers = TeacherRegistryService.instance.registrySnapshot();
    await LocalJsonStore.writeList(
      _registryKey,
      teachers.map((teacher) => teacher.toMap()).toList(),
    );
    await LocalJsonStore.writeInt(
      _nextIdKey,
      TeacherRegistryService.instance.nextTeacherIdCounter,
    );
    if (pushCloud) {
      final syncId = syncTeacherId?.trim().toUpperCase();
      final cloudTargets = syncId == null || syncId.isEmpty
          ? teachers
          : teachers.where((t) => t.teacherId.toUpperCase() == syncId);
      for (final teacher in cloudTargets) {
        await CloudAppStore.instance.pushTeacherRegistryRecord(
          teacher,
          requireSuccess: requireCloudSuccess,
        );
      }
    }
    if (notifyStaff) {
      StaffRegistryNotifier.instance.notifyChanged();
    }
    unawaited(AuthService.persistRegistryLoginAccounts(pushCloud: pushCloud));
  }

  /// Removes staff/teacher from registry + cloud and frees their login phone.
  /// Call after clearing class assignments / homeroom replacements.
  Future<void> deleteStaffAndFreePhone(AdminTeacherRecord teacher) async {
    final loginKey = (teacher.loginUsername?.trim().isNotEmpty == true
            ? teacher.loginUsername!
            : (teacher.phone ?? ''))
        .trim();
    if (loginKey.isNotEmpty) {
      await AuthService.revokeRegisteredAccount(
        loginKey,
        schoolId: teacher.schoolId,
      );
    }
    TeacherRegistryService.instance.removeTeacher(teacher.teacherId);
    await CloudAppStore.instance.deleteTeacherRegistryRecord(teacher.teacherId);
    await saveRegistryFromService(pushCloud: false);
  }
}
