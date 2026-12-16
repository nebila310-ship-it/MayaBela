import 'package:flutter/material.dart';

import 'package:mayabela/models/student_portal.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/cloud/document_store.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/student_account_service.dart';

class AdminStudentPortalSettingsScreen extends StatefulWidget {
  const AdminStudentPortalSettingsScreen({super.key});

  @override
  State<AdminStudentPortalSettingsScreen> createState() =>
      _AdminStudentPortalSettingsScreenState();
}

class _AdminStudentPortalSettingsScreenState
    extends State<AdminStudentPortalSettingsScreen> {
  bool _loaded = false;
  bool _enabled = true;
  int _minimumGrade = 7;
  bool _allowHomeworkUpload = true;
  bool _allowReportDownload = true;
  bool _allowStudentMessaging = false;
  bool _allowClassRank = false;
  bool _saving = false;
  final _tempPassword = TextEditingController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await SchoolRegistryService.instance.load();
    final schoolId = AuthService.activeSchoolId;
    final settings = StudentAccountService.instance.settingsForSchool(schoolId);
    var template = settings.tempPasswordTemplate;
    if (schoolId != null && schoolId.trim().isNotEmpty) {
      try {
        final secret = await DocumentStore().readDoc(
          collection: 'school_portal_secrets',
          docId: schoolId.trim().toUpperCase(),
        );
        final stored = secret?['tempPasswordTemplate']?.toString();
        if (stored != null) template = stored;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _enabled = settings.enabled;
      _minimumGrade = settings.minimumGrade;
      _allowHomeworkUpload = settings.allowHomeworkUpload;
      _allowReportDownload = settings.allowReportDownload;
      _allowStudentMessaging = settings.allowStudentMessaging;
      _allowClassRank = settings.allowClassRank;
      _tempPassword.text = template;
      _loaded = true;
    });
  }

  @override
  void dispose() {
    _tempPassword.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final schoolId = AuthService.activeSchoolId;
    if (schoolId == null || _saving) return;
    final school = SchoolRegistryService.instance.lookup(schoolId);
    if (school == null) return;

    setState(() => _saving = true);
    try {
      await DocumentStore().createOrUpdate(
        collection: 'school_portal_secrets',
        docId: schoolId.trim().toUpperCase(),
        data: {'tempPasswordTemplate': _tempPassword.text.trim()},
      );
    } catch (_) {}
    final updated = school.copyWith(
      studentPortal: StudentPortalSettings(
        enabled: _enabled,
        minimumGrade: _minimumGrade,
        tempPasswordTemplate: '',
        allowHomeworkUpload: _allowHomeworkUpload,
        allowReportDownload: _allowReportDownload,
        allowStudentMessaging: _allowStudentMessaging,
        allowClassRank: _allowClassRank,
      ),
    );
    await SchoolRegistryService.instance.updateSchool(updated);
    final result = await StudentAccountService.instance.syncEnrolledPortalAccess(
      schoolId: schoolId,
      actor: AuthService.currentUser?.username ?? 'admin',
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(result.savedMessage())),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return Scaffold(
        appBar: AppBar(title: const Text('Student Portal Settings')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Student Portal Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SwitchListTile(
            title: const Text('Enable Student Portal'),
            subtitle: Text(
              'Students in grade $_minimumGrade and above can sign in',
            ),
            value: _enabled,
            onChanged: (value) => setState(() => _enabled = value),
          ),
          ListTile(
            title: const Text('Minimum grade level'),
            subtitle: Text('Grade $_minimumGrade and above'),
            trailing: SizedBox(
              width: 120,
              child: DropdownButtonFormField<int>(
                initialValue: _minimumGrade,
                items: List.generate(12, (i) => i + 1)
                    .map(
                      (grade) => DropdownMenuItem(
                        value: grade,
                        child: Text('Grade $grade'),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => _minimumGrade = value);
                },
              ),
            ),
          ),
          const Padding(
            padding: EdgeInsets.only(top: 8, bottom: 8),
            child: Text(
              'Save applies this grade to students already enrolled. Students who now qualify receive a login. Students who fall below it lose login until the grade includes them again. A password they already chose is kept and turned back on. Open a student from the student list to copy that student\'s username and temporary password. Suspended, graduated, and transferred students stay as they are.',
            ),
          ),
          TextField(
            controller: _tempPassword,
            decoration: const InputDecoration(
              labelText: 'Temporary password template',
              helperText:
                  'This is the student login password until they change it. Use a unique 12+ character school template with upper, lower, number, and symbol. {year} becomes the current year.',
            ),
          ),
          const Divider(height: 32),
          SwitchListTile(
            title: const Text('Allow homework upload'),
            value: _allowHomeworkUpload,
            onChanged: (value) => setState(() => _allowHomeworkUpload = value),
          ),
          SwitchListTile(
            title: const Text('Allow report card download'),
            value: _allowReportDownload,
            onChanged: (value) => setState(() => _allowReportDownload = value),
          ),
          SwitchListTile(
            title: const Text('Allow student messaging'),
            value: _allowStudentMessaging,
            onChanged: (value) => setState(() => _allowStudentMessaging = value),
          ),
          SwitchListTile(
            title: const Text('Show class rank'),
            value: _allowClassRank,
            onChanged: (value) => setState(() => _allowClassRank = value),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(
              _saving ? 'Applying to enrolled students…' : 'Save settings',
            ),
          ),
        ],
      ),
    );
  }
}
