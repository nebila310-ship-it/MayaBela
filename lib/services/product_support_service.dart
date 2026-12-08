import 'package:url_launcher/url_launcher.dart';

import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/product_support_ticket.dart';
import 'package:mayabela/services/school_registry_service.dart';

typedef ProductSupportUriLauncher = Future<bool> Function(Uri uri);

class ProductSupportSubmitResult {
  const ProductSupportSubmitResult({
    required this.ticket,
    required this.whatsAppOpened,
    required this.emailOpened,
  });

  final ProductSupportTicket ticket;
  final bool whatsAppOpened;
  final bool emailOpened;

  bool get delivered => whatsAppOpened || emailOpened;
}

/// Builds a ticket from the signed-in session and opens WhatsApp + email.
class ProductSupportService {
  ProductSupportService._();

  static final instance = ProductSupportService._();

  /// Tests replace this to avoid launching WhatsApp / mail.
  static ProductSupportUriLauncher? debugLauncher;

  ProductSupportPrefill prefill({String? schoolIdHint}) {
    final user = AuthService.currentUser;
    final schoolId =
        (schoolIdHint ?? AuthService.activeSchoolId ?? user?.schoolId ?? '')
            .trim();
    final school = schoolId.isEmpty
        ? null
        : SchoolRegistryService.instance.lookup(schoolId);
    final campuses = schoolId.isEmpty
        ? const <String>[]
        : SchoolRegistryService.instance.campusesForSchool(schoolId);
    final name = (user?.fullName ?? '').trim();
    return ProductSupportPrefill(
      fullName: name.isNotEmpty ? name : (user?.username ?? ''),
      role: ProductSupportTicket.roleLabelForKey(
        AuthService.isAdministrationStaff
            ? AuthService.roleStaff
            : user?.roleKey,
      ),
      phone: (user?.phone ?? '').trim(),
      email: (user?.email ?? '').trim(),
      schoolName: (school?.name ?? '').trim(),
      schoolId: schoolId,
      city: (school?.city ?? '').trim(),
      campus: campuses.isEmpty ? '' : campuses.first,
    );
  }

  ProductSupportTicket ticketFrom({
    required String fullName,
    required String role,
    required String phone,
    required String email,
    required String schoolName,
    required String schoolId,
    required String city,
    required String campus,
    required String requestType,
    required String module,
    required String urgency,
    required String summary,
    required String details,
    DateTime? submittedAt,
  }) {
    final at = submittedAt ?? DateTime.now().toUtc();
    return ProductSupportTicket(
      ticketId: ProductSupportTicket.newTicketId(at),
      submittedAt: at,
      fullName: fullName.trim(),
      role: role.trim(),
      phone: phone.trim(),
      email: email.trim(),
      schoolName: schoolName.trim(),
      schoolId: schoolId.trim(),
      city: city.trim(),
      campus: campus.trim(),
      requestType: requestType.trim(),
      module: module.trim(),
      urgency: urgency.trim(),
      summary: summary.trim(),
      details: details.trim(),
    );
  }

  Future<ProductSupportSubmitResult> submit(ProductSupportTicket ticket) async {
    final launcher = debugLauncher ?? _launch;
    final whatsAppOpened = await launcher(ticket.whatsAppUri);
    final emailOpened = await launcher(ticket.mailtoUri);
    return ProductSupportSubmitResult(
      ticket: ticket,
      whatsAppOpened: whatsAppOpened,
      emailOpened: emailOpened,
    );
  }

  static Future<bool> _launch(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}

class ProductSupportPrefill {
  const ProductSupportPrefill({
    required this.fullName,
    required this.role,
    required this.phone,
    required this.email,
    required this.schoolName,
    required this.schoolId,
    required this.city,
    required this.campus,
  });

  final String fullName;
  final String role;
  final String phone;
  final String email;
  final String schoolName;
  final String schoolId;
  final String city;
  final String campus;
}
