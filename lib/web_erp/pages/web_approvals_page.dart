import 'package:flutter/material.dart';

import 'package:mayabela/models/leave_request.dart';
import 'package:mayabela/screens/grade_approval_queue_screen.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/curriculum_service.dart';
import 'package:mayabela/services/enrollment_service.dart';
import 'package:mayabela/services/hr_workforce_service.dart';
import 'package:mayabela/services/leave_request_service.dart';
import 'package:mayabela/services/lesson_plan_service.dart';
import 'package:mayabela/services/rbac/module_access.dart';
import 'package:mayabela/services/school_content_sync_service.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/transfer_workflow_service.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';
import 'package:mayabela/web_erp/utils/web_viewport.dart';
import 'package:mayabela/web_erp/widgets/grade_workflow_settings_card.dart';
import 'package:mayabela/web_erp/widgets/lesson_plan_approval_desk.dart';

enum _ApprovalWorkflow { lessonPlans, grades }

/// Internal approvals hub: pick a workflow, then queue, history, and settings.
class WebApprovalsPage extends StatefulWidget {
  const WebApprovalsPage({super.key, this.onNavigate, this.embedded = false});

  final ValueChanged<String>? onNavigate;
  final bool embedded;

  @override
  State<WebApprovalsPage> createState() => _WebApprovalsPageState();
}

class _WebApprovalsPageState extends State<WebApprovalsPage> {
  _ApprovalWorkflow? _selected;

  String get _schoolId => AuthService.activeSchoolId ?? '';

  @override
  void initState() {
    super.initState();
    LessonPlanService.instance.ensureLoaded();
    CurriculumService.instance.ensureLoaded();
    LeaveRequestService.instance.ensureLoaded();
    HrWorkforceService.instance.ensureLoaded();
    EnrollmentService.instance.ensureSeeded();
  }

  @override
  Widget build(BuildContext context) {
    final narrow = WebViewport.isNarrow(context);
    return ListenableBuilder(
      listenable: Listenable.merge([
        LessonPlanService.instance,
        CurriculumService.instance,
        SchoolContentSyncService.instance,
        LeaveRequestService.instance,
        HrWorkforceService.instance,
        EnrollmentService.instance,
        TransferWorkflowService.instance,
      ]),
      builder: (context, _) {
        return ListView(
          padding: EdgeInsets.all(narrow ? 12 : 20),
          children: [
            if (!widget.embedded) ...[
            Text(
              'Approvals & workflow',
              style: WebErpTheme.sectionTitle(context),
            ),
            const SizedBox(height: 4),
            ],
            Text(
              'Internal review and approval. Open a workflow to see who is '
              'waiting, who already reviewed or approved, and to set the offices '
              'if you are the school owner.',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                _workflowCard(
                  context,
                  workflow: _ApprovalWorkflow.lessonPlans,
                  title: 'Lesson plans',
                  subtitle: 'Teacher prepares · reviewer · approver',
                  count: LessonPlanService.instance.pendingReviewCount(_schoolId),
                  icon: Icons.event_note_outlined,
                ),
                _workflowCard(
                  context,
                  workflow: _ApprovalWorkflow.grades,
                  title: 'Grade approval',
                  subtitle: 'Marks stay hidden from parents until approved',
                  count: SchoolDataService.instance.pendingGradeApprovalCount(
                    schoolId: _schoolId,
                  ),
                  icon: Icons.fact_check_outlined,
                ),
                if (ModuleAccess.canView('parents'))
                  _jumpCard(
                    context,
                    title: 'Parent links',
                    subtitle: 'Approve a parent to a student',
                    count: EnrollmentService.instance.pendingCountForCurrentUser(),
                    icon: Icons.family_restroom_outlined,
                    routeId: 'parents',
                  ),
                if (ModuleAccess.canView('transfers'))
                  _jumpCard(
                    context,
                    title: 'Transfers',
                    subtitle: 'Section Director requests · Vice Principal approves',
                    count: TransferWorkflowService.instance.pendingCount,
                    icon: Icons.swap_horiz_rounded,
                    routeId: 'transfers',
                  ),
                if (ModuleAccess.canView('student_affairs'))
                  _jumpCard(
                    context,
                    title: 'Student leave',
                    subtitle: 'Homeroom or Student Affairs decides',
                    count: LeaveRequestService.instance
                        .forSchool(_schoolId)
                        .where((r) => r.status == LeaveRequestStatus.pending)
                        .length,
                    icon: Icons.event_busy_outlined,
                    routeId: 'student_affairs',
                  ),
                if (ModuleAccess.canView('hr_workforce') ||
                    ModuleAccess.canView('hr'))
                  _jumpCard(
                    context,
                    title: 'Staff leave',
                    subtitle: 'HR workforce desk',
                    count: HrWorkforceService.instance
                        .snapshot(_schoolId)
                        .pendingLeave,
                    icon: Icons.event_available_outlined,
                    routeId: ModuleAccess.canView('hr_workforce')
                        ? 'hr_workforce'
                        : 'hr',
                  ),
              ],
            ),
            if (_selected != null) ...[
              const SizedBox(height: 20),
              _selectedDesk(context),
            ],
          ],
        );
      },
    );
  }

  Widget _workflowCard(
    BuildContext context, {
    required _ApprovalWorkflow workflow,
    required String title,
    required String subtitle,
    required int count,
    required IconData icon,
  }) {
    final selected = _selected == workflow;
    return SizedBox(
      width: 280,
      child: Material(
        color: selected
            ? Theme.of(context).colorScheme.primaryContainer
            : WebErpTheme.paperOf(context),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => setState(() {
            _selected = selected ? null : workflow;
          }),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon),
                    const Spacer(),
                    CircleAvatar(
                      radius: 14,
                      child: Text('$count'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _jumpCard(
    BuildContext context, {
    required String title,
    required String subtitle,
    required int count,
    required IconData icon,
    required String routeId,
  }) {
    return SizedBox(
      width: 280,
      child: Material(
        color: WebErpTheme.paperOf(context),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: widget.onNavigate == null
              ? null
              : () => widget.onNavigate!(routeId),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon),
                    const Spacer(),
                    CircleAvatar(
                      radius: 14,
                      child: Text('$count'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(title, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _selectedDesk(BuildContext context) {
    switch (_selected!) {
      case _ApprovalWorkflow.lessonPlans:
        return const LessonPlanApprovalDesk();
      case _ApprovalWorkflow.grades:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const GradeWorkflowSettingsCard(compact: true),
            const SizedBox(height: 16),
            Text(
              'Who reviewed and who approved',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Text(
              'Each mark shows the teacher who submitted it and the office that '
              'last reviewed it. Pending rows still need the next approver.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            const GradeApprovalQueueScreen(embedded: true),
          ],
        );
    }
  }
}
