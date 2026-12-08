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
    ProductSupportService.debugLauncher = null;
  });

  tearDown(() {
    AuthService.currentUser = null;
    SchoolRegistryService.instance.applyPersistedSchools(const []);
    ProductSupportService.debugLauncher = null;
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

  test('ticket WhatsApp and email go to Majo Bridge contacts', () {
    final ticket = sample();
    expect(ticket.whatsAppUri.host, 'wa.me');
    expect(ticket.whatsAppUri.path, '/251911646444');
    expect(
      ticket.whatsAppUri.queryParameters['text'],
      contains('Amina Bekele'),
    );
    expect(
      ticket.whatsAppUri.queryParameters['text'],
      contains('Fenote Raey Academy'),
    );
    expect(ticket.whatsAppUri.queryParameters['text'], contains('TB-001'));
    expect(
      ticket.whatsAppUri.queryParameters['text'],
      contains('MajoBridge Smart OS'),
    );
    expect(
      ticket.whatsAppUri.queryParameters['text'],
      contains('Majo Bridge Technologies'),
    );
    expect(ticket.mailtoUri.scheme, 'mailto');
    expect(ticket.mailtoUri.path, 'majobridgetech@gmail.com');
    expect(
      ticket.mailtoUri.queryParameters['subject'],
      contains('Fenote Raey Academy'),
    );
    expect(
      ticket.mailtoUri.queryParameters['body'],
      contains('LKG assignment disappeared'),
    );
  });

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

  test('submit launches WhatsApp then email', () async {
    final opened = <Uri>[];
    ProductSupportService.debugLauncher = (uri) async {
      opened.add(uri);
      return true;
    };
    final result = await ProductSupportService.instance.submit(sample());
    expect(result.delivered, isTrue);
    expect(opened, hasLength(2));
    expect(opened.first.host, 'wa.me');
    expect(opened.last.scheme, 'mailto');
    expect(opened.last.path, ProductSupportBrand.supportEmail);
  });
}
