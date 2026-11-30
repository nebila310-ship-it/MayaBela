import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/web_erp/widgets/approval_flow_lane.dart';
import 'package:mayabela/widgets/staff_role_labels.dart';

/// Owner / Full Access picker for who reviews then who approves draft exams.
class ExamPaperWorkflowConfigCard extends StatefulWidget {
  const ExamPaperWorkflowConfigCard({super.key, this.compact = false});

  final bool compact;

  @override
  State<ExamPaperWorkflowConfigCard> createState() =>
      _ExamPaperWorkflowConfigCardState();
}

class _ExamPaperWorkflowConfigCardState
    extends State<ExamPaperWorkflowConfigCard> {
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
      _reviewer = _catalog.examPaperReviewerRoleKey();
      _approver = _catalog.examPaperApproverRoleKey();
      _loaded = true;
    });
  }

  List<StaffRole> get _choices => _catalog.examPaperWorkflowRoleChoices();

  bool get _canEdit => _catalog.currentUserCanConfigureExamPaperWorkflow;

  Future<void> _save() async {
    if (!_canEdit || _saving) return;
    setState(() => _saving = true);
    final err = await _catalog.setExamPaperWorkflow(
      reviewerRoleKey: _reviewer,
      approverRoleKey: _approver,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          err == null
              ? 'Draft exam workflow saved.'
              : err == 'not_allowed'
                  ? 'Only the school owner or Full Access can set this workflow.'
                  : 'Could not save workflow ($err).',
        ),
        backgroundColor: err == null ? Colors.green : Colors.red.shade700,
      ),
    );
  }

  Widget _officePicker({
    required String field,
    required String value,
    required ValueChanged<String> onChanged,
  }) {
    final s = AppLocale.instance.strings;
    final items = [
      for (final role in _choices)
        DropdownMenuItem(
          value: role.key,
          child: Text(staffRoleLabel(role, s), overflow: TextOverflow.ellipsis),
        ),
    ];
    var selected = value;
    if (items.every((item) => item.value != selected) && _choices.isNotEmpty) {
      selected = _choices.first.key;
    }
    return DropdownButtonFormField<String>(
      key: ValueKey('$field-$selected'),
      initialValue: selected,
      isExpanded: true,
      isDense: true,
      decoration: const InputDecoration(
        isDense: true,
        border: OutlineInputBorder(),
        contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      ),
      items: items,
      onChanged: _canEdit
          ? (next) {
              if (next == null) return;
              onChanged(next);
            }
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const SizedBox(
        height: 48,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_choices.isNotEmpty) {
      if (_choices.every((role) => role.key != _reviewer)) {
        _reviewer = _choices.first.key;
      }
      if (_choices.every((role) => role.key != _approver)) {
        _approver = _choices.first.key;
      }
    }

    return Card(
      child: Padding(
        padding: EdgeInsets.all(widget.compact ? 12 : 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Draft exam workflow',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: widget.compact ? 14 : 16,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Follow the arrows. A teacher prepares an exam for a class and '
              'subject. The selected offices review and approve it. Then staff '
              'can print it. Parents never see the paper.',
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 16),
            ApprovalFlowLane(
              steps: [
                const ApprovalFlowStep(
                  title: 'Teacher prepares',
                  caption: 'Draft an exam for one class and subject.',
                  icon: Icons.edit_note_outlined,
                  tone: ApprovalFlowTone.start,
                ),
                ApprovalFlowStep(
                  title: 'Reviewed by',
                  caption: 'This office checks the paper first.',
                  icon: Icons.rate_review_outlined,
                  child: _officePicker(
                    field: 'exam-reviewer',
                    value: _reviewer,
                    onChanged: (value) => setState(() => _reviewer = value),
                  ),
                ),
                ApprovalFlowStep(
                  title: 'Approved by',
                  caption: 'This office marks it ready for print.',
                  icon: Icons.verified_outlined,
                  child: _officePicker(
                    field: 'exam-approver',
                    value: _approver,
                    onChanged: (value) => setState(() => _approver = value),
                  ),
                ),
                const ApprovalFlowStep(
                  title: 'Ready for print',
                  caption: 'Staff print or sit it. Never shown to parents.',
                  icon: Icons.print_outlined,
                  tone: ApprovalFlowTone.finish,
                ),
              ],
              footer: _canEdit
                  ? Wrap(
                      alignment: WrapAlignment.end,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        Icon(
                          Icons.east_rounded,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        Text(
                          'Then save this path',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        FilledButton.icon(
                          onPressed: _saving ? null : _save,
                          icon: _saving
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.save_outlined, size: 18),
                          label: Text(_saving ? 'Saving…' : 'Save workflow'),
                        ),
                      ],
                    )
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}
