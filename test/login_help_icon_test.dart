import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/screens/login_screen.dart';
import 'package:mayabela/screens/product_support_form_screen.dart';
import 'package:mayabela/services/login_prefs_service.dart';
import 'package:mayabela/services/school_public_brand_service.dart';
import 'package:mayabela/services/school_registry_service.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    LoginPrefsService.instance.debugReset();
    SchoolPublicBrandService.instance.debugReset();
    SchoolPublicBrandService.instance.debugAllowNetwork = false;
    await AppLocale.instance.load();
    await SchoolRegistryService.instance.load();
    await LoginPrefsService.instance.load();
  });

  Future<void> pumpLogin(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }

  testWidgets('login hides support text until the help icon is tapped', (
    tester,
  ) async {
    await pumpLogin(tester);

    expect(find.byKey(const Key('login-help-icon')), findsOneWidget);
    expect(find.text('Having trouble? Send a support ticket'), findsNothing);
    expect(find.text('Support, difficulties & comments'), findsNothing);

    final helpRect = tester.getRect(find.byKey(const Key('login-help-icon')));
    final enRect = tester.getRect(find.text('EN'));
    expect(helpRect.left, greaterThan(enRect.right));
    expect(helpRect.center.dy, closeTo(enRect.center.dy, 16));

    await tester.tap(find.byKey(const Key('login-help-icon')));
    await tester.pumpAndSettle();

    expect(find.text('Having trouble? Send a support ticket'), findsOneWidget);
  });

  testWidgets('tapping the revealed support label opens the form', (
    tester,
  ) async {
    await pumpLogin(tester);

    await tester.tap(find.byKey(const Key('login-help-icon')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('login-help-label')));
    await tester.pumpAndSettle();

    expect(find.byType(ProductSupportFormScreen), findsOneWidget);
    expect(find.text('Support, difficulties & comments'), findsOneWidget);
  });
}
