import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/product_support_service.dart';
import 'package:mayabela/services/product_support_ticket.dart';

/// Branded MajoBridge Smart OS support and comments form.
class ProductSupportFormScreen extends StatefulWidget {
  const ProductSupportFormScreen({super.key, this.initialSchoolId});

  final String? initialSchoolId;

  static Future<void> open(BuildContext context, {String? schoolId}) {
    return Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ProductSupportFormScreen(initialSchoolId: schoolId),
      ),
    );
  }

  @override
  State<ProductSupportFormScreen> createState() =>
      _ProductSupportFormScreenState();
}

class _ProductSupportFormScreenState extends State<ProductSupportFormScreen> {
  static const _navy = Color(0xFF0B3D4A);
  static const _teal = Color(0xFF0F766E);

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _fullName;
  late final TextEditingController _phone;
  late final TextEditingController _email;
  late final TextEditingController _schoolName;
  late final TextEditingController _schoolId;
  late final TextEditingController _city;
  late final TextEditingController _campus;
  late final TextEditingController _summary;
  late final TextEditingController _details;

  late String _role;
  late String _requestType;
  late String _module;
  late String _urgency;
  bool _busy = false;
  bool _submitted = false;
  String? _ticketId;

  AppStrings get s => AppLocale.instance.strings;

  bool get _signedIn => AuthService.currentUser != null;

  String get _defaultRequestType => _signedIn
      ? ProductSupportTicket.requestTypes.first
      : 'Login / access problem';

  @override
  void initState() {
    super.initState();
    final prefill = ProductSupportService.instance.prefill(
      schoolIdHint: widget.initialSchoolId,
    );
    _fullName = TextEditingController(text: prefill.fullName);
    _phone = TextEditingController(text: prefill.phone);
    _email = TextEditingController(text: prefill.email);
    _schoolName = TextEditingController(text: prefill.schoolName);
    _schoolId = TextEditingController(text: prefill.schoolId);
    _city = TextEditingController(text: prefill.city);
    _campus = TextEditingController(text: prefill.campus);
    _summary = TextEditingController();
    _details = TextEditingController();
    _role = ProductSupportTicket.roles.contains(prefill.role)
        ? prefill.role
        : ProductSupportTicket.roles.first;
    _requestType = _defaultRequestType;
    _module = ProductSupportTicket.modules.first;
    _urgency = ProductSupportTicket.urgencies.first;
  }

  @override
  void dispose() {
    _fullName.dispose();
    _phone.dispose();
    _email.dispose();
    _schoolName.dispose();
    _schoolId.dispose();
    _city.dispose();
    _campus.dispose();
    _summary.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    final ticket = ProductSupportService.instance.ticketFrom(
      fullName: _fullName.text,
      role: _role,
      phone: _phone.text,
      email: _email.text,
      schoolName: _schoolName.text,
      schoolId: _schoolId.text,
      city: _city.text,
      campus: _campus.text,
      requestType: _requestType,
      module: _module,
      urgency: _urgency,
      summary: _summary.text,
      details: _details.text,
    );
    final result = await ProductSupportService.instance.submit(ticket);
    if (!mounted) return;
    if (result.delivered) {
      setState(() {
        _busy = false;
        _submitted = true;
        _ticketId = ticket.ticketId;
      });
      return;
    }
    setState(() => _busy = false);
    final messenger = ScaffoldMessenger.of(context);
    messenger.clearSnackBars();
    messenger.showSnackBar(
      SnackBar(
        backgroundColor: Colors.red.shade700,
        content: Text(s.productSupportSendFailed),
      ),
    );
  }

