import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/widgets/staff_role_labels.dart';

/// Owner / Full Access picker for who reviews then who approves lesson plans.
class LessonPlanWorkflowConfigCard extends StatefulWidget {
  const LessonPlanWorkflowConfigCard({super.key, this.compact = false});

  final bool compact;

  @override
  State<LessonPlanWorkflowConfigCard> createState() =>
      _LessonPlanWorkflowConfigCardState();
}

class _LessonPlanWorkflowConfigCardState
    extends State<LessonPlanWorkflowConfigCard> {
  late String _reviewer;
  late String _approver;
  bool _loaded = false;
  bool _saving = false;

  SchoolRoleCatalogService get _catalog => SchoolRoleCatalogService.instance;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await _catalog.ensureLoaded();
    if (!mounted) return;
    setState(() {
      _reviewer = _catalog.lessonPlanReviewerRoleKey();
      _approver = _catalog.lessonPlanApproverRoleKey();
      _loaded = true;
    });
  }

  List<StaffRole> get _choices => _catalog.lessonPlanWorkflowRoleChoices();

  bool get _canEdit => _catalog.currentUserCanConfigureLessonPlanWorkflow;

  Future<void> _save() async {
    if (!_canEdit || _saving) return;
    setState(() => _saving = true);
    final err = await _catalog.setLessonPlanWorkflow(
      reviewerRoleKey: _reviewer,
      approverRoleKey: _approver,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          err == null
              ? 'Lesson plan workflow saved.'
              : err == 'not_allowed'
                  ? 'Only the school owner or Full Access can set this workflow.'
                  : 'Could not save workflow ($err).',
        ),
        backgroundColor: err == null ? Colors.green : Colors.red.shade700,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const SizedBox(height: 48, child: Center(child: CircularProgressIndicator()));
    }
    final s = AppLocale.instance.strings;
    final items = [
      for (final role in _choices)
        DropdownMenuItem(
          value: role.key,
          child: Text(staffRoleLabel(role, s)),
        ),
    ];
    if (items.every((item) => item.value != _reviewer) && _choices.isNotEmpty) {
      _reviewer = _choices.first.key;
    }
    if (items.every((item) => item.value != _approver) && _choices.isNotEmpty) {
      _approver = _choices.first.key;
    }

    return Card(
      child: Padding(
        padding: EdgeInsets.all(widget.compact ? 12 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Lesson plan workflow',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: widget.compact ? 14 : 16,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Teachers prepare a plan. The reviewer checks it, then the '
              'approver publishes it to parents. Pick both offices from the '
              'roles at this school.',
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              value: _reviewer,
              decoration: const InputDecoration(
                labelText: 'Reviewer',
                isDense: true,
              ),
              items: items,
              onChanged: _canEdit
                  ? (value) {
                      if (value == null) return;
                      setState(() => _reviewer = value);
                    }
                  : null,
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              value: _approver,
              decoration: const InputDecoration(
                labelText: 'Approver',
                isDense: true,
              ),
              items: items,
              onChanged: _canEdit
                  ? (value) {
                      if (value == null) return;
                      setState(() => _approver = value);
                    }
                  : null,
            ),
            if (_canEdit) ...[
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving ? 'Saving…' : 'Save workflow'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
