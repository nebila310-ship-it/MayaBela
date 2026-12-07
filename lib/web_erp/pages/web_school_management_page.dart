import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/models/academic_term.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';
import 'package:mayabela/web_erp/widgets/web_erp_related_tools.dart';
import 'package:mayabela/widgets/academic_terms_editor.dart';
import 'package:mayabela/widgets/school_grade_level_picker.dart';

/// School profile / academic year / contact — replaces the old placeholder.
class WebSchoolManagementPage extends StatefulWidget {
  const WebSchoolManagementPage({super.key});

  @override
  State<WebSchoolManagementPage> createState() =>
      _WebSchoolManagementPageState();
}

class _WebSchoolManagementPageState extends State<WebSchoolManagementPage> {
  final _name = TextEditingController();
  final _city = TextEditingController();
  final _academicYear = TextEditingController();
  final _address = TextEditingController();
  final _officePhone = TextEditingController();
  final _adminPhone = TextEditingController();
  final _notes = TextEditingController();
  bool _saving = false;
  String? _error;
  final Set<String> _gradeLevels = {};
  List<AcademicTerm> _terms = const [];

  SchoolRecord? get _school {
    final id = AuthService.activeSchoolId;
    if (id == null) return null;
    return SchoolRegistryService.instance.lookup(id);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final school = _school;
    if (school == null) return;
    _name.text = school.name;
    _city.text = school.city ?? '';
    _academicYear.text = school.academicYear ?? '';
    _address.text = school.address ?? '';
    _officePhone.text = school.officePhone ?? '';
    _adminPhone.text = school.adminContactPhone ?? '';
    _notes.text = school.notes ?? '';
    _gradeLevels
      ..clear()
      ..addAll(school.gradeLevels);
    _terms = List.from(school.academicTerms);
  }

  @override
  void dispose() {
    _name.dispose();
    _city.dispose();
    _academicYear.dispose();
    _address.dispose();
    _officePhone.dispose();
    _adminPhone.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final school = _school;
    if (school == null) {
      setState(() => _error = 'No active school in this session.');
      return;
    }
    final name = _name.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'School name is required.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    await SchoolRegistryService.instance.updateSchool(
      school.copyWith(
        name: name,
        city: _city.text.trim().isEmpty ? null : _city.text.trim(),
        academicYear: _academicYear.text.trim().isEmpty
            ? null
            : _academicYear.text.trim(),
        address: _address.text.trim().isEmpty ? null : _address.text.trim(),
        officePhone: _officePhone.text.trim().isEmpty
            ? null
            : _officePhone.text.trim(),
        adminContactPhone: _adminPhone.text.trim().isEmpty
            ? null
            : _adminPhone.text.trim(),
        notes: _notes.text.trim().isEmpty ? null : _notes.text.trim(),
        gradeLevels: SchoolGradeCatalog.all
            .where(_gradeLevels.contains)
            .followedBy(
              _gradeLevels.where((g) => !SchoolGradeCatalog.all.contains(g)),
            )
            .toList(),
        academicTerms: List.from(_terms),
      ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(tr('School profile saved'))));
  }

  @override
  Widget build(BuildContext context) {
    final school = _school;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr('School Management'), style: WebErpTheme.sectionTitle(context)),
          const SizedBox(height: 8),
          Text(
            school == null
                ? 'No school loaded for this session.'
                : 'School ID ${school.id} · ${school.campuses.length} campus(es) · ${school.gradeLevels.length} grade levels',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 20),
          if (school == null)
            Text(tr('Sign in as a school owner to edit the profile.'))
          else
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
              decoration: WebErpTheme.cardDecoration(context),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _name,
                    decoration: InputDecoration(
                      labelText: tr('School name'),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _city,
                          decoration: InputDecoration(
                            labelText: tr('City'),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _academicYear,
                          decoration: InputDecoration(
                            labelText: tr('Academic year'),
                            hintText: '2025/2026',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _address,
                    decoration: InputDecoration(
                      labelText: tr('Address'),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _officePhone,
                          decoration: InputDecoration(
                            labelText: tr('Office phone'),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: TextField(
                          controller: _adminPhone,
                          decoration: InputDecoration(
                            labelText: tr('Admin contact phone'),
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _notes,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: tr('Notes'),
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Campuses: ${school.campuses.join(", ")}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  SchoolGradeLevelPicker(
                    selected: _gradeLevels,
                    dark: false,
                    onChanged: (next) => setState(() {
                      _gradeLevels
                        ..clear()
                        ..addAll(next);
                    }),
                  ),
                  const SizedBox(height: 16),
                  AcademicTermsEditor(
                    terms: _terms,
                    onChanged: (next) => setState(() => _terms = next),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: const TextStyle(color: Colors.red)),
                  ],
                  const SizedBox(height: 16),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: FilledButton.icon(
                      onPressed: _saving ? null : _save,
                      icon: _saving
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.save_outlined),
                      label: Text(tr('Save school profile')),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          const WebErpRelatedToolsCard(
            title: 'Campuses',
            tools: [
              WebErpRelatedTool(
                routeId: 'campus',
                label: 'Campus list',
                icon: Icons.location_city_outlined,
                subtitle: 'The only campus list — rooms and CCTV sites live there',
              ),
              WebErpRelatedTool(
                routeId: 'cctv',
                label: 'CCTV',
                icon: Icons.videocam_outlined,
                subtitle: 'Wire camera URLs that sync to staff desks',
              ),
              WebErpRelatedTool(
                routeId: 'timetable',
                label: 'Timetable',
                icon: Icons.calendar_view_week,
                subtitle: 'Rooms and substitute teachers on class slots',
              ),
            ],
          ),
          const SizedBox(height: 16),
          const WebErpRelatedToolsCard(
            title: 'Student portal',
            tools: [
              WebErpRelatedTool(
                routeId: 'student_portal_settings',
                label: 'Student portal settings',
                icon: Icons.tune,
                subtitle: 'What students can see and do in their app',
              ),
              WebErpRelatedTool(
                routeId: 'student_password_resets',
                label: 'Student password requests',
                icon: Icons.lock_reset,
                subtitle: 'Approve student reset requests',
              ),
            ],
          ),
        ],
      ),
    );
  }
}
