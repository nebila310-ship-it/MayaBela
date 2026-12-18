import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/services/driver_credentials_service.dart';
import 'package:mayabela/services/driver_registry_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_credentials_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('viewing a teacher card does not mint a new password', () {
    final teacher = TeacherRegistryService.instance.addTeacher(
      schoolId: 'MAL838',
      fullName: 'Reset Keep Teacher',
      email: 'reset.keep.teacher@test.local',
      phone: '0911999001',
      assignedClass: 'Grade 8A',
      roles: const [TeacherStaffRole.subjectTeacher],
      loginUsername: '0911999001',
    );
    addTearDown(
      () => TeacherRegistryService.instance.removeTeacher(teacher.teacherId),
    );

    expect(
      TeacherCredentialsService.instance.passwordFor(teacher),
      isEmpty,
    );
    expect(
      TeacherRegistryService.instance
          .lookupById(teacher.teacherId)
          ?.initialPassword,
      isNull,
    );
  });

  test('cloud pull without a password keeps the issued teacher password', () {
    final teacher = TeacherRegistryService.instance.addTeacher(
      schoolId: 'MAL838',
      fullName: 'Reset Keep Teacher 2',
      email: 'reset.keep.teacher2@test.local',
      phone: '0911999002',
      assignedClass: 'Grade 8A',
      roles: const [TeacherStaffRole.subjectTeacher],
      loginUsername: '0911999002',
      initialPassword: 'IssuedKeep12!',
    );
    addTearDown(
      () => TeacherRegistryService.instance.removeTeacher(teacher.teacherId),
    );

    final stripped = Map<String, dynamic>.from(teacher.toMap())
      ..remove('initialPassword');
    TeacherRegistryService.instance.applyPersistedTeachers([
      AdminTeacherRecord.fromMap(stripped),
    ]);
    expect(
      TeacherRegistryService.instance
          .lookupById(teacher.teacherId)
          ?.initialPassword,
      'IssuedKeep12!',
    );
  });

  test('cloud pull without a password keeps the issued student password', () {
    final student = StudentRegistryService.instance.addStudent(
      schoolId: 'MAL838',
      fullName: 'Reset Keep Student',
      grade: 'Grade 8',
      className: 'Grade 8A',
      dateOfBirth: DateTime(2012, 1, 1),
    );
    StudentRegistryService.instance.replaceStudent(
      student.copyWith(initialPassword: 'IssuedKeep12!'),
    );

    final withPassword = StudentRegistryService.instance.lookupById(
      student.studentId,
    )!;
    final stripped = Map<String, dynamic>.from(withPassword.toMap())
      ..remove('initialPassword');
    StudentRegistryService.instance.applyPersistedStudents([
      AdminStudentRecord.fromMap(stripped),
    ]);
    expect(
      StudentRegistryService.instance
          .lookupById(student.studentId)
          ?.initialPassword,
      'IssuedKeep12!',
    );
  });

  test('viewing a driver card does not mint a new password', () {
    final driver = DriverRegistryService.instance.addDriver(
      schoolId: 'MAL838',
      fullName: 'Reset Keep Driver',
      busNumber: 'RK-1',
      routeName: 'Keep Route',
      plateNumber: 'AA-RK-1',
      phone: '0911999003',
      loginUsername: '0911999003',
    );
    addTearDown(
      () => DriverRegistryService.instance.removeDriver(driver.driverId),
    );

    expect(
      DriverCredentialsService.instance.passwordFor(driver),
      isEmpty,
    );
    expect(
      DriverRegistryService.instance
          .lookupById(driver.driverId)
          ?.initialPassword,
      isNull,
    );
  });

  test('cloud pull without a password keeps the issued driver password', () {
    final driver = DriverRegistryService.instance.addDriver(
      schoolId: 'MAL838',
      fullName: 'Reset Keep Driver 2',
      busNumber: 'RK-2',
      routeName: 'Keep Route 2',
      plateNumber: 'AA-RK-2',
      phone: '0911999004',
      loginUsername: '0911999004',
      initialPassword: 'IssuedKeep12!',
    );
    addTearDown(
      () => DriverRegistryService.instance.removeDriver(driver.driverId),
    );

    final stripped = Map<String, dynamic>.from(driver.toMap())
      ..remove('initialPassword');
    DriverRegistryService.instance.applyPersistedDrivers([
      AdminDriverRecord.fromMap(stripped),
    ]);
    expect(
      DriverRegistryService.instance
          .lookupById(driver.driverId)
          ?.initialPassword,
      'IssuedKeep12!',
    );
  });
}
