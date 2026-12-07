import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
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
import 'package:mayabela/services/exam_service.dart';
import 'package:mayabela/web_erp/widgets/exam_paper_approval_desk.dart';
import 'package:mayabela/web_erp/widgets/grade_workflow_settings_card.dart';
import 'package:mayabela/web_erp/widgets/lesson_plan_approval_desk.dart';

enum _ApprovalWorkflow { lessonPlans, grades, draftExams }

/// Internal approvals hub: pick a workflow, then queue, history, and settings.
class WebApprovalsPage extends StatefulWidget {
  const WebApprovalsPage({super.key, this.onNavigate, this.embedded = false});

  final ValueChanged<String>? onNavigate;
  final bool embedded;

  @override
  State<WebApprovalsPage> createState() => _WebApprovalsPageState();
}

class _WebApprovalsPageState extends State<WebApprovalsPage> {
  _ApprovalWorkflow? _selected = _ApprovalWorkflow.lessonPlans;

  String get _schoolId => AuthService.activeSchoolId ?? '';

  @override
  void initState() {
    super.initState();
    LessonPlanService.instance.ensureLoaded();
    CurriculumService.instance.ensureLoaded();
    ExamService.instance.ensureLoaded();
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
        ExamService.instance,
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
            Text(tr('Approvals & workflow'),
              style: WebErpTheme.sectionTitle(context),
            ),
            const SizedBox(height: 4),
            ],
            Text(tr('Follow the arrows on a workflow to see who prepares, who reviews, '
              'who approves, and when parents can see it.'),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final cols = constraints.maxWidth >= 1080
                    ? 3
                    : constraints.maxWidth >= 700
                        ? 2
                        : 1;
                final gap = 12.0;
                final width = cols == 1
                    ? constraints.maxWidth
                    : (constraints.maxWidth - gap * (cols - 1)) / cols;
                Widget sized(Widget child) => SizedBox(width: width, child: child);
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    sized(
                      _workflowCard(
                        context,
                        workflow: _ApprovalWorkflow.lessonPlans,
                        title: 'Lesson plans',
                        subtitle: 'Teacher prepares → reviewer → approver',
                        count: LessonPlanService.instance
                            .pendingReviewCount(_schoolId),
                        icon: Icons.event_note_outlined,
                        flow: const [
                          'Teacher',
                          'Reviewed by',
                          'Approved by',
                          'Parents',
                        ],
                      ),
                    ),
                    sized(
                      _workflowCard(
                        context,
                        workflow: _ApprovalWorkflow.grades,
                        title: 'Grade approval',
                        subtitle: 'Marks stay hidden until the chain finishes',
                        count: SchoolDataService.instance
                            .pendingGradeApprovalCount(schoolId: _schoolId),
                        icon: Icons.fact_check_outlined,
                        flow: const [
                          'Teacher',
                          'Approvers',
                          'Parents',
                        ],
                      ),
                    ),
                    sized(
                      _workflowCard(
                        context,
                        workflow: _ApprovalWorkflow.draftExams,
                        title: 'Draft exams',
                        subtitle:
                            'Teacher prepares by class and subject → print, never parents',
                        count: ExamService.instance
                            .pendingExamReviewCount(_schoolId),
                        icon: Icons.quiz_outlined,
                        flow: const [
                          'Teacher',
                          'Reviewed by',
                          'Approved by',
                          'Print',
                        ],
                      ),
                    ),
                    if (ModuleAccess.canView('parents'))
                      sized(
                        _jumpCard(
                          context,
                          title: 'Parent links',
                          subtitle: 'Approve a parent to a student',
                          count: EnrollmentService.instance
                              .pendingCountForCurrentUser(),
                          icon: Icons.family_restroom_outlined,
                          routeId: 'parents',
                          flow: const ['Request', 'Approve', 'Linked'],
                        ),
                      ),
                    if (ModuleAccess.canView('transfers'))
                      sized(
                        _jumpCard(
                          context,
                          title: 'Transfers',
                          subtitle:
                              'Section Director requests → Vice Principal approves',
                          count: TransferWorkflowService.instance.pendingCount,
                          icon: Icons.swap_horiz_rounded,
                          routeId: 'transfers',
                          flow: const [
                            'Section Director',
                            'Vice Principal',
                          ],
                        ),
                      ),
                    if (ModuleAccess.canView('student_affairs'))
                      sized(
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
                          flow: const ['Request', 'Homeroom / SA'],
                        ),
                      ),
                    if (ModuleAccess.canView('hr_workforce') ||
                        ModuleAccess.canView('hr'))
                      sized(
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
                          flow: const ['Request', 'HR'],
                        ),
                      ),
                  ],
                );
              },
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
    List<String> flow = const [],
  }) {
    final selected = _selected == workflow;
    return Material(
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
          child: _cardBody(
            context,
            title: title,
            subtitle: subtitle,
            count: count,
            icon: icon,
            flow: flow,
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
    List<String> flow = const [],
  }) {
    return Material(
      color: WebErpTheme.paperOf(context),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: widget.onNavigate == null
            ? null
            : () => widget.onNavigate!(routeId),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: _cardBody(
            context,
            title: title,
            subtitle: subtitle,
            count: count,
            icon: icon,
            flow: flow,
          ),
        ),
      ),
    );
  }

  Widget _cardBody(
    BuildContext context, {
    required String title,
    required String subtitle,
    required int count,
    required IconData icon,
    required List<String> flow,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            CircleAvatar(
              radius: 14,
              child: Text('$count'),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        if (flow.isNotEmpty) ...[
          const SizedBox(height: 10),
          _miniFlow(context, flow),
        ],
      ],
    );
  }

  Widget _miniFlow(BuildContext context, List<String> labels) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Wrap(
      spacing: 0,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Icon(Icons.east_rounded, size: 14, color: muted),
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: WebErpTheme.paperOf(context),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: WebErpTheme.paperEdgeOf(context)),
            ),
            child: Text(
              labels[i],
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _selectedDesk(BuildContext context) {
    switch (_selected!) {
      case _ApprovalWorkflow.lessonPlans:
        return const LessonPlanApprovalDesk();
      case _ApprovalWorkflow.draftExams:
        return const ExamPaperApprovalDesk();
      case _ApprovalWorkflow.grades:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const GradeWorkflowSettingsCard(compact: true),
            const SizedBox(height: 16),
            Text(tr('Who reviewed and who approved'),
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            Text(tr('Each mark shows the teacher who submitted it and the office that '
              'last reviewed it. Pending rows still need the next approver.'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            const GradeApprovalQueueScreen(embedded: true),
          ],
        );
    }
  }
}
