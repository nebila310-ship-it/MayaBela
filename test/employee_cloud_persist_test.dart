import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/cloud/app_collections.dart';
import 'package:mayabela/services/employee_registry_service.dart';
import 'package:mayabela/services/persistence/cloud_outbox_service.dart';
import 'package:mayabela/services/persistence/cloud_save_honesty.dart';
import 'package:mayabela/services/persistence/employee_persistence_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'FR-001';

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await CloudOutboxService.instance.resetForTest();
    AuthService.currentUser = RegisteredUser(
      username: 'fr.admin',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: schoolId,
    );
    EmployeeRegistryService.instance.applyPersistedEmployees(const []);
  });

  tearDown(() async {
    EmployeeRegistryService.instance.applyPersistedEmployees(const []);
    AuthService.currentUser = null;
    await CloudOutboxService.instance.resetForTest();
  });

  EmployeeRecord sampleEmployee() {
    return EmployeeRegistryService.instance.addEmployee(
      schoolId: schoolId,
      fullName: 'Abebe Kebede',
      jobTitle: 'Guard',
      phone: '0911000000',
      department: 'Security',
    );
  }

  test('toMap keeps every other-staff field for a cloud round-trip', () {
    final employee = sampleEmployee();
    final copy = EmployeeRecord.fromMap(employee.toMap());
    expect(copy.employeeId, employee.employeeId);
    expect(copy.schoolId, schoolId);
    expect(copy.fullName, 'Abebe Kebede');
    expect(copy.jobTitle, 'Guard');
    expect(copy.phone, '0911000000');
    expect(copy.department, 'Security');
    expect(copy.isActive, isTrue);
  });

  test('login pull restores other staff after the local registry is empty', () {
    final employee = sampleEmployee();
    final cloudRow = employee.toMap();
    final id = employee.employeeId;

    EmployeeRegistryService.instance.removeEmployee(id, persist: false);
    expect(EmployeeRegistryService.instance.lookupById(id), isNull);

    EmployeeRegistryService.instance.applyPersistedEmployees([
      EmployeeRecord.fromMap(cloudRow),
    ]);

    final restored = EmployeeRegistryService.instance.lookupById(id)!;
    expect(restored.fullName, 'Abebe Kebede');
    expect(restored.jobTitle, 'Guard');
    expect(restored.department, 'Security');
    expect(restored.isActive, isTrue);
  });

  test('employee save queues instead of throwing when cloud is not ready',
      () async {
    final employee = sampleEmployee();

    final outcome = await EmployeePersistenceService.instance.saveEmployee(
      employee,
    );
    expect(outcome, isNot(CloudSaveOutcome.synced));
    expect(
      CloudOutboxService.instance.snapshotMutations().any(
        (m) =>
            m.collection == AppCollections.employeeRegistry &&
            m.docId == employee.employeeId,
      ),
      isTrue,
    );
  });

  test('queued other-staff record comes back after the local registry is emptied',
      () async {
    final employee = sampleEmployee();
    await EmployeePersistenceService.instance.saveEmployee(employee);
    final id = employee.employeeId;
    EmployeeRegistryService.instance.removeEmployee(id, persist: false);
    expect(EmployeeRegistryService.instance.lookupById(id), isNull);

    await EmployeePersistenceService.instance.applyQueuedEmployeesToRegistry();
    final restored = EmployeeRegistryService.instance.lookupById(id)!;
    expect(restored.fullName, 'Abebe Kebede');
    expect(restored.jobTitle, 'Guard');
    expect(restored.phone, '0911000000');
  });

  test('queued other-staff survives a cloud pull that omitted the new row',
      () async {
    final employee = sampleEmployee();
    await EmployeePersistenceService.instance.saveEmployee(employee);
    final id = employee.employeeId;

    await EmployeePersistenceService.instance.applyQueuedEmployeesToRegistry();
    EmployeeRegistryService.instance.applyPersistedEmployees([
      EmployeeRecord(
        employeeId: 'EMP-OLD',
        schoolId: schoolId,
        fullName: 'Older Row',
        jobTitle: 'Cook',
      ),
    ]);

    expect(
      EmployeeRegistryService.instance.lookupById(id)?.fullName,
      'Abebe Kebede',
    );
    expect(
      EmployeeRegistryService.instance.lookupById('EMP-OLD')?.jobTitle,
      'Cook',
    );
  });

  test('queued delete stays gone after a cloud pull that still has the row',
      () async {
    final employee = sampleEmployee();
    final id = employee.employeeId;
    final cloudRow = employee.toMap();
    EmployeeRegistryService.instance.removeEmployee(id, persist: false);
    await EmployeePersistenceService.instance.persistDeletion(employeeId: id);

    EmployeeRegistryService.instance.applyPersistedEmployees([
      EmployeeRecord.fromMap(cloudRow),
    ]);
    expect(EmployeeRegistryService.instance.lookupById(id), isNotNull);

    await EmployeePersistenceService.instance.applyQueuedEmployeeDeletes();
    expect(EmployeeRegistryService.instance.lookupById(id), isNull);
  });

  test('merge keeps a local deactivate when the cloud row is still active', () {
    final employee = sampleEmployee();
    expect(
      EmployeeRegistryService.instance.deactivateEmployee(employee.employeeId),
      isTrue,
    );

    EmployeeRegistryService.instance.applyPersistedEmployees([
      EmployeeRecord(
        employeeId: employee.employeeId,
        schoolId: schoolId,
        fullName: employee.fullName,
        jobTitle: employee.jobTitle,
        isActive: true,
      ),
    ]);

    expect(
      EmployeeRegistryService.instance
          .lookupById(employee.employeeId)
          ?.isActive,
      isFalse,
    );
  });
}
