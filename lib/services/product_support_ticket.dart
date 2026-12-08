/// Majo Bridge Technologies product-support ticket.
///
/// Submit opens WhatsApp [whatsAppUri] and email [mailtoUri] so the
/// message reaches [supportEmail] and [whatsAppE164] directly.
class ProductSupportBrand {
  ProductSupportBrand._();

  static const companyName = 'Majo Bridge Technologies';
  static const productName = 'MajoBridge Smart OS';
  static const legalName = 'Majo Bridge Technologies and Events PLC';
  static const supportEmail = 'majobridgetech@gmail.com';
  static const whatsAppE164 = '+251911646444';
  static const whatsAppDisplay = '+251 911 646 444';
  static const logoAsset = 'assets/branding/majo_bridge_logo.png';

  static String get whatsAppDigits =>
      whatsAppE164.replaceAll(RegExp(r'\D'), '');
}

class ProductSupportTicket {
  const ProductSupportTicket({
    required this.ticketId,
    required this.submittedAt,
    required this.fullName,
    required this.role,
    required this.phone,
    required this.email,
    required this.schoolName,
    required this.schoolId,
    required this.city,
    required this.campus,
    required this.requestType,
    required this.module,
    required this.urgency,
    required this.summary,
    required this.details,
  });

  final String ticketId;
  final DateTime submittedAt;
  final String fullName;
  final String role;
  final String phone;
  final String email;
  final String schoolName;
  final String schoolId;
  final String city;
  final String campus;
  final String requestType;
  final String module;
  final String urgency;
  final String summary;
  final String details;

  static const requestTypes = [
    'Difficulty using the system',
    'Comment / suggestion',
    'Login / access problem',
    'Billing / licence',
    'Feature request',
    'Other',
  ];

  static const roles = [
    'School owner / proprietor',
    'Director / principal',
    'School admin',
    'Teacher',
    'Administration staff',
    'Parent',
    'Student',
    'Driver',
    'Other',
  ];

  static const modules = [
    'Login / password',
    'Academics / classes',
    'Grades / exams',
    'Fees / finance',
    'Transport / bus',
    'Parent portal',
    'Teacher portal',
    'Payroll / HR',
    'Messages',
    'Other',
  ];

  static const urgencies = ['Normal', 'Urgent', 'Blocking my work'];

  static const sheetHeaders = [
    'Ticket ID',
    'Submitted at',
    'Full name',
    'Role',
    'Phone',
    'Email',
    'School name',
    'School ID',
    'City',
    'Campus',
    'Request type',
    'Module',
    'Urgency',
    'Summary',
    'Details',
    'Product',
    'Company',
  ];

  static String newTicketId(DateTime at) {
    final y = at.year.toString().padLeft(4, '0');
    final m = at.month.toString().padLeft(2, '0');
    final d = at.day.toString().padLeft(2, '0');
    final h = at.hour.toString().padLeft(2, '0');
    final min = at.minute.toString().padLeft(2, '0');
    final s = at.second.toString().padLeft(2, '0');
    return 'MBOS-$y$m$d-$h$min$s';
  }

  static String roleLabelForKey(String? roleKey) {
    return switch (roleKey) {
      'admin' => 'School admin',
      'staff' => 'Administration staff',
      'teacher' => 'Teacher',
      'parent' => 'Parent',
      'student' => 'Student',
      'driver' => 'Driver',
      _ => 'Other',
    };
  }

  String get formattedWhen {
    final at = submittedAt.toUtc();
    final y = at.year.toString().padLeft(4, '0');
    final m = at.month.toString().padLeft(2, '0');
    final d = at.day.toString().padLeft(2, '0');
    final h = at.hour.toString().padLeft(2, '0');
    final min = at.minute.toString().padLeft(2, '0');
    return '$y-$m-$d $h:$min UTC';
  }

  String get emailSubject =>
      '[${ProductSupportBrand.productName}] $requestType — $schoolName — $fullName';

  String get messageBody {
    final campusLine = campus.trim().isEmpty ? '—' : campus.trim();
    final emailLine = email.trim().isEmpty ? '—' : email.trim();
    final schoolIdLine = schoolId.trim().isEmpty ? '—' : schoolId.trim();
    return '''
${ProductSupportBrand.productName} support ticket
${ProductSupportBrand.companyName}

Ticket: $ticketId
Submitted: $formattedWhen

WHO FILLED THIS FORM
Name: $fullName
Role: $role
Phone: $phone
Email: $emailLine

SCHOOL
School name: $schoolName
School ID: $schoolIdLine
City / region: $city
Campus: $campusLine

REQUEST
Type: $requestType
Module: $module
Urgency: $urgency
Title: $summary

Details:
$details

Please reply on WhatsApp ${ProductSupportBrand.whatsAppDisplay} or ${ProductSupportBrand.supportEmail}.
'''
        .trim();
  }

  Uri get whatsAppUri {
    return Uri.parse(
      'https://wa.me/${ProductSupportBrand.whatsAppDigits}'
      '?text=${Uri.encodeComponent(messageBody)}',
    );
  }

  Uri get mailtoUri {
    return Uri(
      scheme: 'mailto',
      path: ProductSupportBrand.supportEmail,
      queryParameters: {'subject': emailSubject, 'body': messageBody},
    );
  }

  String get sheetTsvRow {
    return [
      ticketId,
      formattedWhen,
      fullName,
      role,
      phone,
      email,
      schoolName,
      schoolId,
      city,
      campus,
      requestType,
      module,
      urgency,
      summary,
      details.replaceAll(RegExp(r'[\t\r\n]+'), ' '),
      ProductSupportBrand.productName,
      ProductSupportBrand.companyName,
    ].map(_tsvCell).join('\t');
  }

  static String sheetTsvHeader() => sheetHeaders.join('\t');

  static String _tsvCell(String value) {
    return value.replaceAll(RegExp(r'[\t\r\n]+'), ' ').trim();
  }

  Map<String, String> toFormFields() => {
    'ticket_id': ticketId,
    'submitted_at': formattedWhen,
    'full_name': fullName,
    'role': role,
    'phone': phone,
    'email': email,
    'school_name': schoolName,
    'school_id': schoolId,
    'city': city,
    'campus': campus,
    'request_type': requestType,
    'module': module,
    'urgency': urgency,
    'summary': summary,
    'details': details,
    'product': ProductSupportBrand.productName,
    'company': ProductSupportBrand.companyName,
  };
}
