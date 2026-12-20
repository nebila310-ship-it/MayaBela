import 'dart:async';

import 'package:mayabela/database/supabase/supabase_bootstrap.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/cloud/app_collections.dart';
import 'package:mayabela/services/employee_registry_service.dart';
import 'package:mayabela/services/persistence/cloud_app_store.dart';
import 'package:mayabela/services/persistence/cloud_outbox_service.dart';
import 'package:mayabela/services/persistence/cloud_save_honesty.dart';
import 'package:mayabela/services/persistence/local_json_store.dart';
import 'package:mayabela/services/school_auth_cloud_service.dart';
import 'package:mayabela/services/staff_registry_notifier.dart';

/// Persists record-only employees (no login accounts).
class EmployeePersistenceService {
  EmployeePersistenceService._();
  static final instance = EmployeePersistenceService._();

  static const _registryKey = 'persisted_employee_registry';
  static const _nextIdKey = 'persisted_employee_next_id';

  Future<void> loadRegistryIntoService() async {
    final rows = await LocalJsonStore.readList(_registryKey);
    final nextId = await LocalJsonStore.readInt(_nextIdKey);
    if (rows.isEmpty) return;

    final parsed = <EmployeeRecord>[];
    for (final map in rows) {
      try {
        parsed.add(EmployeeRecord.fromMap(map));
      } catch (_) {}
    }
    if (parsed.isNotEmpty) {
      EmployeeRegistryService.instance.applyPersistedEmployees(
        parsed,
        nextId: nextId,
      );
    }
  }

  /// Writes one Other-staff row to the school registry in the cloud.
  ///
  /// The outbox is only a safety net if the upsert cannot finish. Login
  /// reapplies queued employee rows so a later pull cannot blank them.
  Future<CloudSaveOutcome> saveEmployee(EmployeeRecord employee) async {
    await saveRegistryFromService(pushCloud: false);
    final data = Map<String, dynamic>.from(employee.toMap());
    await CloudOutboxService.instance.enqueue(
      collection: AppCollections.employeeRegistry,
      docId: employee.employeeId,
      schoolId: employee.schoolId,
      data: data,
      reason: 'employee registry save',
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
      collection: AppCollections.employeeRegistry,
      schoolId: employee.schoolId,
      docId: employee.employeeId,
      record: data,
    );
    if (result.ok) {
      await CloudOutboxService.instance.ack(
        AppCollections.employeeRegistry,
        employee.employeeId,
      );
      return CloudSaveOutcome.synced;
    }
    unawaited(CloudAppStore.instance.flushOutboxForSyncEngine());
    return CloudSaveOutcome.waiting;
  }

  /// Puts queued employee registry rows back into RAM before a cloud pull.
  ///
  /// Logout clears the in-memory directory. Web cannot keep the registry in
  /// localStorage, so queued rows are the only copy until the edge upsert
  /// lands.
  Future<bool> applyQueuedEmployeesToRegistry() async {
    await CloudOutboxService.instance.ensureLoaded();
    final parsed = <EmployeeRecord>[];
    for (final mutation in CloudOutboxService.instance.snapshotMutations()) {
      if (mutation.collection != AppCollections.employeeRegistry) continue;
      if (mutation.op == 'delete' || mutation.data == null) continue;
      try {
        parsed.add(EmployeeRecord.fromMap(mutation.data!));
      } catch (_) {}
    }
    if (parsed.isEmpty) return false;
    EmployeeRegistryService.instance.applyPersistedEmployees(parsed);
    StaffRegistryNotifier.instance.notifyChanged();
    return true;
  }

  /// Drops rows whose delete is still waiting in the outbox after a pull.
  Future<void> applyQueuedEmployeeDeletes() async {
    await CloudOutboxService.instance.ensureLoaded();
    var changed = false;
    for (final mutation in CloudOutboxService.instance.snapshotMutations()) {
      if (mutation.collection != AppCollections.employeeRegistry) continue;
      if (mutation.op != 'delete') continue;
      if (EmployeeRegistryService.instance.removeEmployee(
        mutation.docId,
        persist: false,
      )) {
        changed = true;
      }
    }
    if (changed) {
      StaffRegistryNotifier.instance.notifyChanged();
    }
  }

  Future<void> saveRegistryFromService({
    bool pushCloud = true,
    bool notifyStaff = true,
  }) async {
    final employees = EmployeeRegistryService.instance.registrySnapshot();
    await LocalJsonStore.writeList(
      _registryKey,
      employees.map((e) => e.toMap()).toList(),
    );
    await LocalJsonStore.writeInt(
      _nextIdKey,
      EmployeeRegistryService.instance.nextEmployeeIdCounter,
    );
    if (pushCloud) {
      for (final employee in employees) {
        await CloudAppStore.instance.pushEmployeeRegistryRecord(employee);
      }
    }
    if (notifyStaff) {
      StaffRegistryNotifier.instance.notifyChanged();
    }
  }

  /// Writes the remaining registry locally and deletes [employeeId] in the cloud.
  Future<CloudSaveOutcome> persistDeletion({required String employeeId}) async {
    await saveRegistryFromService(pushCloud: false);
    final id = employeeId.trim().toUpperCase();
    final schoolId =
        (AuthService.activeSchoolId ?? AuthService.currentUser?.schoolId ?? '')
            .trim()
            .toUpperCase();
    await CloudOutboxService.instance.enqueue(
      collection: AppCollections.employeeRegistry,
      docId: id,
      op: 'delete',
      schoolId: schoolId,
      reason: 'employee registry delete',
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

    await CloudAppStore.instance.deleteEmployeeRegistryRecord(id);
    await CloudOutboxService.instance.ensureLoaded();
    final stillQueued = CloudOutboxService.instance.snapshotMutations().any(
      (m) =>
          m.collection == AppCollections.employeeRegistry &&
          m.docId.trim().toUpperCase() == id &&
          m.op == 'delete',
    );
    if (stillQueued) {
      unawaited(CloudAppStore.instance.flushOutboxForSyncEngine());
      return CloudSaveOutcome.waiting;
    }
    return CloudSaveOutcome.synced;
  }
}
