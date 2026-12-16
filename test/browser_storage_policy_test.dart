import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

import 'package:mayabela/services/persistence/browser_storage_policy.dart';
import 'package:mayabela/services/persistence/web_school_record_storage_guard.dart';

void main() {
  tearDown(() {
    BrowserStoragePolicy.debugEnforce = false;
  });

  test('a student registry key is not a browser preference', () {
    BrowserStoragePolicy.debugEnforce = true;
    expect(
      BrowserStoragePolicy.allows('flutter.persisted_student_registry'),
      isFalse,
    );
    expect(BrowserStoragePolicy.allows('admission_applications_v1'), isFalse);
    expect(
      BrowserStoragePolicy.allows('flutter.persisted_student_medical'),
      isFalse,
    );
    expect(
      BrowserStoragePolicy.allows('flutter.persisted_grade_reports'),
      isFalse,
    );
    expect(BrowserStoragePolicy.allows('flutter.app_language_code'), isTrue);
    expect(BrowserStoragePolicy.allows('flutter.session_username'), isTrue);
    expect(BrowserStoragePolicy.allows('mayabela_school_splash'), isTrue);
  });

  test('phone builds still persist the offline cache', () {
    expect(BrowserStoragePolicy.allows('persisted_student_registry'), isTrue);
  });

  test(
    'the web guard deletes student records and keeps the language',
    () async {
      BrowserStoragePolicy.debugEnforce = true;
      final inner = InMemorySharedPreferencesStore.withData({
        'flutter.persisted_student_registry': '[{"fullName":"Other student"}]',
        'flutter.admission_applications_v1': '[{"applicantName":"Someone"}]',
        'flutter.inventory_assets_v1': '[{"name":"Epson Projector"}]',
        'flutter.persisted_conversations': '[{"body":"homeroom"}]',
        'flutter.app_language_code': 'en',
        'flutter.session_username': 'yordi',
      });
      final guard = WebSchoolRecordStorageGuard(inner);

      final visible = await guard.getAll();
      expect(visible.keys, contains('flutter.app_language_code'));
      expect(visible.keys, contains('flutter.session_username'));
      expect(
        visible.containsKey('flutter.persisted_student_registry'),
        isFalse,
      );
      expect(visible.containsKey('flutter.admission_applications_v1'), isFalse);
      expect(visible.containsKey('flutter.inventory_assets_v1'), isFalse);
      expect(visible.containsKey('flutter.persisted_conversations'), isFalse);

      final stored = await inner.getAll();
      expect(stored.containsKey('flutter.persisted_student_registry'), isFalse);
      expect(stored['flutter.app_language_code'], 'en');
      expect(stored['flutter.session_username'], 'yordi');
    },
  );

  test('a later save does not put the student list back', () async {
    BrowserStoragePolicy.debugEnforce = true;
    final inner = InMemorySharedPreferencesStore.empty();
    final guard = WebSchoolRecordStorageGuard(inner);

    await guard.setValue(
      'String',
      'flutter.persisted_student_registry',
      '[{"fullName":"Yordi"},{"fullName":"Another"}]',
    );
    await guard.setValue('String', 'flutter.app_language_code', 'om');

    final stored = await inner.getAll();
    expect(stored.containsKey('flutter.persisted_student_registry'), isFalse);
    expect(stored['flutter.app_language_code'], 'om');
  });
}
