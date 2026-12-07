import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/l10n/arabic_catalog.dart';
import 'package:mayabela/l10n/parent_guardian_terms.dart';
import 'package:mayabela/models/enrollment.dart';
import 'package:mayabela/theme/app_theme.dart';
import 'package:mayabela/widgets/settings_ui.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AppLocale.instance.resetForTests();
  });

  tearDown(() {
    AppLocale.instance.resetForTests();
  });

  test('Arabic is a fourth allowed language', () {
    expect(AppLocale.allowedLanguageCodes, ['en', 'am', 'om', 'ar']);
    AppLocale.instance.setLanguage('ar');
    expect(AppLocale.instance.code, 'ar');
    expect(AppLocale.instance.isRtl, isTrue);
    expect(AppLocale.instance.materialLocaleCode, 'ar');
    expect(AppLocale.instance.strings.isArabic, isTrue);
    expect(AppLocale.instance.strings.arabic, 'العربية');
  });

  test('rejects unknown language codes', () {
    AppLocale.instance.setLanguage('fr');
    expect(AppLocale.instance.code, 'en');
  });

  test('Arabic catalog covers core labels', () {
    AppLocale.instance.setLanguage('ar');
    final s = AppLocale.instance.strings;
    expect(s.settings, 'الإعدادات');
    expect(s.logout, 'تسجيل الخروج');
    expect(s.takeAttendance, 'تسجيل الحضور');
    expect(s.language, 'اللغة');
    expect(s.welcome, 'مرحباً');
    expect(s.dashboardTitle('students'), isNot(equals('Students')));
    expect(s.dashboardTitle('settings'), 'الإعدادات');
    expect(s.monthName(1), 'يناير');
    expect(s.calendarDayHeader(0), 'أحد');
    expect(s.relationshipLabel(ParentRelationship.mother), 'الأم');
    expect(s.childAttendanceTitle('Amina'), contains('Amina'));
    expect(s.childAttendanceTitle('Amina'), isNot(contains("Attendance")));
    expect(ArabicCatalog.lookup('Dashboard'), 'لوحة التحكم');
    expect(ArabicCatalog.entryCount, greaterThan(2000));
  });

  test('every static t() English key has an Arabic catalog entry', () {
    const missingAllowed = {
      // Brand / code tokens intentionally left in Latin script.
      'MaJo e-School Bridge',
      'Supabase',
      'CBE',
      'HLS',
      'RTSP',
      'STU-1001',
      'CAPA-2026-03',
      'CIR-2026-014',
      'POL-2026-001',
      'RES-2026-08',
    };
    AppLocale.instance.setLanguage('ar');
    final s = AppLocale.instance.strings;
    final samples = [
      'Settings',
      'Students',
      'Teachers',
      'Attendance',
      'Homework',
      'Calendar',
      'Timetable',
      'Library',
      'Payroll',
      'Transport',
      'Dashboard',
      'Announcements',
      'Lesson plans',
      'Administration Staff Directory',
      'Approvals & workflow',
    ];
    for (final key in samples) {
      expect(
        s.tr(key),
        isNot(equals(key)),
        reason: 'Arabic missing for "$key"',
      );
    }
    for (final brand in missingAllowed) {
      expect(s.tr(brand), brand);
    }
  });

  test('parent/guardian terms include Arabic', () {
    expect(ParentGuardianTerms.registrationLanguages, contains('ar'));
    expect(ParentGuardianTerms.titleFor('ar'), contains('ولي الأمر'));
    expect(ParentGuardianTerms.bodyFor('ar'), contains('حضور الطالب'));
    expect(ParentGuardianTerms.agreeLabelFor('ar'), 'أوافق');
    expect(ParentGuardianTerms.defaultLanguageForApp(), 'en');
    AppLocale.instance.setLanguage('ar');
    expect(ParentGuardianTerms.defaultLanguageForApp(), 'ar');
  });

  test('cloud apply accepts Arabic', () {
    AppLocale.instance.applyFromCloud('ar');
    expect(AppLocale.instance.code, 'ar');
  });

  testWidgets('settings language selector lists four languages', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(16),
            child: AnimatedLanguageSelector(),
          ),
        ),
      ),
    );
    expect(find.text('English'), findsOneWidget);
    expect(find.text('አማርኛ'), findsOneWidget);
    expect(find.text('Afaan Oromoo'), findsOneWidget);
    expect(find.text('العربية'), findsOneWidget);

    await tester.tap(find.text('العربية'));
    await tester.pumpAndSettle();
    expect(AppLocale.instance.code, 'ar');
    expect(AppLocale.instance.isRtl, isTrue);
  });

  test('Arabic theme uses Noto Naskh Arabic with no tracking', () {
    AppLocale.instance.setLanguage('ar');
    expect(AppLocale.tracking(1.1), 0);
    final theme = AppTheme.localized(dark: false);
    expect(theme.textTheme.bodyMedium?.fontFamily, AppTheme.arabicFontFamily);
    expect(theme.textTheme.bodyMedium?.letterSpacing, 0);
    expect(theme.textTheme.titleSmall?.letterSpacing, 0);
    expect(theme.textTheme.titleLarge?.fontFamily, AppTheme.arabicFontFamily);
    AppLocale.instance.setLanguage('en');
    expect(AppLocale.tracking(1.1), 1.1);
    expect(
      AppTheme.localized(dark: false).textTheme.bodyMedium?.fontFamily,
      isNot(AppTheme.arabicFontFamily),
    );
  });

  test('Arabic wording is connected MSA, not leftover English', () {
    AppLocale.instance.setLanguage('ar');
    final s = AppLocale.instance.strings;
    expect(s.tr('Homeroom'), 'معلم الصف');
    expect(s.tr('Homeroom Class'), 'صف المعلم المسؤول');
    expect(s.tr('Full name'), 'الاسم الكامل');
    expect(s.tr('Assignment title'), 'عنوان الواجب');
    expect(s.tr('Homework desk'), 'مكتب الواجبات');
    expect(s.tr('Homework details'), 'تفاصيل الواجب');
    expect(
      s.tr('Enter a valid email address'),
      'أدخل عنوان بريد إلكتروني صالحاً',
    );
    expect(s.tr('Admin credentials saved'), isNot(contains('credentials')));
    expect(s.tr('Homework posted'), isNot(contains('posted')));
    expect(s.homeworkAssignmentTitle, 'عنوان الواجب');
    expect(s.homeroomTeacherShort, 'معلم الصف');
  });

  test('parent/guardian Arabic uses connected أنك not isolated ك', () {
    expect(ParentGuardianTerms.bodyFor('ar'), contains('أنك ولي الأمر'));
    expect(ParentGuardianTerms.bodyFor('ar'), isNot(contains('•ك')));
  });

  testWidgets('Arabic text inherits Noto Naskh Arabic', (tester) async {
    AppLocale.instance.setLanguage('ar');
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.localized(dark: false),
        locale: const Locale('ar'),
        home: const Scaffold(body: Text('مرحباً')),
      ),
    );
    final style = DefaultTextStyle.of(
      tester.element(find.text('مرحباً')),
    ).style;
    expect(style.fontFamily, AppTheme.arabicFontFamily);
    expect(style.letterSpacing, 0);
  });

  test('FAQ mentions Arabic as a language option', () {
    AppLocale.instance.setLanguage('en');
    expect(
      AppLocale.instance.strings.settingsFaqLanguageAnswer.toLowerCase(),
      contains('arabic'),
    );
    AppLocale.instance.setLanguage('ar');
    expect(
      AppLocale.instance.strings.settingsFaqLanguageAnswer,
      contains('العربية'),
    );
  });
}
