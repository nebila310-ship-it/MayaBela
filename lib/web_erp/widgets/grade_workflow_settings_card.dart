import 'package:flutter/material.dart';

import 'package:mayabela/models/grade_workflow.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/services/school_registry_service.dart';

/// Owner / Full Access picker for who must approve grades before parents see them.
class GradeWorkflowSettingsCard extends StatefulWidget {
  const GradeWorkflowSettingsCard({super.key, this.compact = false});

  final bool compact;

  @override
  State<GradeWorkflowSettingsCard> createState() =>
      _GradeWorkflowSettingsCardState();
}

class _GradeWorkflowSettingsCardState extends State<GradeWorkflowSettingsCard> {
  bool _requireApproval = true;
  bool _notifyApprovers = true;
  bool _notifyTeacher = true;
  bool _notifyParents = true;
  final _selectedRoles = <GradeApprovalRole>{GradeApprovalRole.admin};
  bool _loaded = false;

  bool get _canEdit =>
      SchoolRoleCatalogService.instance.currentUserCanConfigureLessonPlanWorkflow;

  @override
  void initState() {
    super.initState();
    final schoolId = AuthService.activeSchoolId;
    final school =
        schoolId != null ? SchoolRegistryService.instance.lookup(schoolId) : null;
    final settings = school?.gradeWorkflow ?? const GradeWorkflowSettings();
    _requireApproval = settings.requireApproval;
    _notifyApprovers = settings.notifyApproversOnSubmit;
    _notifyTeacher = settings.notifyTeacherOnDecision;
    _notifyParents = settings.notifyParentsOnPublish;
    _selectedRoles
      ..clear()
      ..addAll(settings.approvalChain);
    _loaded = true;
  }

  Future<void> _save() async {
    if (!_canEdit) return;
    final schoolId = AuthService.activeSchoolId;
    if (schoolId == null) return;
    final school = SchoolRegistryService.instance.lookup(schoolId);
    if (school == null) return;

    final chain = _selectedRoles.isEmpty
        ? const [GradeApprovalRole.admin]
        : GradeApprovalRole.values
            .where((role) => _selectedRoles.contains(role))
            .toList();

    school.gradeWorkflow = GradeWorkflowSettings(
      requireApproval: _requireApproval,
      approvalChain: chain,
      notifyApproversOnSubmit: _notifyApprovers,
      notifyTeacherOnDecision: _notifyTeacher,
      notifyParentsOnPublish: _notifyParents,
    );
    await SchoolRegistryService.instance.updateSchool(school);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Grade approval settings saved.'),
        backgroundColor: Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) return const SizedBox.shrink();
    return Card(
      child: Padding(
        padding: EdgeInsets.all(widget.compact ? 12 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Grade approval workflow',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: widget.compact ? 14 : 16,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Teachers enter marks. Each office in the chain approves before '
              'parents see the grade.',
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Require approval before publishing'),
              value: _requireApproval,
              onChanged: _canEdit
                  ? (value) => setState(() => _requireApproval = value)
                  : null,
            ),
            const Text(
              'Approval levels (in order)',
              style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
            ),
            for (final role in GradeApprovalRole.values)
              CheckboxListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(role.label),
                value: _selectedRoles.contains(role),
                onChanged: _canEdit
                    ? (value) {
                        setState(() {
                          if (value == true) {
                            _selectedRoles.add(role);
                          } else {
                            _selectedRoles.remove(role);
                          }
                        });
                      }
                    : null,
              ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Notify approvers on submission'),
              value: _notifyApprovers,
              onChanged: _canEdit
                  ? (value) => setState(() => _notifyApprovers = value)
                  : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Notify teacher on approve/reject'),
              value: _notifyTeacher,
              onChanged: _canEdit
                  ? (value) => setState(() => _notifyTeacher = value)
                  : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Notify parents when grades are published'),
              value: _notifyParents,
              onChanged: _canEdit
                  ? (value) => setState(() => _notifyParents = value)
                  : null,
            ),
            if (_canEdit)
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: _save,
                  child: const Text('Save workflow'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
