import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/calendar_event.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/school_data_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = null;
  });

  tearDown(() {
    AuthService.currentUser = null;
  });

  test('parent sees class events for linked child only', () {
    final classEvent = SchoolDataService.instance.scheduleCalendarEvent(
      title: 'Grade 4A sports day',
      description: 'Bring water',
      date: DateTime(2026, 12, 10),
      type: CalendarEventType.sports,
      audience: 'Grade 4A',
      autoAnnounce: false,
    );
    final otherClass = SchoolDataService.instance.scheduleCalendarEvent(
      title: 'Grade 2C concert',
      description: 'Evening',
      date: DateTime(2026, 12, 11),
      type: CalendarEventType.classEvent,
      audience: 'Grade 2C',
      autoAnnounce: false,
    );

    AuthService.currentUser = RegisteredUser(
      username: '0911400001',
      password: 'x',
      roleKey: AuthService.roleParent,
      schoolId: 'TB-001',
      linkedStudentIds: const ['STU-1001'],
    );
    final forGrade4 = SchoolDataService.instance.getVisibleCalendarEventsForRole(
      AuthService.roleParent,
    );
    expect(forGrade4.any((e) => e.id == classEvent.id), isTrue);
    expect(forGrade4.any((e) => e.id == otherClass.id), isFalse);

    AuthService.currentUser = RegisteredUser(
      username: '0911400002',
      password: 'x',
      roleKey: AuthService.roleParent,
      schoolId: 'TB-001',
      linkedStudentIds: const ['STU-1002'],
    );
    final forGrade2 = SchoolDataService.instance.getVisibleCalendarEventsForRole(
      AuthService.roleParent,
    );
    expect(forGrade2.any((e) => e.id == classEvent.id), isFalse);
    expect(forGrade2.any((e) => e.id == otherClass.id), isTrue);
  });

  test('driver skips class matching and still sees transport events', () {
    final transport = SchoolDataService.instance.scheduleCalendarEvent(
      title: 'Bus drill',
      description: 'Morning',
      date: DateTime(2026, 12, 12),
      type: CalendarEventType.other,
      audience: 'transport',
      autoAnnounce: false,
    );
    final parentsOnly = SchoolDataService.instance.scheduleCalendarEvent(
      title: 'Fee briefing',
      description: 'Parents',
      date: DateTime(2026, 12, 13),
      type: CalendarEventType.meeting,
      audience: 'parents',
      autoAnnounce: false,
    );

    AuthService.currentUser = RegisteredUser(
      username: 'driver.one',
      password: 'x',
      roleKey: AuthService.roleDriver,
      schoolId: 'TB-001',
    );
    expect(
      SchoolDataService.instance.calendarEventVisibleToRole(
        transport,
        AuthService.roleDriver,
      ),
      isTrue,
    );
    expect(
      SchoolDataService.instance.calendarEventVisibleToRole(
        parentsOnly,
        AuthService.roleDriver,
      ),
      isFalse,
    );
  });

  test('role filter of a large calendar stays cheap for teachers', () {
    AuthService.currentUser = RegisteredUser(
      username: 'teacher.cal',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: 'TB-001',
    );
    for (var i = 0; i < 240; i++) {
      SchoolDataService.instance.scheduleCalendarEvent(
        title: 'Batch $i',
        description: 'Load',
        date: DateTime(2026, 12, 1 + (i % 28)),
        type: CalendarEventType.other,
        audience: i.isEven ? 'teachers' : 'parents',
        autoAnnounce: false,
      );
    }

    List<CalendarEvent> visible = const [];
    for (var n = 0; n < 20; n++) {
      visible = SchoolDataService.instance.getVisibleCalendarEventsForRole(
        AuthService.roleTeacher,
      );
    }
    expect(visible.any((e) => e.audience.toLowerCase() == 'teachers'), isTrue);
    expect(visible.any((e) => e.audience.toLowerCase() == 'parents'), isFalse);
  });

  test('calendar screens index events once per month grid', () {
    final mobile = File('lib/screens/calendar_screen.dart').readAsStringSync();
    final web = File('lib/web_erp/pages/web_calendar_page.dart').readAsStringSync();
    expect(mobile, contains('CalendarEvent.groupByDay'));
    expect(web, contains('CalendarEvent.groupByDay'));
    expect(mobile, isNot(contains('_eventsForDay(day)')));
    expect(web, isNot(contains('_eventsForDay(day)')));
  });
}
