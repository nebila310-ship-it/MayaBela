import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/models/grade_workflow.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/theme/classroom_palette.dart';
import 'package:mayabela/web_erp/widgets/approval_flow_lane.dart';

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
      SnackBar(
        content: Text(tr('Grade approval settings saved.')),
        backgroundColor: Colors.green,
      ),
    );
  }

  void _toggleRole(GradeApprovalRole role, bool selected) {
    setState(() {
      if (selected) {
        _selectedRoles.add(role);
      } else {
        _selectedRoles.remove(role);
      }
    });
  }

  Widget _officeChain(BuildContext context) {
    final offices = GradeApprovalRole.values;
    final arrowColor = ClassroomPalette.teal.withValues(
      alpha: _requireApproval ? 1 : 0.35,
    );
    return Column(
      children: [
        for (var i = 0; i < offices.length; i++) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Icon(Icons.south_rounded, size: 18, color: arrowColor),
            ),
          Align(
            child: _officeChip(context, offices[i]),
          ),
        ],
      ],
    );
  }

  Widget _officeChip(BuildContext context, GradeApprovalRole role) {
    final on = _requireApproval && _selectedRoles.contains(role);
    return FilterChip(
      selected: on,
      showCheckmark: true,
      label: Text(role.label),
      onSelected: _canEdit && _requireApproval
          ? (value) => _toggleRole(role, value)
          : null,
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
            Text(tr('Grade approval workflow'),
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: widget.compact ? 14 : 16,
              ),
            ),
            const SizedBox(height: 4),
            Text(tr('Follow the arrows. Teachers enter marks, each ticked office '
              'approves in order, then parents see the grade.'),
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Require approval before publishing')),
              value: _requireApproval,
              onChanged: _canEdit
                  ? (value) => setState(() => _requireApproval = value)
                  : null,
            ),
            ApprovalFlowLane(
              steps: [
                const ApprovalFlowStep(
                  title: 'Teacher enters marks',
                  caption: 'Hidden from parents until the chain finishes.',
                  icon: Icons.edit_outlined,
                  tone: ApprovalFlowTone.start,
                ),
                ApprovalFlowStep(
                  title: 'Reviewed and approved by',
                  caption: 'Tick every office that must sign, in this order.',
                  icon: Icons.account_tree_outlined,
                  child: _officeChain(context),
                ),
                const ApprovalFlowStep(
                  title: 'Parents see grades',
                  caption: 'Visible only after the last arrow.',
                  icon: Icons.family_restroom_outlined,
                  tone: ApprovalFlowTone.finish,
                ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Notify approvers on submission')),
              value: _notifyApprovers,
              onChanged: _canEdit
                  ? (value) => setState(() => _notifyApprovers = value)
                  : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Notify teacher on approve/reject')),
              value: _notifyTeacher,
              onChanged: _canEdit
                  ? (value) => setState(() => _notifyTeacher = value)
                  : null,
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr('Notify parents when grades are published')),
              value: _notifyParents,
              onChanged: _canEdit
                  ? (value) => setState(() => _notifyParents = value)
                  : null,
            ),
            if (_canEdit)
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: _save,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: Text(tr('Save workflow')),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