  void _resetForAnother() {
    _summary.clear();
    _details.clear();
    setState(() {
      _submitted = false;
      _ticketId = null;
      _requestType = _defaultRequestType;
      _module = ProductSupportTicket.modules.first;
      _urgency = ProductSupportTicket.urgencies.first;
    });
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final maxWidth = width < 720 ? width : 720.0;
    return Scaffold(
      backgroundColor: const Color(0xFFF1F5F4),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: _navy,
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: SafeArea(
              bottom: false,
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.arrow_back, color: Colors.white),
                  ),
                  const SizedBox(width: 8),
                  Image.asset(
                    ProductSupportBrand.logoAsset,
                    height: 52,
                    errorBuilder: (_, _, _) => const Icon(
                      Icons.account_balance,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          ProductSupportBrand.companyName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            height: 1.2,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          ProductSupportBrand.productName,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.88),
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: maxWidth),
                child: _submitted
                    ? _successView()
                    : Form(
                        key: _formKey,
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
                          children: [
                            _card(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    s.productSupportTitle,
                                    style: const TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                      color: _navy,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    s.productSupportIntro,
                                    style: TextStyle(
                                      fontSize: 14,
                                      height: 1.45,
                                      color: Colors.grey.shade800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            _section(
                              title: s.productSupportWhoSection,
                              children: [
                                _field(
                                  controller: _fullName,
                                  label: s.productSupportFullName,
                                  icon: Icons.person_outline,
                                  requiredField: true,
                                ),
                                _dropdown(
                                  label: s.productSupportRole,
                                  value: _role,
                                  items: ProductSupportTicket.roles,
                                  onChanged: (v) => setState(() => _role = v),
                                ),
                                _field(
                                  controller: _phone,
                                  label: s.productSupportPhone,
                                  icon: Icons.phone_outlined,
                                  requiredField: true,
                                  keyboard: TextInputType.phone,
                                ),
                                _field(
                                  controller: _email,
                                  label: s.productSupportEmail,
                                  icon: Icons.alternate_email,
                                  keyboard: TextInputType.emailAddress,
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            _section(
                              title: s.productSupportSchoolSection,
                              children: [
                                _field(
                                  controller: _schoolName,
                                  label: s.productSupportSchoolName,
                                  icon: Icons.school_outlined,
                                  requiredField: true,
                                ),
                                _field(
                                  controller: _schoolId,
                                  label: s.schoolId,
                                  icon: Icons.badge_outlined,
                                ),
                                _field(
                                  controller: _city,
                                  label: s.productSupportCity,
                                  icon: Icons.location_city_outlined,
                                  requiredField: true,
                                ),
                                _field(
                                  controller: _campus,
                                  label: s.productSupportCampus,
                                  icon: Icons.apartment_outlined,
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),
                            _section(
                              title: s.productSupportRequestSection,
                              children: [
                                _dropdown(
                                  label: s.productSupportRequestType,
                                  value: _requestType,
                                  items: _signedIn
                                      ? ProductSupportTicket.requestTypes
                                      : const ['Login / access problem'],
                                  onChanged: (v) =>
                                      setState(() => _requestType = v),
                                ),
                                _dropdown(
                                  label: s.productSupportModule,
                                  value: _module,
                                  items: ProductSupportTicket.modules,
                                  onChanged: (v) => setState(() => _module = v),
                                ),
                                _dropdown(
                                  label: s.productSupportUrgency,
                                  value: _urgency,
                                  items: ProductSupportTicket.urgencies,
                                  onChanged: (v) =>
                                      setState(() => _urgency = v),
                                ),
                                _field(
                                  controller: _summary,
                                  label: s.productSupportSummary,
                                  icon: Icons.short_text,
                                  requiredField: true,
                                ),
                                _field(
                                  controller: _details,
                                  label: s.productSupportDetails,
                                  icon: Icons.edit_note_outlined,
                                  requiredField: true,
                                  maxLines: 6,
                                ),
                              ],
                            ),
                            const SizedBox(height: 18),
                            FilledButton.icon(
                              onPressed: _busy ? null : _submit,
                              icon: _busy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Icon(Icons.send_rounded),
                              label: Text(s.productSupportSubmit),
                              style: FilledButton.styleFrom(
                                backgroundColor: _teal,
                                foregroundColor: Colors.white,
                                minimumSize: const Size.fromHeight(52),
                                textStyle: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              s.productSupportSubmitNote,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                height: 1.4,
                                color: Colors.grey.shade700,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _successView() {
    final ticketId = _ticketId ?? '';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
      children: [
        _card(
          child: Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF99F6E4)),
                ),
                child: const Icon(Icons.check_rounded, color: _teal, size: 40),
              ),
              const SizedBox(height: 18),
              Text(
                s.productSupportSuccessTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: _navy,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                s.productSupportSuccessBody(ticketId),
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.45,
                  color: Colors.grey.shade800,
                ),
              ),
              const SizedBox(height: 22),
              FilledButton(
                onPressed: _resetForAnother,
                style: FilledButton.styleFrom(
                  backgroundColor: _teal,
                  foregroundColor: Colors.white,
                  minimumSize: const Size.fromHeight(48),
                  textStyle: const TextStyle(fontWeight: FontWeight.w700),
                ),
                child: Text(s.productSupportSendAnother),
              ),
              if (Navigator.of(context).canPop()) ...[
                const SizedBox(height: 10),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _navy,
                    minimumSize: const Size.fromHeight(48),
                    textStyle: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  child: Text(s.done),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: const Border(top: BorderSide(color: _teal, width: 8)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _section({required String title, required List<Widget> children}) {
    return _card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: _navy,
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            children[i],
          ],
        ],
      ),
    );
  }

  Widget _field({
    required TextEditingController controller,
    required String label,
    required IconData icon,
    bool requiredField = false,
    int maxLines = 1,
    TextInputType? keyboard,
  }) {
    return TextFormField(
      controller: controller,
      maxLines: maxLines,
      minLines: maxLines > 1 ? 4 : 1,
      keyboardType: keyboard,
      textCapitalization: maxLines > 1
          ? TextCapitalization.sentences
          : TextCapitalization.words,
      validator: (value) {
        if (!requiredField) return null;
        if ((value ?? '').trim().isEmpty) return s.productSupportRequired;
        return null;
      },
      decoration: InputDecoration(
        labelText: requiredField ? '$label *' : label,
        prefixIcon: Icon(icon, color: _teal),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _teal, width: 1.6),
        ),
      ),
    );
  }

  Widget _dropdown({
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String> onChanged,
  }) {
    return InputDecorator(
      decoration: InputDecoration(
        labelText: '$label *',
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _teal, width: 1.6),
        ),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          isExpanded: true,
          value: value,
          items: [
            for (final item in items)
              DropdownMenuItem(value: item, child: Text(item)),
          ],
          onChanged: (next) {
            if (next != null) onChanged(next);
          },
        ),
      ),
    );
  }
}
