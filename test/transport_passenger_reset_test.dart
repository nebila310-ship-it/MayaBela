import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/screens/transport_screens.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/driver_registry_service.dart';
import 'package:mayabela/services/staff_registry_notifier.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/transport_service.dart';
import 'package:mayabela/widgets/dashboard_welcome_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'MAL838';
  const driverId = 'DRV-1022';
  const busId = 'BUS-1022';

  AdminDriverRecord driverRecord() => AdminDriverRecord(
        driverId: driverId,
        busId: busId,
        fullName: 'Abebe Driver',
        busNumber: 'Bus 12',
        routeName: 'Bole → School',
        plateNumber: 'AA-1-23456',
        schoolId: schoolId,
        phone: '0911999888',
        loginUsername: '0911999888',
      );

  AdminStudentRecord rider({
    required String studentId,
    required String name,
    required String transportId,
  }) =>
      AdminStudentRecord(
        studentId: studentId,
        fullName: name,
        grade: 'Grade 4',
        className: 'Grade 4A',
        schoolId: schoolId,
        dateOfBirth: DateTime(2016, 1, 1),
        transportEnabled: true,
        transportId: transportId,
      );

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLocale.instance.setLanguage('en');
    AuthService.currentUser = RegisteredUser(
      username: '0911999888',
      password: 'x',
      roleKey: AuthService.roleDriver,
      schoolId: schoolId,
      fullName: 'Abebe Driver',
      phone: '0911999888',
    );
    AuthService.applySchoolContext(schoolId);
    DriverRegistryService.instance.applyPersistedDrivers(
      const [],
      replace: true,
    );
    StudentRegistryService.instance.applyPersistedStudents(
      const [],
      replace: true,
    );
  });

  tearDown(() {
    AuthService.currentUser = null;
    AuthService.clearCloudAccessScope();
  });

  testWidgets('driver welcome passenger count updates when roster arrives', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: DriverDashboardSummary())),
    );
    await tester.pump();

    expect(find.text('0 students'), findsOneWidget);

    DriverRegistryService.instance.applyPersistedDrivers([driverRecord()]);
    StudentRegistryService.instance.applyPersistedStudents([
      rider(
        studentId: 'STU-1',
        name: 'Kidus One',
        transportId: busId,
      ),
      rider(
        studentId: 'STU-2',
        name: 'Sara Two',
        transportId: driverId,
      ),
    ], replace: true);
    StaffRegistryNotifier.instance.notifyChanged();
    await tester.pump();

    expect(
      TransportService.instance.passengersForDriver(driverId),
      hasLength(2),
    );
    expect(find.text('2 students'), findsOneWidget);
    expect(find.text('0 students'), findsNothing);
  });

  testWidgets('passenger list fills after admin roster pull', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    DriverRegistryService.instance.applyPersistedDrivers([driverRecord()]);

    await tester.pumpWidget(
      const MaterialApp(
        home: TransportPassengerListScreen(
          driverId: driverId,
          readOnly: true,
        ),
      ),
    );
    await tester.pump();

    expect(
      find.text('No students assigned to this bus yet.'),
      findsOneWidget,
    );

    StudentRegistryService.instance.applyPersistedStudents([
      rider(
        studentId: 'STU-1',
        name: 'Kidus One',
        transportId: busId,
      ),
      rider(
        studentId: 'STU-2',
        name: 'Sara Two',
        transportId: driverId,
      ),
    ], replace: true);
    await tester.pump();

    expect(find.text('Kidus One'), findsOneWidget);
    expect(find.text('Sara Two'), findsOneWidget);
    expect(
      find.text('No students assigned to this bus yet.'),
      findsNothing,
    );
  });

  test('phone login without linkedDriverId still resolves assigned riders', () {
    DriverRegistryService.instance.applyPersistedDrivers([driverRecord()]);
    StudentRegistryService.instance.applyPersistedStudents([
      rider(
        studentId: 'STU-1',
        name: 'Kidus One',
        transportId: busId,
      ),
    ], replace: true);

    expect(AuthService.resolvedLinkedDriverId, driverId);
    expect(
      TransportService.instance.passengersForDriver(driverId).single.fullName,
      'Kidus One',
    );
  });
}
