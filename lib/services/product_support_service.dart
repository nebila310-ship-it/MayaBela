import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:mayabela/database/supabase/supabase_bootstrap.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/product_support_ticket.dart';
import 'package:mayabela/services/school_registry_service.dart';

typedef ProductSupportSubmitHook =
    Future<ProductSupportSubmitResult> Function(ProductSupportTicket ticket);

class ProductSupportSubmitResult {
  const ProductSupportSubmitResult({
    required this.ticket,
    required this.emailDelivered,
    required this.whatsAppDelivered,
  });

  final ProductSupportTicket ticket;
  final bool emailDelivered;
  final bool whatsAppDelivered;

  bool get delivered => emailDelivered && whatsAppDelivered;
}

/// Builds a ticket from the signed-in session and submits it silently.
class ProductSupportService {
  ProductSupportService._();

  static final instance = ProductSupportService._();

  /// Tests replace this to avoid calling the live support inbox.
  static ProductSupportSubmitHook? debugSubmit;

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
    final hook = debugSubmit;
    if (hook != null) return hook(ticket);
    try {
      if (!SupabaseBootstrap.isInitialized) {
        await SupabaseBootstrap.tryInitialize();
      }
      if (!SupabaseBootstrap.isInitialized) {
        return ProductSupportSubmitResult(
          ticket: ticket,
          emailDelivered: false,
          whatsAppDelivered: false,
        );
      }
      final res = await SupabaseBootstrap.client.functions.invoke(
        'product-support-ticket',
        body: ticket.toFormFields(),
      );
      return _resultFrom(ticket, res.data);
    } on FunctionException catch (e) {
      if (kDebugMode) {
        debugPrint('product support submit failed: ${e.status} ${e.details}');
      }
      return _resultFrom(ticket, e.details);
    } catch (e) {
      if (kDebugMode) {
        debugPrint('product support submit failed: $e');
      }
      return ProductSupportSubmitResult(
        ticket: ticket,
        emailDelivered: false,
        whatsAppDelivered: false,
      );
    }
  }

  static ProductSupportSubmitResult _resultFrom(
    ProductSupportTicket ticket,
    Object? data,
  ) {
    final map = _asMap(data);
    return ProductSupportSubmitResult(
      ticket: ticket,
      emailDelivered: map?['email'] == true,
      whatsAppDelivered: map?['whatsapp'] == true,
    );
  }

  static Map<String, dynamic>? _asMap(Object? data) {
    if (data is Map) return Map<String, dynamic>.from(data);
    if (data is String) {
      final text = data.trim();
      if (!text.startsWith('{')) return null;
      try {
        final decoded = jsonDecode(text);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return null;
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
