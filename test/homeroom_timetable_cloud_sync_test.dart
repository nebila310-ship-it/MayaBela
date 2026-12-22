import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/class_timetable.dart';
import 'package:mayabela/models/cloud/app_data_maps.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/persistence/cloud_app_store.dart';
import 'package:mayabela/services/timetable_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = null;
    TimetableService.instance.resetForTests();
  });

  tearDown(() {
    AuthService.currentUser = null;
    TimetableService.instance.resetForTests();
  });

  ClassTimetable week({
    required String className,
    required DateTime updatedAt,
    String subject = 'Civics',
  }) {
    return ClassTimetable(
      className: className,
      homeroomTeacherId: 'TCH-HR',
      homeroomTeacherName: 'Hana',
      updatedAt: updatedAt,
      days: {
        'monday': DayTimetable(
          dayKey: 'monday',
          slots: [
            TimetableSlot(
              id: 'slot-1',
              kind: TimetableSlotKind.lesson,
              subject: subject,
              durationMinutes: 40,
            ),
          ],
        ),
      },
    );
  }

  group('TimetableService alias merge', () {
    test('cloud compact class name replaces a roster-named default', () {
      TimetableService.instance.cacheTimetable(
        week(
          className: 'Grade 5A',
          updatedAt: DateTime.utc(2026, 12, 22, 10),
          subject: 'Mathematics',
        ),
      );
      TimetableService.instance.applyPersistedTimetables([
        week(
          className: '5A',
          updatedAt: DateTime.utc(2026, 12, 22, 8),
          subject: 'History',
        ),
      ]);

      final forAdmin = TimetableService.instance.getOrCreateForClass('Grade 5A');
      final forParent = TimetableService.instance.getOrCreateForClass('5A');
      expect(forAdmin.day('monday').slots.single.subject, 'History');
      expect(forParent.day('monday').slots.single.subject, 'History');
      expect(
        TimetableService.instance.allPersistedTimetables().length,
        1,
      );
    });

    test('newer published alias wins when both spellings are pulled', () {
      TimetableService.instance.applyPersistedTimetables([
        week(
          className: 'Grade 5A',
          updatedAt: DateTime.utc(2026, 12, 1),
          subject: 'Mathematics',
        ),
        week(
          className: '5A',
          updatedAt: DateTime.utc(2026, 12, 22),
          subject: 'Art',
        ),
      ]);

      expect(
        TimetableService.instance
            .getOrCreateForClass('Grade 5A')
            .day('monday')
            .slots
            .single
            .subject,
        'Art',
      );
    });

    test('unsaved preview does not hide a published week', () {
      TimetableService.instance.applyPersistedTimetables([
        week(
          className: '5A',
          updatedAt: DateTime.utc(2026, 12, 22),
          subject: 'Biology',
        ),
      ]);
      final preview = TimetableService.instance.getOrCreateForClass('Grade 5A');
      expect(preview.day('monday').slots.single.subject, 'Biology');
      expect(
        TimetableService.instance
            .allPersistedTimetables()
            .where((t) => t.className == 'Grade 5A')
            .length,
        0,
      );
    });
  });

  group('class timetable cloud payload', () {
    test('compact and Grade spellings share one document id', () {
      expect(
        CloudAppStore.classTimetableDocIdForTest('5A'),
        CloudAppStore.classTimetableDocIdForTest('Grade 5A'),
      );
      expect(
        CloudAppStore.classTimetableDocIdForTest('Grade 5A'),
        'Grade_5A',
      );
    });

    test('payload className uses the JWT spelling so SQL class checks pass', () {
      final map = CloudAppStore.classTimetableCloudMapForTest(
        week(
          className: 'Grade 5A',
          updatedAt: DateTime.utc(2026, 12, 22),
        ),
        jwtClassNames: const ['5A', 'KG B'],
      );
      expect(map['className'], '5A');
    });

    test('save keeps the week locally even if cloud is down', () async {
      final t = week(
        className: 'Grade 5A',
        updatedAt: DateTime.utc(2026, 12, 22),
        subject: 'Geography',
      );
      try {
        await TimetableService.instance.saveTimetable(t);
      } catch (_) {}
      expect(
        TimetableService.instance
            .getOrCreateForClass('5A')
            .day('monday')
            .slots
            .single
            .subject,
        'Geography',
      );
    });

    test('jsonb numbers round-trip into slots', () {
      final restored = AppDataMaps.classTimetableFromMap({
        'className': 'Grade 5A',
        'homeroomTeacherId': 'TCH-HR',
        'homeroomTeacherName': 'Hana',
        'updatedAt': '2026-12-22T08:00:00.000Z',
        'days': {
          'monday': {
            'dayKey': 'monday',
            'dayStartHour': 8.0,
            'dayStartMinute': 0.0,
            'slots': [
              {
                'id': 'slot-1',
                'kind': 'lesson',
                'subject': 'Civics',
                'durationMinutes': 45.0,
              },
            ],
          },
        },
      });
      final monday = restored.day('monday');
      expect(monday.dayStart, const TimeOfDay(hour: 8, minute: 0));
      expect(monday.slots.single.durationMinutes, 45);
      expect(monday.slots.single.subject, 'Civics');
    });
  });
}
