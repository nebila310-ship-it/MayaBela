import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/screens/product_support_form_screen.dart';
import 'package:mayabela/services/product_support_service.dart';
import 'package:mayabela/services/product_support_ticket.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLocale.instance.setLanguage('en');
    ProductSupportService.debugLauncher = (uri) async => true;
  });

  tearDown(() {
    ProductSupportService.debugLauncher = null;
  });

  testWidgets('form shows company, product, and required school fields', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      const MaterialApp(home: ProductSupportFormScreen()),
    );
    await tester.pumpAndSettle();

    expect(find.text(ProductSupportBrand.companyName), findsWidgets);
    expect(find.text(ProductSupportBrand.productName), findsWidgets);
    expect(find.text(ProductSupportBrand.supportEmail), findsOneWidget);
    expect(
      find.textContaining(ProductSupportBrand.whatsAppDisplay),
      findsWidgets,
    );
    expect(find.text('Support, difficulties & comments'), findsOneWidget);
    expect(find.text('1. Who is filling this form'), findsOneWidget);
    expect(find.text('2. School'), findsOneWidget);
    expect(find.text('3. What do you need'), findsOneWidget);
    expect(find.text('Submit to Majo Bridge Technologies'), findsOneWidget);
  });

  testWidgets('submit opens WhatsApp and email with who and school', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    final opened = <Uri>[];
    ProductSupportService.debugLauncher = (uri) async {
      opened.add(uri);
      return true;
    };

    await tester.pumpWidget(
      const MaterialApp(home: ProductSupportFormScreen()),
    );
    await tester.pumpAndSettle();

    Future<void> fill(String label, String value) async {
      final field = find.widgetWithText(TextFormField, label);
      expect(field, findsOneWidget, reason: label);
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
    }

    await fill('Full name *', 'Amina Bekele');
    await fill('Phone / WhatsApp *', '0911646444');
    await fill('Email', 'amina@school.et');
    await fill('School name *', 'Fenote Raey Academy');
    await fill('School ID', 'TB-001');
    await fill('City / region *', 'Addis Ababa');
    await fill('Short title *', 'Cannot see LKG');
    await fill('Details *', 'Logged out and the section vanished.');
    await tester.ensureVisible(find.text('Submit to Majo Bridge Technologies'));
    await tester.tap(find.text('Submit to Majo Bridge Technologies'));
    await tester.pump();

    expect(opened, hasLength(2));
    expect(opened.first.host, 'wa.me');
    expect(opened.first.path, '/251911646444');
    expect(opened.first.queryParameters['text'], contains('Amina Bekele'));
    expect(
      opened.first.queryParameters['text'],
      contains('Fenote Raey Academy'),
    );
    expect(opened.first.queryParameters['text'], contains('TB-001'));
    expect(opened.last.scheme, 'mailto');
    expect(opened.last.path, 'majobridgetech@gmail.com');
  });
}
