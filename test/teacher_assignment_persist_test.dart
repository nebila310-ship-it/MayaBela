import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/cloud/app_collections.dart';
import 'package:mayabela/services/persistence/cloud_outbox_service.dart';
import 'package:mayabela/services/persistence/cloud_save_honesty.dart';
import 'package:mayabela/services/persistence/teacher_persistence_service.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const schoolId = 'ASG-001';

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = RegisteredUser(
      username: 'asg.admin',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: schoolId,
    );
    SchoolRegistryService.instance.applyPersistedSchools([
      SchoolRecord(
        id: schoolId,
        name: 'Assignment School',
        gradeLevels: const ['Grade 4', 'Grade 5'],
        sections: const ['Grade 4A', 'Grade 5B'],
      ),
    ]);
  });

  tearDown(() {
    AuthService.currentUser = null;
  });

  AdminTeacherRecord sampleTeacher() {
    return TeacherRegistryService.instance.addTeacher(
      schoolId: schoolId,
      fullName: 'Ms. Assigned',
      email: 'assigned@test.local',
      phone: '0911999000',
      assignedClass: 'Grade 4A, Grade 5B',
      roles: const [
        TeacherStaffRole.homeroomTeacher,
        TeacherStaffRole.subjectTeacher,
      ],
      loginUsername: 'ms_assigned',
      classAssignments: const [
        TeacherClassAssignment(
          className: 'Grade 4A',
          role: TeacherStaffRole.homeroomTeacher,
          teachingSlots: [
            SubjectTeachingSlot(
              slotId: 'STA-ASG-1',
              subjectId: 'SUB-MATH',
              subjectName: 'Mathematics',
            ),
            SubjectTeachingSlot(
              slotId: 'STA-ASG-2',
              subjectId: 'SUB-ENG',
              subjectName: 'English',
            ),
          ],
        ),
        TeacherClassAssignment(
          className: 'Grade 5B',
          role: TeacherStaffRole.subjectTeacher,
          teachingSlots: [
            SubjectTeachingSlot(
              slotId: 'STA-ASG-3',
              subjectId: 'SUB-SCI',
              subjectName: 'Science',
            ),
          ],
        ),
      ],
    );
  }

  test('toMap keeps every class and subject for a cloud round-trip', () {
    final teacher = sampleTeacher();
    final copy = AdminTeacherRecord.fromMap(teacher.toMap());
    expect(copy.assignedClass, 'Grade 4A, Grade 5B');
    expect(copy.classAssignments.map((a) => a.className).toSet(), {
      'Grade 4A',
      'Grade 5B',
    });
    expect(
      copy.classAssignments
          .firstWhere((a) => a.className == 'Grade 4A')
          .subjectNames
          .toSet(),
      {'Mathematics', 'English'},
    );
    expect(
      copy.classAssignments
          .firstWhere((a) => a.className == 'Grade 5B')
          .subjectNames,
      ['Science'],
    );
    TeacherRegistryService.instance.removeTeacher(teacher.teacherId);
  });

  test('login pull restores classes after the local registry is empty', () {
    final teacher = sampleTeacher();
    SchoolDataService.instance.setTeacherAssignmentsFromRegistry(teacher);
    final cloudRow = teacher.toMap();
    final id = teacher.teacherId;

    TeacherRegistryService.instance.removeTeacher(id);
    expect(TeacherRegistryService.instance.lookupById(id), isNull);

    TeacherRegistryService.instance.applyPersistedTeachers([
      AdminTeacherRecord.fromMap(cloudRow),
    ]);
    SchoolDataService.instance.syncEnrollmentFromRegistry();

    final restored = TeacherRegistryService.instance.lookupById(id)!;
    expect(restored.classAssignments.map((a) => a.className).toSet(), {
      'Grade 4A',
      'Grade 5B',
    });
    expect(
      restored.classAssignments
          .expand((a) => a.subjectNames)
          .toSet(),
      {'Mathematics', 'English', 'Science'},
    );
    expect(
      SchoolDataService.instance
          .getClassAssignmentsForTeacher(id)
          .map((a) => a.className)
          .toSet(),
      {'Grade 4A', 'Grade 5B'},
    );

    TeacherRegistryService.instance.removeTeacher(id);
  });

  test('assignment save queues instead of throwing when cloud is not ready',
      () async {
    await CloudOutboxService.instance.resetForTest();
    SharedPreferences.setMockInitialValues({});
    final teacher = sampleTeacher();

    final outcome = await TeacherPersistenceService.instance
        .saveClassAssignments(teacher);
    expect(outcome, isNot(CloudSaveOutcome.synced));
    expect(
      CloudOutboxService.instance.snapshotMutations().any(
        (m) =>
            m.collection == AppCollections.teacherRegistry &&
            m.docId == teacher.teacherId,
      ),
      isTrue,
    );

    TeacherRegistryService.instance.removeTeacher(teacher.teacherId);
    await CloudOutboxService.instance.resetForTest();
  });

  test('queued assignment comes back after the local registry is emptied',
      () async {
    await CloudOutboxService.instance.resetForTest();
    SharedPreferences.setMockInitialValues({});
    final teacher = sampleTeacher();
    await TeacherPersistenceService.instance.saveClassAssignments(teacher);
    final id = teacher.teacherId;
    TeacherRegistryService.instance.removeTeacher(id);
    expect(TeacherRegistryService.instance.lookupById(id), isNull);

    await TeacherPersistenceService.instance.applyQueuedTeachersToRegistry();
    final restored = TeacherRegistryService.instance.lookupById(id)!;
    expect(restored.classAssignments.map((a) => a.className).toSet(), {
      'Grade 4A',
      'Grade 5B',
    });
    expect(
      restored.classAssignments.expand((a) => a.subjectNames).toSet(),
      {'Mathematics', 'English', 'Science'},
    );

    TeacherRegistryService.instance.removeTeacher(id);
    await CloudOutboxService.instance.resetForTest();
  });

  test('queued assignment survives a cloud pull that omitted classes',
      () async {
    await CloudOutboxService.instance.resetForTest();
    SharedPreferences.setMockInitialValues({});
    final teacher = sampleTeacher();
    await TeacherPersistenceService.instance.saveClassAssignments(teacher);
    final id = teacher.teacherId;
    TeacherRegistryService.instance.removeTeacher(id);

    await TeacherPersistenceService.instance.applyQueuedTeachersToRegistry();
    final poor = Map<String, dynamic>.from(teacher.toMap())
      ..['classAssignments'] = const []
      ..['assignedClass'] = '';
    TeacherRegistryService.instance.applyPersistedTeachers([
      AdminTeacherRecord.fromMap(poor),
    ]);

    final restored = TeacherRegistryService.instance.lookupById(id)!;
    expect(restored.classAssignments.map((a) => a.className).toSet(), {
      'Grade 4A',
      'Grade 5B',
    });

    TeacherRegistryService.instance.removeTeacher(id);
    await CloudOutboxService.instance.resetForTest();
  });
}
