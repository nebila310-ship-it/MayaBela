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
    ProductSupportService.debugSubmit = (ticket) async =>
        ProductSupportSubmitResult(
          ticket: ticket,
          emailDelivered: true,
          whatsAppDelivered: true,
        );
  });

  tearDown(() {
    ProductSupportService.debugSubmit = null;
  });

  testWidgets('form shows company and product without inbox contacts', (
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
    expect(find.text(ProductSupportBrand.supportEmail), findsNothing);
    expect(
      find.textContaining(ProductSupportBrand.whatsAppDisplay),
      findsNothing,
    );
    expect(find.textContaining('majobridgetech'), findsNothing);
    expect(find.textContaining('911 646 444'), findsNothing);
    expect(find.text('Support, difficulties & comments'), findsOneWidget);
    expect(find.text('1. Who is filling this form'), findsOneWidget);
    expect(find.text('2. School'), findsOneWidget);
    expect(find.text('3. What do you need'), findsOneWidget);
    expect(find.text('Submit to Majo Bridge Technologies'), findsOneWidget);
  });

  testWidgets('submit shows success only after both channels accept', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    final submitted = <ProductSupportTicket>[];
    ProductSupportService.debugSubmit = (ticket) async {
      submitted.add(ticket);
      return ProductSupportSubmitResult(
        ticket: ticket,
        emailDelivered: true,
        whatsAppDelivered: true,
      );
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
    await tester.pumpAndSettle();

    expect(submitted, hasLength(1));
    expect(submitted.first.fullName, 'Amina Bekele');
    expect(submitted.first.schoolName, 'Fenote Raey Academy');
    expect(submitted.first.schoolId, 'TB-001');
    expect(find.text('Form submitted successfully'), findsOneWidget);
    expect(find.textContaining('Keep this ticket number'), findsOneWidget);
    expect(find.text(ProductSupportBrand.supportEmail), findsNothing);
    expect(find.textContaining('WhatsApp'), findsNothing);
    expect(find.text('Submit to Majo Bridge Technologies'), findsNothing);
  });

  testWidgets('failed submit stays on the form', (tester) async {
    tester.view.physicalSize = const Size(1200, 2800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);

    ProductSupportService.debugSubmit = (ticket) async =>
        ProductSupportSubmitResult(
          ticket: ticket,
          emailDelivered: true,
          whatsAppDelivered: false,
        );

    await tester.pumpWidget(
      const MaterialApp(home: ProductSupportFormScreen()),
    );
    await tester.pumpAndSettle();

    Future<void> fill(String label, String value) async {
      final field = find.widgetWithText(TextFormField, label);
      await tester.ensureVisible(field);
      await tester.enterText(field, value);
    }

    await fill('Full name *', 'Amina Bekele');
    await fill('Phone / WhatsApp *', '0911646444');
    await fill('School name *', 'Fenote Raey Academy');
    await fill('City / region *', 'Addis Ababa');
    await fill('Short title *', 'Cannot see LKG');
    await fill('Details *', 'Logged out and the section vanished.');
    await tester.ensureVisible(find.text('Submit to Majo Bridge Technologies'));
    await tester.tap(find.text('Submit to Majo Bridge Technologies'));
    await tester.pumpAndSettle();

    expect(find.text('Form submitted successfully'), findsNothing);
    expect(find.text('Submit to Majo Bridge Technologies'), findsOneWidget);
    expect(
      find.text('We could not submit your form. Please try again.'),
      findsOneWidget,
    );
  });
}
