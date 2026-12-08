import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/product_support_service.dart';
import 'package:mayabela/services/product_support_ticket.dart';
import 'package:mayabela/services/school_registry_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = null;
    SchoolRegistryService.instance.applyPersistedSchools(const []);
    ProductSupportService.debugSubmit = null;
  });

  tearDown(() {
    AuthService.currentUser = null;
    SchoolRegistryService.instance.applyPersistedSchools(const []);
    ProductSupportService.debugSubmit = null;
  });

  ProductSupportTicket sample() {
    return ProductSupportTicket(
      ticketId: 'MBOS-20261208-090000',
      submittedAt: DateTime.utc(2026, 12, 8, 9),
      fullName: 'Amina Bekele',
      role: 'Teacher',
      phone: '0911646444',
      email: 'amina@school.et',
      schoolName: 'Fenote Raey Academy',
      schoolId: 'TB-001',
      city: 'Addis Ababa',
      campus: 'Main Campus',
      requestType: 'Difficulty using the system',
      module: 'Academics / classes',
      urgency: 'Urgent',
      summary: 'LKG assignment disappeared',
      details: 'Assigned LKG A, logged out, it was gone.',
    );
  }

  test(
    'ticket body keeps who, school, and request without public reply line',
    () {
      final ticket = sample();
      expect(ticket.messageBody, contains('Amina Bekele'));
      expect(ticket.messageBody, contains('Fenote Raey Academy'));
      expect(ticket.messageBody, contains('TB-001'));
      expect(ticket.messageBody, contains('MajoBridge Smart OS'));
      expect(ticket.messageBody, contains('Majo Bridge Technologies'));
      expect(ticket.messageBody, isNot(contains('Please reply on WhatsApp')));
      expect(ticket.toFormFields()['ticket_id'], 'MBOS-20261208-090000');
      expect(ticket.toFormFields()['school_name'], 'Fenote Raey Academy');
    },
  );

  test('sheet row keeps who, school, and request columns', () {
    final ticket = sample();
    expect(ProductSupportTicket.sheetTsvHeader(), contains('School name'));
    expect(
      ticket.sheetTsvRow.split('\t'),
      hasLength(ProductSupportTicket.sheetHeaders.length),
    );
    expect(ticket.sheetTsvRow, contains('Amina Bekele'));
    expect(ticket.sheetTsvRow, contains('Fenote Raey Academy'));
    expect(ticket.sheetTsvRow, contains('MajoBridge Smart OS'));
  });

  test('prefill uses signed-in teacher and school', () {
    SchoolRegistryService.instance.applyPersistedSchools([
      SchoolRecord(
        id: 'TB-001',
        name: 'Fenote Raey Academy',
        city: 'Addis Ababa',
        campuses: const ['Main Campus'],
      ),
    ]);
    AuthService.currentUser = RegisteredUser(
      username: 'belen',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: 'TB-001',
      fullName: 'Miss Belen',
      phone: '0911000001',
      email: 'belen@school.et',
    );
    final prefill = ProductSupportService.instance.prefill();
    expect(prefill.fullName, 'Miss Belen');
    expect(prefill.role, 'Teacher');
    expect(prefill.schoolName, 'Fenote Raey Academy');
    expect(prefill.schoolId, 'TB-001');
    expect(prefill.city, 'Addis Ababa');
    expect(prefill.campus, 'Main Campus');
    expect(prefill.phone, '0911000001');
  });

  test('submit succeeds only when both channels are confirmed', () async {
    ProductSupportTicket? sent;
    ProductSupportService.debugSubmit = (ticket) async {
      sent = ticket;
      return ProductSupportSubmitResult(
        ticket: ticket,
        emailDelivered: true,
        whatsAppDelivered: true,
      );
    };
    final result = await ProductSupportService.instance.submit(sample());
    expect(result.delivered, isTrue);
    expect(result.emailDelivered, isTrue);
    expect(result.whatsAppDelivered, isTrue);
    expect(sent?.fullName, 'Amina Bekele');
  });

  test('submit fails if WhatsApp did not accept', () async {
    ProductSupportService.debugSubmit = (ticket) async =>
        ProductSupportSubmitResult(
          ticket: ticket,
          emailDelivered: true,
          whatsAppDelivered: false,
        );
    final result = await ProductSupportService.instance.submit(sample());
    expect(result.delivered, isFalse);
    expect(result.emailDelivered, isTrue);
    expect(result.whatsAppDelivered, isFalse);
  });
}
