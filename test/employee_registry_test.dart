import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/services/employee_registry_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    EmployeeRegistryService.instance.applyPersistedEmployees(const []);
  });

  test('adds and deactivates record-only employees', () async {
    final service = EmployeeRegistryService.instance;

    final record = service.addEmployee(
      schoolId: 'TB-001',
      fullName: 'Abebe Kebede',
      jobTitle: 'Guard',
      phone: '0911000000',
      department: 'Security',
    );

    expect(record.employeeId, startsWith('EMP-'));
    expect(service.lookupById(record.employeeId)?.jobTitle, 'Guard');
    expect(
      service
          .employeesForSchool('TB-001')
          .any((e) => e.employeeId == record.employeeId),
      isTrue,
    );

    expect(service.deactivateEmployee(record.employeeId), isTrue);
    expect(
      service
          .employeesForSchool('TB-001')
          .any((e) => e.employeeId == record.employeeId),
      isFalse,
    );
    expect(
      service
          .employeesForSchool('TB-001', includeInactive: true)
          .any((e) => e.employeeId == record.employeeId && !e.isActive),
      isTrue,
    );
  });

  test('deletes a record-only employee including inactive rows', () {
    final service = EmployeeRegistryService.instance;
    final active = service.addEmployee(
      schoolId: 'TB-001',
      fullName: 'Fikeru TenKir',
      jobTitle: 'Security',
    );
    final inactive = service.addEmployee(
      schoolId: 'TB-001',
      fullName: 'Tilahun Mekonnen',
      jobTitle: 'Security',
    );
    expect(service.deactivateEmployee(inactive.employeeId), isTrue);

    expect(service.removeEmployee(active.employeeId), isTrue);
    expect(service.lookupById(active.employeeId), isNull);
    expect(service.removeEmployee(inactive.employeeId), isTrue);
    expect(service.lookupById(inactive.employeeId), isNull);
    expect(
      service.employeesForSchool('TB-001', includeInactive: true),
      isEmpty,
    );
    expect(service.removeEmployee('EMP-MISSING'), isFalse);
  });
}
