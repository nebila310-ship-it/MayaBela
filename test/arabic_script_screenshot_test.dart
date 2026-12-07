import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/theme/app_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    AppLocale.instance.resetForTests();
  });

  tearDown(() {
    AppLocale.instance.resetForTests();
  });

  testWidgets('Arabic UI labels render from the naskh theme', (tester) async {
    AppLocale.instance.setLanguage('ar');
    final s = AppLocale.instance.strings;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.localized(dark: false),
        locale: const Locale('ar'),
        home: Scaffold(
          body: Directionality(
            textDirection: TextDirection.rtl,
            child: Column(
              children: [
                Text(s.login),
                Text(s.tr('Full name')),
                Text(s.tr('Homeroom')),
                Text(s.tr('Homework desk')),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(find.text('الاسم الكامل'), findsOneWidget);
    expect(find.text('معلم الصف'), findsOneWidget);
    expect(find.text('مكتب الواجبات'), findsOneWidget);
    final style = DefaultTextStyle.of(
      tester.element(find.text('تسجيل الدخول')),
    ).style;
    expect(style.fontFamily, AppTheme.arabicFontFamily);
    expect(style.letterSpacing, 0);
  });
}
