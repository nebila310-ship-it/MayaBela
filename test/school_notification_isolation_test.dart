import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/announcement.dart';
import 'package:mayabela/models/app_notification.dart';
import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/models/message.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/notification_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void signIn(String schoolId) {
    AuthService.currentUser = RegisteredUser(
      username: 'admin.$schoolId',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: schoolId,
      fullName: 'Admin $schoolId',
    );
  }

  AppNotification notice({
    required String id,
    required String title,
    String? schoolId,
    String recipientRole = AuthService.roleAdmin,
  }) {
    return AppNotification(
      id: id,
      title: title,
      body: '$title body',
      type: NotificationType.announcement,
      fromRole: AuthService.roleAdmin,
      fromName: 'Office',
      recipientRole: recipientRole,
      createdAt: DateTime.now(),
      schoolId: schoolId,
    );
  }

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    NotificationService.instance.resetForTests();
    AuthService.currentUser = null;
    AuthService.sessionSchoolId = null;
  });

  tearDown(() {
    AuthService.currentUser = null;
    AuthService.sessionSchoolId = null;
    NotificationService.instance.resetForTests();
  });

  test('a live school does not keep another school’s notices', () {
    signIn('SCH-A');
    NotificationService.instance.applyCloudNotifications([
      notice(id: 'n-a', title: 'School A holiday', schoolId: 'SCH-A'),
    ]);
    expect(
      NotificationService.instance.notificationsForCurrentUser().map(
        (n) => n.title,
      ),
      contains('School A holiday'),
    );

    signIn('SCH-B');
    expect(
      NotificationService.instance.notificationsForCurrentUser().any(
        (n) => n.title == 'School A holiday',
      ),
      isFalse,
    );
  });

  test('notices without a school id stay off a live school', () {
    signIn('FN0597');
    NotificationService.instance.applyCloudNotifications([
      notice(id: 'n-empty', title: 'Stray notice'),
    ]);
    expect(
      NotificationService.instance.notificationsForCurrentUser().any(
        (n) => n.title == 'Stray notice',
      ),
      isFalse,
    );
  });

  test('a live school does not list another school’s announcements', () {
    SchoolDataService.instance.applyPersistedAnnouncements([
      Announcement(
        id: 'ann-a',
        title: 'School A sports day',
        body: 'Bring kits',
        author: 'Office A',
        date: DateTime.now(),
        schoolId: 'SCH-A',
      ),
      Announcement(
        id: 'ann-b',
        title: 'School B assembly',
        body: 'Hall',
        author: 'Office B',
        date: DateTime.now(),
        schoolId: 'SCH-B',
      ),
    ]);

    signIn('SCH-B');
    final titles = SchoolDataService.instance.getAnnouncements().map(
      (a) => a.title,
    );
    expect(titles, contains('School B assembly'));
    expect(titles, isNot(contains('School A sports day')));
  });

  test('announcements without a school id stay off a live school', () {
    SchoolDataService.instance.applyPersistedAnnouncements([
      Announcement(
        id: 'ann-stray',
        title: 'Stray assembly',
        body: 'Hall',
        author: 'Office',
        date: DateTime.now(),
      ),
    ]);
    signIn('FN0597');
    expect(
      SchoolDataService.instance.getAnnouncements().map((a) => a.title),
      isNot(contains('Stray assembly')),
    );
  });

  test('Finance Manager does not get another class’s daily activity toast', () {
    AuthService.currentUser = RegisteredUser(
      username: 'yohannes.fm',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: 'FN0597',
      fullName: 'Yohannes Kifetew Tebabal',
      staffRoles: const [StaffRoles.accountant],
    );
    NotificationService.instance.applyCloudNotifications([
      AppNotification(
        id: 'n-daily-other',
        title: 'Daily activity report',
        body: 'Bety Hagos posted today\'s activities for Kidest Girma.',
        type: NotificationType.dailyActivity,
        fromRole: AuthService.roleTeacher,
        fromName: 'Bety Hagos',
        recipientRole: AuthService.roleTeacher,
        createdAt: DateTime.now(),
        targetClassName: 'Grade 2A',
        schoolId: 'FN0597',
      ),
    ]);
    expect(
      NotificationService.instance.notificationsForCurrentUser().any(
        (n) => n.title == 'Daily activity report',
      ),
      isFalse,
    );
  });

  test('the classroom teacher does not get a peer child daily activity', () {
    TeacherRegistryService.instance.applyPersistedTeachers([
      AdminTeacherRecord(
        teacherId: 'TCH-DAILY-1',
        fullName: 'Bety Hagos',
        assignedClass: 'Grade 2A',
        schoolId: 'FN0597',
        loginUsername: 'bety.hagos',
        classAssignments: const [
          TeacherClassAssignment(
            className: 'Grade 2A',
            role: TeacherStaffRole.homeroomTeacher,
          ),
        ],
      ),
    ]);
    AuthService.currentUser = RegisteredUser(
      username: 'bety.hagos',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: 'FN0597',
      fullName: 'Bety Hagos',
      linkedTeacherId: 'TCH-DAILY-1',
    );
    NotificationService.instance.applyCloudNotifications([
      AppNotification(
        id: 'n-daily-own',
        title: 'Daily activity report',
        body: 'Eman posted today\'s activities for Maya Nabil.',
        type: NotificationType.dailyActivity,
        fromRole: AuthService.roleTeacher,
        fromName: 'Eman',
        recipientRole: AuthService.roleTeacher,
        createdAt: DateTime.now(),
        targetClassName: 'Grade 2A',
        schoolId: 'FN0597',
      ),
    ]);
    expect(
      NotificationService.instance.notificationsForCurrentUser().any(
        (n) => n.title == 'Daily activity report',
      ),
      isFalse,
    );
    TeacherRegistryService.instance.removeTeacher(
      'TCH-DAILY-1',
      schoolId: 'FN0597',
    );
  });

  test('a teacher does not get another class teacher’s daily activity', () {
    TeacherRegistryService.instance.applyPersistedTeachers([
      AdminTeacherRecord(
        teacherId: 'TCH-ISO-4A',
        fullName: 'Sara Teacher',
        assignedClass: 'Grade 4A',
        schoolId: 'FN0597',
        loginUsername: 'sara.iso',
        classAssignments: const [
          TeacherClassAssignment(
            className: 'Grade 4A',
            role: TeacherStaffRole.homeroomTeacher,
          ),
        ],
      ),
      AdminTeacherRecord(
        teacherId: 'TCH-ISO-2A',
        fullName: 'Rami Teacher',
        assignedClass: 'Grade 2A',
        schoolId: 'FN0597',
        loginUsername: 'rami.iso',
        classAssignments: const [
          TeacherClassAssignment(
            className: 'Grade 2A',
            role: TeacherStaffRole.homeroomTeacher,
          ),
        ],
      ),
    ]);

    final daily4a = AppNotification(
      id: 'n-daily-4a-iso',
      title: '4A daily activity',
      body: 'Posted for Grade 4A.',
      type: NotificationType.dailyActivity,
      fromRole: AuthService.roleTeacher,
      fromName: 'Sara Teacher',
      recipientRole: AuthService.roleTeacher,
      createdAt: DateTime.now(),
      targetClassName: 'Grade 4A',
      schoolId: 'FN0597',
    );

    AuthService.currentUser = RegisteredUser(
      username: 'sara.iso',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: 'FN0597',
      fullName: 'Sara Teacher',
      linkedTeacherId: 'TCH-ISO-4A',
    );
    NotificationService.instance.applyCloudNotifications([daily4a]);
    expect(
      NotificationService.instance.notificationsForCurrentUser().any(
        (n) => n.title == '4A daily activity',
      ),
      isFalse,
    );

    AuthService.currentUser = RegisteredUser(
      username: 'rami.iso',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: 'FN0597',
      fullName: 'Rami Teacher',
      linkedTeacherId: 'TCH-ISO-2A',
    );
    expect(
      NotificationService.instance.notificationsForCurrentUser().any(
        (n) => n.title == '4A daily activity',
      ),
      isFalse,
    );

    TeacherRegistryService.instance.removeTeacher(
      'TCH-ISO-4A',
      schoolId: 'FN0597',
    );
    TeacherRegistryService.instance.removeTeacher(
      'TCH-ISO-2A',
      schoolId: 'FN0597',
    );
  });

  test('published grades do not appear on another teacher’s inbox', () {
    TeacherRegistryService.instance.applyPersistedTeachers([
      AdminTeacherRecord(
        teacherId: 'TCH-GRADE-SARA',
        fullName: 'Sara Teacher',
        assignedClass: 'Grade 4A',
        schoolId: 'FN0597',
        loginUsername: 'sara.grade',
        classAssignments: const [
          TeacherClassAssignment(
            className: 'Grade 4A',
            role: TeacherStaffRole.homeroomTeacher,
          ),
        ],
      ),
    ]);

    AuthService.currentUser = RegisteredUser(
      username: 'nabil.office',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: 'FN0597',
      fullName: 'nabil',
    );
    NotificationService.instance.push(
      title: 'Grades approved and published',
      body: 'Lidia Yared · English is now visible to parents and students.',
      type: NotificationType.grade,
      fromRole: AuthService.roleAdmin,
      fromName: 'nabil',
      recipientRole: AuthService.roleTeacher,
      targetClassName: 'Grade 4A',
    );

    AuthService.currentUser = RegisteredUser(
      username: 'sara.grade',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: 'FN0597',
      fullName: 'Sara Teacher',
      linkedTeacherId: 'TCH-GRADE-SARA',
    );
    expect(
      NotificationService.instance.notificationsForCurrentUser().any(
        (n) => n.title == 'Grades approved and published',
      ),
      isFalse,
    );

    NotificationService.instance.resetForTests();
    AuthService.currentUser = RegisteredUser(
      username: 'nabil.office',
      password: 'x',
      roleKey: AuthService.roleAdmin,
      schoolId: 'FN0597',
      fullName: 'nabil',
    );
    NotificationService.instance.push(
      title: 'Grades approved and published',
      body: 'Lidia Yared · English is now visible to parents and students.',
      type: NotificationType.grade,
      fromRole: AuthService.roleAdmin,
      fromName: 'nabil',
      recipientRole: AuthService.roleTeacher,
      recipientStaffId: StaffMemberOption.teacherKey('TCH-GRADE-SARA'),
      targetClassName: 'Grade 4A',
    );
    AuthService.currentUser = RegisteredUser(
      username: 'sara.grade',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: 'FN0597',
      fullName: 'Sara Teacher',
      linkedTeacherId: 'TCH-GRADE-SARA',
    );
    expect(
      NotificationService.instance.notificationsForCurrentUser().any(
        (n) => n.title == 'Grades approved and published',
      ),
      isTrue,
    );

    TeacherRegistryService.instance.removeTeacher(
      'TCH-GRADE-SARA',
      schoolId: 'FN0597',
    );
  });

  test('classroom teacher still gets that class’s homework', () {
    TeacherRegistryService.instance.applyPersistedTeachers([
      AdminTeacherRecord(
        teacherId: 'TCH-HW-1',
        fullName: 'Bety Hagos',
        assignedClass: 'Grade 2A',
        schoolId: 'FN0597',
        loginUsername: 'bety.hw',
        classAssignments: const [
          TeacherClassAssignment(
            className: 'Grade 2A',
            role: TeacherStaffRole.homeroomTeacher,
          ),
        ],
      ),
    ]);
    AuthService.currentUser = RegisteredUser(
      username: 'bety.hw',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: 'FN0597',
      fullName: 'Bety Hagos',
      linkedTeacherId: 'TCH-HW-1',
    );
    NotificationService.instance.applyCloudNotifications([
      AppNotification(
        id: 'n-hw-own',
        title: 'New homework — Science',
        body: 'Read chapter 2',
        type: NotificationType.homework,
        fromRole: AuthService.roleTeacher,
        fromName: 'Bety Hagos',
        recipientRole: AuthService.roleTeacher,
        createdAt: DateTime.now(),
        targetClassName: 'Grade 2A',
        schoolId: 'FN0597',
      ),
    ]);
    expect(
      NotificationService.instance.notificationsForCurrentUser().any(
        (n) => n.title == 'New homework — Science',
      ),
      isTrue,
    );
    TeacherRegistryService.instance.removeTeacher(
      'TCH-HW-1',
      schoolId: 'FN0597',
    );
  });

  test('a parent does not see a teacher-only notice', () {
    signIn('SCH-A');
    NotificationService.instance.applyCloudNotifications([
      AppNotification(
        id: 'n-teacher-only',
        title: 'Staff briefing',
        body: 'Teachers only.',
        type: NotificationType.announcement,
        fromRole: AuthService.roleAdmin,
        fromName: 'Office',
        recipientRole: AuthService.roleTeacher,
        createdAt: DateTime.now(),
        schoolId: 'SCH-A',
      ),
    ]);

    AuthService.currentUser = RegisteredUser(
      username: 'parent.sara',
      password: 'x',
      roleKey: AuthService.roleParent,
      schoolId: 'SCH-A',
      linkedStudentIds: const ['STU-1001'],
    );
    expect(
      NotificationService.instance.notificationsForCurrentUser().any(
        (n) => n.title == 'Staff briefing',
      ),
      isFalse,
    );
  });

  test('a driver does not see a teacher-only notice', () {
    NotificationService.instance.applyCloudNotifications([
      AppNotification(
        id: 'n-teacher-driver',
        title: 'Teacher holiday',
        body: 'No class Friday.',
        type: NotificationType.announcement,
        fromRole: AuthService.roleAdmin,
        fromName: 'Office',
        recipientRole: AuthService.roleTeacher,
        createdAt: DateTime.now(),
        schoolId: 'SCH-A',
      ),
    ]);

    AuthService.currentUser = RegisteredUser(
      username: 'drv1',
      password: 'x',
      roleKey: AuthService.roleDriver,
      schoolId: 'SCH-A',
      linkedDriverId: 'DRV-1',
    );
    expect(
      NotificationService.instance.notificationsForCurrentUser().any(
        (n) => n.title == 'Teacher holiday',
      ),
      isFalse,
    );
  });

  test('a student does not see another student’s grade', () {
    NotificationService.instance.applyCloudNotifications([
      AppNotification(
        id: 'n-stu-kidus',
        title: 'Report card published',
        body: 'Kidus grades are ready.',
        type: NotificationType.grade,
        fromRole: AuthService.roleAdmin,
        fromName: 'Office',
        recipientRole: AuthService.roleStudent,
        createdAt: DateTime.now(),
        targetStudentId: 'STU-1002',
        schoolId: 'SCH-A',
      ),
    ]);

    AuthService.currentUser = RegisteredUser(
      username: 'student.sara',
      password: 'x',
      roleKey: AuthService.roleStudent,
      schoolId: 'SCH-A',
      linkedStudentId: 'STU-1001',
    );
    expect(
      NotificationService.instance.notificationsForCurrentUser().any(
        (n) => n.body.contains('Kidus'),
      ),
      isFalse,
    );
  });
}
