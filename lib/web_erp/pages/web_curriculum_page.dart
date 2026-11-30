import 'package:flutter/material.dart';

import 'package:mayabela/constants/school_subjects.dart';
import 'package:mayabela/models/curriculum_models.dart';
import 'package:mayabela/models/lesson_plan_models.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/curriculum_service.dart';
import 'package:mayabela/services/exam_service.dart';
import 'package:mayabela/services/lesson_plan_service.dart';
import 'package:mayabela/services/qa_monitor_service.dart';
import 'package:mayabela/services/rbac/module_access.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/web_erp/widgets/lesson_plan_workflow_config_card.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';
import 'package:mayabela/web_erp/utils/web_viewport.dart';
import 'package:mayabela/widgets/course_attachment_picker.dart';

/// Staff curriculum office — maps, DH lesson-plan review, academic evals, meetings.
class WebCurriculumPage extends StatefulWidget {
  const WebCurriculumPage({super.key, this.onNavigate});

  final ValueChanged<String>? onNavigate;

  @override
  State<WebCurriculumPage> createState() => _WebCurriculumPageState();
}

class _WebCurriculumPageState extends State<WebCurriculumPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _curriculum = CurriculumService.instance;
  final _plans = LessonPlanService.instance;

  bool get _canLead => ModuleAccess.canManage('curriculum');
  bool get _canReview =>
      SchoolRoleCatalogService.instance.currentUserCanReviewLessonPlans(
        schoolId: _schoolId,
      );
  bool get _canApprove =>
      SchoolRoleCatalogService.instance.currentUserCanApproveLessonPlans(
        schoolId: _schoolId,
      );
  bool get _canConfigureWorkflow =>
      SchoolRoleCatalogService.instance.currentUserCanConfigureLessonPlanWorkflow;
  String get _schoolId => AuthService.activeSchoolId ?? '';

  List<String> get _classes {
    final names = <String>{
      ...SchoolRegistryService.instance.sectionsForSchool(_schoolId),
      ...SchoolDataService.instance.getAllGradeReports().map((r) => r.className),
      ...StudentRegistryService.instance.classNamesForSchool(_schoolId),
    };
    return names.where((n) => n.trim().isNotEmpty).toList()..sort();
  }

  List<String> get _subjects => {...SchoolSubjects.all}.toList()..sort();

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 5, vsync: this);
    _curriculum.ensureLoaded();
    _plans.ensureLoaded();
    ExamService.instance.ensureLoaded();
    QaMonitorService.instance.ensureLoaded();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final narrow = WebViewport.isNarrow(context);
    return ListenableBuilder(
          listenable: Listenable.merge([
            _curriculum,
            _plans,
            ExamService.instance,
            QaMonitorService.instance,
          ]),
      builder: (context, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(narrow ? 12 : 20, narrow ? 12 : 20, narrow ? 12 : 20, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Curriculum office', style: WebErpTheme.sectionTitle(context)),
                  const SizedBox(height: 4),
                  Text(
                    'Map units to national or international standards, keep version '
                    'history, and align lesson plans with assessments. The configured '
                    'reviewer checks plans, then the approver publishes them to parents. '
                    'This does not enter grades.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 12),
                  TabBar(
                    controller: _tabs,
                    isScrollable: true,
                    tabs: [
                      Tab(text: 'Units (${_curriculum.unitsForSchool(_schoolId).length})'),
                      Tab(text: 'Reviews (${_plans.pendingReviewCount(_schoolId)})'),
                      Tab(text: 'Evaluations (${_curriculum.evaluationsForSchool(_schoolId).length})'),
                      Tab(text: 'Feedback (${_curriculum.openFeedbackCount(_schoolId)})'),
                      Tab(text: 'Meetings (${_curriculum.meetingsForSchool(_schoolId).length})'),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _unitsTab(),
                  _reviewsTab(),
                  _evaluationsTab(),
                  _feedbackTab(),
                  _meetingsTab(),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _unitsTab() {
    final items = _curriculum.unitsForSchool(_schoolId);
    final alignment = _curriculum.alignmentForSchool(_schoolId);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            if (_canLead)
              FilledButton.icon(
                onPressed: () => _editUnit(),
                icon: const Icon(Icons.add),
                label: const Text('New unit'),
              ),
            TextButton(
              onPressed: () => widget.onNavigate?.call('lesson_plans'),
              child: const Text('Open lesson plans'),
            ),
            TextButton(
              onPressed: () => widget.onNavigate?.call('exam_bank'),
              child: const Text('Open exam bank'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          'Alignment: ${alignment.linkedPublishedPlanCount}/'
          '${alignment.publishedPlanCount} published lesson plans linked · '
          '${alignment.unitsWithStandards}/${alignment.unitCount} units have '
          'standard codes'
          '${alignment.unlinkedPublishedPlanCount == 0 ? '' : ' · ${alignment.unlinkedPublishedPlanCount} unlinked'}',
        ),
        if (alignment.unlinkedBySubject.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            'Unlinked by subject: ${alignment.unlinkedBySubject.entries.map((e) => '${e.key} (${e.value})').join(' · ')}',
          ),
        ],
        const SizedBox(height: 12),
        if (items.isEmpty)
          _empty('No curriculum units yet. Map a strand to national or international standards.')
        else
          for (final unit in items) _unitCard(unit),
      ],
    );
  }

  Widget _unitCard(CurriculumUnit unit) {
    final linkedPlans = _curriculum.plansForUnit(unit.id);
    final audit = QaMonitorService.instance.latestAuditForUnit(
      unit.id,
      schoolId: _schoolId,
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: WebErpTheme.cardDecoration(context),
        child: ExpansionTile(
          title: Text(unit.title),
          subtitle: Text(
            '${unit.subject}'
            '${unit.gradeLevel == null || unit.gradeLevel!.isEmpty ? '' : ' · ${unit.gradeLevel}'}'
            ' · ${unit.framework.name} v${unit.version}'
            ' · ${unit.status.name}'
            '${unit.standardCodes.isEmpty ? '' : ' · ${unit.standardCodes.join(', ')}'}',
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          children: [
            if (unit.objectives.trim().isNotEmpty) Text(unit.objectives),
            if (unit.assessmentSummary.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Coming assessment: ${unit.assessmentSummary}'),
            ],
            if (unit.homeLearning.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Learning at home: ${unit.homeLearning}'),
            ],
            if (unit.helpAtHome.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text('Help at home: ${unit.helpAtHome}'),
            ],
            if (unit.description.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(unit.description),
            ],
            const SizedBox(height: 8),
            Text(
              'Linked: ${linkedPlans.length} plans · '
              '${unit.examPaperIds.length} papers · '
              '${unit.homeworkIds.length} homework'
              '${unit.attachmentPaths.isEmpty ? '' : ' · ${unit.attachmentPaths.length} file(s)'}',
            ),
            if (audit != null) ...[
              const SizedBox(height: 6),
              Text(
                'QA audit: ${audit.verdict.name}'
                '${audit.notes.trim().isEmpty ? '' : ' — ${audit.notes}'}',
              ),
            ],
            if (unit.attachmentPaths.isNotEmpty) ...[
              const SizedBox(height: 8),
              CourseAttachmentPicker(
                paths: unit.attachmentPaths,
                subdir: 'curriculum_attachments',
                canEdit: false,
                allowShareDownload: true,
                sectionTitle: 'Course files',
              ),
            ],
            if (unit.versions.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Version history',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              for (final v in unit.versions.reversed.take(8))
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'v${v.version} · ${v.changedBy} · '
                        '${v.changedAt.day}/${v.changedAt.month}'
                        '${v.note == null || v.note!.isEmpty ? '' : ' — ${v.note}'}',
                      ),
                    ),
                    if (_canLead)
                      TextButton(
                        onPressed: () =>
                            _curriculum.restoreUnitVersion(unit.id, v.version),
                        child: const Text('Restore'),
                      ),
                  ],
                ),
            ],
            if (_canLead)
              Align(
                alignment: Alignment.centerRight,
                child: Wrap(
                  spacing: 4,
                  children: [
                    if (unit.status != CurriculumUnitStatus.published)
                      TextButton(
                        onPressed: () => _curriculum.setUnitStatus(
                          unit.id,
                          CurriculumUnitStatus.published,
                        ),
                        child: const Text('Publish'),
                      )
                    else
                      TextButton(
                        onPressed: () => _curriculum.setUnitStatus(
                          unit.id,
                          CurriculumUnitStatus.draft,
                        ),
                        child: const Text('Unpublish'),
                      ),
                    TextButton(
                      onPressed: () => _editUnit(unit),
                      child: const Text('Edit'),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _reviewsTab() {
    final catalog = SchoolRoleCatalogService.instance;
    final awaitingReview = _plans.forSchool(_schoolId).where((p) {
      return p.isAwaitingReview;
    }).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final awaitingApproval = _plans.forSchool(_schoolId).where((p) {
      return p.isAwaitingApproval;
    }).toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final done = _curriculum.reviewsForSchool(_schoolId);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Teachers submit a draft. ${catalog.lessonPlanReviewerLabel(schoolId: _schoolId)} '
          'reviews it, then ${catalog.lessonPlanApproverLabel(schoolId: _schoolId)} '
          'approves it. Parents and students see the plan only after approval. '
          'This does not write any grades.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        if (_canConfigureWorkflow) ...[
          const SizedBox(height: 12),
          const LessonPlanWorkflowConfigCard(compact: true),
        ],
        const SizedBox(height: 16),
        Text(
          'Waiting for review (${awaitingReview.length})',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (awaitingReview.isEmpty)
          _empty('No lesson plans waiting for review.')
        else
          for (final plan in awaitingReview)
            _reviewPlanCard(plan, approvalStage: false),
        const SizedBox(height: 16),
        Text(
          'Waiting for approval (${awaitingApproval.length})',
          style: Theme.of(context).textTheme.titleSmall,
        ),
        const SizedBox(height: 8),
        if (awaitingApproval.isEmpty)
          _empty('No reviewed plans waiting for approval.')
        else
          for (final plan in awaitingApproval)
            _reviewPlanCard(plan, approvalStage: true),
        if (_curriculum.alignmentForSchool(_schoolId).unlinkedPublishedPlanCount >
            0) ...[
          const SizedBox(height: 12),
          Text(
            '${_curriculum.alignmentForSchool(_schoolId).unlinkedPublishedPlanCount} '
            'published plans are not linked to a curriculum unit.',
          ),
        ],
        if (done.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text('Recent decisions', style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 8),
          for (final review in done.take(20))
            ListTile(
              dense: true,
              title: Text(
                '${_decisionLabel(review.decision)} · ${review.lessonPlanId}',
              ),
              subtitle: Text(
                '${review.reviewerUsername}'
                '${review.notes.isEmpty ? '' : ' — ${review.notes}'}',
              ),
            ),
        ],
      ],
    );
  }

  String _decisionLabel(LessonPlanReviewDecision decision) {
    return switch (decision) {
      LessonPlanReviewDecision.reviewed => 'Reviewed',
      LessonPlanReviewDecision.approved => 'Approved',
      LessonPlanReviewDecision.changesRequested => 'Changes requested',
    };
  }

  Widget _reviewPlanCard(LessonPlan plan, {required bool approvalStage}) {
    final unit = plan.curriculumUnitId == null
        ? null
        : _curriculum.unitById(plan.curriculumUnitId!);
    final canAct = approvalStage ? _canApprove : _canReview;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: WebErpTheme.cardDecoration(context),
        child: ListTile(
          title: Text(plan.title),
          subtitle: Text(
            '${plan.className} · ${plan.subject} · ${plan.reviewLabel}'
            '${unit == null ? ' · not linked to a unit' : ' · ${unit.title}'}',
          ),
          trailing: canAct
              ? TextButton(
                  onPressed: () => _reviewPlan(
                    plan,
                    approvalStage: approvalStage,
                  ),
                  child: Text(approvalStage ? 'Approve' : 'Review'),
                )
              : null,
        ),
      ),
    );
  }

  Widget _evaluationsTab() {
    final items = _curriculum.evaluationsForSchool(_schoolId);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Academic-only scores (curriculum fidelity, planning, assessment '
          'alignment). No salary, HR, or payroll fields.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        if (_canLead)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: _recordEvaluation,
              icon: const Icon(Icons.rate_review_outlined),
              label: const Text('Record evaluation'),
            ),
          ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          _empty('No academic evaluations yet.')
        else
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: DecoratedBox(
                decoration: WebErpTheme.cardDecoration(context),
                child: ListTile(
                  title: Text('${item.teacherName} · ${item.periodLabel}'),
                  subtitle: Text(
                    'Fidelity ${item.curriculumFidelity}/5 · '
                    'Planning ${item.planningQuality}/5 · '
                    'Alignment ${item.assessmentAlignment}/5 · '
                    'avg ${item.average.toStringAsFixed(1)}'
                    '${item.lessonPlanReviewIds.isEmpty ? '' : ' · ${item.lessonPlanReviewIds.length} plan review(s)'}'
                    '${item.notes.isEmpty ? '' : '\n${item.notes}'}',
                  ),
                ),
              ),
            ),
      ],
    );
  }

  Widget _feedbackTab() {
    final items = _curriculum.feedbackForSchool(_schoolId);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: () => showCurriculumFeedbackDialog(context),
            icon: const Icon(Icons.comment_outlined),
            label: const Text('Add feedback'),
          ),
        ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          _empty('No curriculum feedback yet.')
        else
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: DecoratedBox(
                decoration: WebErpTheme.cardDecoration(context),
                child: ListTile(
                  title: Text(
                    '${item.authorRole} · ${item.authorName ?? item.authorUsername}'
                    '${item.rating == null ? '' : ' · ${item.rating}/5'}',
                  ),
                  subtitle: Text(
                    '${item.isSchoolWide ? 'School-wide' : (_curriculum.unitById(item.curriculumUnitId)?.title ?? item.curriculumUnitId)}\n${item.body}',
                  ),
                  trailing: _canLead &&
                          item.status != CurriculumFeedbackStatus.resolved
                      ? Wrap(
                          spacing: 4,
                          children: [
                            if (item.status == CurriculumFeedbackStatus.open)
                              TextButton(
                                onPressed: () => _curriculum.setFeedbackStatus(
                                  item.id,
                                  CurriculumFeedbackStatus.acknowledged,
                                ),
                                child: const Text('Acknowledge'),
                              ),
                            TextButton(
                              onPressed: () => _curriculum.setFeedbackStatus(
                                item.id,
                                CurriculumFeedbackStatus.resolved,
                              ),
                              child: const Text('Resolve'),
                            ),
                          ],
                        )
                      : Text(item.status.name),
                ),
              ),
            ),
      ],
    );
  }

  Widget _meetingsTab() {
    final items = _curriculum.meetingsForSchool(_schoolId);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_canLead)
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              onPressed: () => _recordMeeting(),
              icon: const Icon(Icons.event_outlined),
              label: const Text('Schedule meeting'),
            ),
          ),
        const SizedBox(height: 12),
        if (items.isEmpty)
          _empty('No academic meetings recorded.')
        else
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: DecoratedBox(
                decoration: WebErpTheme.cardDecoration(context),
                child: ListTile(
                  title: Text(item.title),
                  subtitle: Text(
                    '${item.startsAt.day}/${item.startsAt.month}/${item.startsAt.year}'
                    '${item.calendarEventId == null ? '' : ' · On staff calendar'}'
                    '${item.attendeeRoles.isEmpty ? '' : ' · ${item.attendeeRoles.map(AcademicMeetingRoles.label).join(', ')}'}'
                    '${item.agenda.isEmpty ? '' : ' · ${item.agenda}'}'
                    '${item.notes.isEmpty ? '' : '\n${item.notes}'}',
                  ),
                  trailing: _canLead
                      ? TextButton(
                          onPressed: () => _recordMeeting(existing: item),
                          child: const Text('Update'),
                        )
                      : null,
                ),
              ),
            ),
      ],
    );
  }

  Widget _empty(String text) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: WebErpTheme.cardDecoration(context),
      child: Text(text),
    );
  }

  Future<void> _editUnit([CurriculumUnit? existing]) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _UnitEditorDialog(
        existing: existing,
        classes: _classes,
        subjects: _subjects,
      ),
    );
  }

  Future<void> _reviewPlan(
    LessonPlan plan, {
    required bool approvalStage,
  }) async {
    final notes = TextEditingController();
    final decision = await showDialog<LessonPlanReviewDecision>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          approvalStage ? 'Approve ${plan.title}' : 'Review ${plan.title}',
        ),
        content: TextField(
          controller: notes,
          maxLines: 4,
          decoration: const InputDecoration(
            labelText: 'Notes for the teacher',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(
              context,
              LessonPlanReviewDecision.changesRequested,
            ),
            child: const Text('Request changes'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              approvalStage
                  ? LessonPlanReviewDecision.approved
                  : LessonPlanReviewDecision.reviewed,
            ),
            child: Text(approvalStage ? 'Approve' : 'Mark reviewed'),
          ),
        ],
      ),
    );
    final text = notes.text;
    notes.dispose();
    if (decision == null) return;
    try {
      await _curriculum.reviewLessonPlan(
        lessonPlanId: plan.id,
        decision: decision,
        notes: text,
        curriculumUnitId: plan.curriculumUnitId,
      );
    } on StateError catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not record that decision (${e.message}).')),
      );
    }
  }

  Future<void> _recordEvaluation() async {
    final teachers = TeacherRegistryService.instance.teachersForSchool(_schoolId);
    if (teachers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add teachers in HR before recording an evaluation.')),
      );
      return;
    }
    var teacherId = teachers.first.teacherId;
    var fidelity = 3;
    var planning = 3;
    var alignment = 3;
    final period = TextEditingController(text: 'Term 1');
    final notes = TextEditingController();
    final recentReviews = _curriculum.reviewsForSchool(_schoolId).take(12).toList();
    final linkedReviews = <String>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Academic evaluation'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    key: ValueKey('te-$teacherId'),
                    initialValue: teacherId,
                    decoration: const InputDecoration(labelText: 'Teacher'),
                    items: [
                      for (final t in teachers)
                        DropdownMenuItem(
                          value: t.teacherId,
                          child: Text(t.fullName),
                        ),
                    ],
                    onChanged: (v) => setLocal(() => teacherId = v ?? teacherId),
                  ),
                  TextField(
                    controller: period,
                    decoration: const InputDecoration(labelText: 'Period'),
                  ),
                  _scoreSlider('Curriculum fidelity', fidelity, (v) {
                    setLocal(() => fidelity = v);
                  }),
                  _scoreSlider('Planning quality', planning, (v) {
                    setLocal(() => planning = v);
                  }),
                  _scoreSlider('Assessment alignment', alignment, (v) {
                    setLocal(() => alignment = v);
                  }),
                  TextField(
                    controller: notes,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Notes'),
                  ),
                  if (recentReviews.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: Text('Link lesson-plan reviews'),
                    ),
                    for (final review in recentReviews)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: linkedReviews.contains(review.id),
                        title: Text(
                          '${_decisionLabel(review.decision)} · ${review.lessonPlanId}',
                        ),
                        onChanged: (v) => setLocal(() {
                          if (v == true) {
                            linkedReviews.add(review.id);
                          } else {
                            linkedReviews.remove(review.id);
                          }
                        }),
                      ),
                  ],
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final periodText = period.text;
    final notesText = notes.text;
    period.dispose();
    notes.dispose();
    if (ok != true) return;
    final teacher = teachers.firstWhere((t) => t.teacherId == teacherId);
    await _curriculum.recordEvaluation(
      teacherId: teacher.teacherId,
      teacherName: teacher.fullName,
      teacherUsername: teacher.loginUsername,
      periodLabel: periodText,
      curriculumFidelity: fidelity,
      planningQuality: planning,
      assessmentAlignment: alignment,
      notes: notesText,
      lessonPlanReviewIds: linkedReviews.toList(),
    );
  }

  Widget _scoreSlider(String label, int value, ValueChanged<int> onChanged) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('$label: $value / 5'),
        Slider(
          value: value.toDouble(),
          min: 1,
          max: 5,
          divisions: 4,
          onChanged: (v) => onChanged(v.round()),
        ),
      ],
    );
  }

  Future<void> _recordMeeting({AcademicMeeting? existing}) async {
    final title = TextEditingController(text: existing?.title ?? '');
    final agenda = TextEditingController(text: existing?.agenda ?? '');
    final notes = TextEditingController(text: existing?.notes ?? '');
    var starts = existing?.startsAt ?? DateTime.now();
    var publishToCalendar = existing?.calendarEventId != null;
    final attendees = {...?existing?.attendeeRoles};
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: Text(existing == null ? 'Academic meeting' : 'Update meeting'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: title,
                    decoration: const InputDecoration(labelText: 'Title'),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Starts'),
                    subtitle: Text(
                      '${starts.day}/${starts.month}/${starts.year} ${starts.hour}:${starts.minute.toString().padLeft(2, '0')}',
                    ),
                    trailing: TextButton(
                      onPressed: () async {
                        final day = await showDatePicker(
                          context: context,
                          initialDate: starts,
                          firstDate: DateTime(2020),
                          lastDate: DateTime(2035),
                        );
                        if (day == null || !context.mounted) return;
                        final time = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay.fromDateTime(starts),
                        );
                        setLocal(() {
                          starts = DateTime(
                            day.year,
                            day.month,
                            day.day,
                            time?.hour ?? starts.hour,
                            time?.minute ?? starts.minute,
                          );
                        });
                      },
                      child: const Text('Change'),
                    ),
                  ),
                  TextField(
                    controller: agenda,
                    decoration: const InputDecoration(labelText: 'Agenda'),
                  ),
                  TextField(
                    controller: notes,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Notes'),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    children: [
                      for (final choice in AcademicMeetingRoles.choices)
                        FilterChip(
                          label: Text(choice.$2),
                          selected: attendees.contains(choice.$1),
                          onSelected: (v) => setLocal(() {
                            if (v) {
                              attendees.add(choice.$1);
                            } else {
                              attendees.remove(choice.$1);
                            }
                          }),
                        ),
                    ],
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    value: publishToCalendar,
                    title: const Text('Add to staff calendar'),
                    subtitle: const Text(
                      'Teachers see it. Parents and students do not.',
                    ),
                    onChanged: existing?.calendarEventId != null
                        ? null
                        : (v) => setLocal(() => publishToCalendar = v ?? false),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    final titleText = title.text;
    final agendaText = agenda.text;
    final notesText = notes.text;
    title.dispose();
    agenda.dispose();
    notes.dispose();
    if (ok != true || titleText.trim().isEmpty) return;
    if (existing != null) {
      await _curriculum.updateMeeting(
        existing.id,
        title: titleText,
        startsAt: starts,
        agenda: agendaText,
        notes: notesText,
        attendeeRoles: attendees.toList(),
        publishToCalendar: publishToCalendar,
      );
      return;
    }
    await _curriculum.recordMeeting(
      title: titleText,
      startsAt: starts,
      agenda: agendaText,
      notes: notesText,
      attendeeRoles: attendees.toList(),
      publishToCalendar: publishToCalendar,
    );
  }
}

class _UnitEditorDialog extends StatefulWidget {
  const _UnitEditorDialog({
    required this.classes,
    required this.subjects,
    this.existing,
  });

  final CurriculumUnit? existing;
  final List<String> classes;
  final List<String> subjects;

  @override
  State<_UnitEditorDialog> createState() => _UnitEditorDialogState();
}

class _UnitEditorDialogState extends State<_UnitEditorDialog> {
  late final TextEditingController _title;
  late final TextEditingController _strand;
  late final TextEditingController _objectives;
  late final TextEditingController _description;
  late final TextEditingController _standards;
  late final TextEditingController _homeLearning;
  late final TextEditingController _assessment;
  late final TextEditingController _helpAtHome;
  late String _subject;
  String? _className;
  late CurriculumFramework _framework;
  late Set<String> _papers;
  late Set<String> _homework;
  late List<String> _attachments;

  @override
  void initState() {
    super.initState();
    final u = widget.existing;
    _title = TextEditingController(text: u?.title ?? '');
    _strand = TextEditingController(text: u?.strand ?? '');
    _objectives = TextEditingController(text: u?.objectives ?? '');
    _description = TextEditingController(text: u?.description ?? '');
    _standards = TextEditingController(text: u?.standardCodes.join(', ') ?? '');
    _homeLearning = TextEditingController(text: u?.homeLearning ?? '');
    _assessment = TextEditingController(text: u?.assessmentSummary ?? '');
    _helpAtHome = TextEditingController(text: u?.helpAtHome ?? '');
    _subject = u?.subject ??
        (widget.subjects.contains('Science')
            ? 'Science'
            : widget.subjects.firstOrNull ?? 'Science');
    _className = u?.className;
    _framework = u?.framework ?? CurriculumFramework.national;
    _papers = {...?u?.examPaperIds};
    _homework = {...?u?.homeworkIds};
    _attachments = List<String>.from(u?.attachmentPaths ?? const []);
  }

  @override
  void dispose() {
    _title.dispose();
    _strand.dispose();
    _objectives.dispose();
    _description.dispose();
    _standards.dispose();
    _homeLearning.dispose();
    _assessment.dispose();
    _helpAtHome.dispose();
    super.dispose();
  }

  List<String> get _standardList => _standards.text
      .split(',')
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Title is required.')),
      );
      return;
    }
    if (widget.existing == null) {
      await CurriculumService.instance.createUnit(
        title: title,
        subject: _subject,
        className: _className,
        gradeLevel: _className,
        strand: _strand.text,
        description: _description.text,
        objectives: _objectives.text,
        framework: _framework,
        standardCodes: _standardList,
        examPaperIds: _papers.toList(),
        homeworkIds: _homework.toList(),
        attachmentPaths: _attachments,
        homeLearning: _homeLearning.text,
        assessmentSummary: _assessment.text,
        helpAtHome: _helpAtHome.text,
      );
    } else {
      await CurriculumService.instance.updateUnit(
        widget.existing!.id,
        title: title,
        subject: _subject,
        className: _className,
        gradeLevel: _className,
        strand: _strand.text,
        description: _description.text,
        objectives: _objectives.text,
        framework: _framework,
        standardCodes: _standardList,
        examPaperIds: _papers.toList(),
        homeworkIds: _homework.toList(),
        attachmentPaths: _attachments,
        homeLearning: _homeLearning.text,
        assessmentSummary: _assessment.text,
        helpAtHome: _helpAtHome.text,
        note: 'Edited from curriculum office',
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final papers = ExamService.instance.papersForSchool();
    final homework = SchoolDataService.instance.homeworkForSchool();
    return AlertDialog(
      title: Text(widget.existing == null ? 'New curriculum unit' : 'Edit unit'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Title'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                key: ValueKey('cu-subject-$_subject'),
                initialValue:
                    widget.subjects.contains(_subject) ? _subject : null,
                decoration: const InputDecoration(labelText: 'Subject'),
                items: [
                  for (final name in widget.subjects)
                    DropdownMenuItem(value: name, child: Text(name)),
                ],
                onChanged: (v) => setState(() => _subject = v ?? _subject),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                key: ValueKey('cu-class-$_className'),
                initialValue: _className,
                decoration: const InputDecoration(
                  labelText: 'Class (optional — blank is school-wide)',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('All classes'),
                  ),
                  for (final name in widget.classes)
                    DropdownMenuItem(value: name, child: Text(name)),
                ],
                onChanged: (v) => setState(() => _className = v),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<CurriculumFramework>(
                key: ValueKey('cu-fw-${_framework.name}'),
                initialValue: _framework,
                decoration: const InputDecoration(labelText: 'Framework'),
                items: const [
                  DropdownMenuItem(
                    value: CurriculumFramework.national,
                    child: Text('National'),
                  ),
                  DropdownMenuItem(
                    value: CurriculumFramework.international,
                    child: Text('International'),
                  ),
                  DropdownMenuItem(
                    value: CurriculumFramework.school,
                    child: Text('School'),
                  ),
                ],
                onChanged: (v) =>
                    setState(() => _framework = v ?? _framework),
              ),
              TextField(
                controller: _strand,
                decoration: const InputDecoration(labelText: 'Strand'),
              ),
              TextField(
                controller: _standards,
                decoration: const InputDecoration(
                  labelText: 'Standard codes (comma-separated)',
                  hintText: 'MoE-PRI, IB-MYP',
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final code
                      in CurriculumStandardHints.codesFor(_framework))
                    ActionChip(
                      label: Text(code),
                      onPressed: () {
                        final current = _standardList;
                        if (current.contains(code)) return;
                        setState(() {
                          _standards.text = [...current, code].join(', ');
                        });
                      },
                    ),
                ],
              ),
              TextField(
                controller: _objectives,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Objectives'),
              ),
              TextField(
                controller: _description,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              TextField(
                controller: _assessment,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Coming assessment (families)',
                ),
              ),
              TextField(
                controller: _homeLearning,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Learning at home',
                ),
              ),
              TextField(
                controller: _helpAtHome,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'How families can help',
                ),
              ),
              const SizedBox(height: 12),
              CourseAttachmentPicker(
                paths: _attachments,
                subdir: 'curriculum_attachments',
                sectionTitle: 'Course files',
                onChanged: (next) => setState(() => _attachments = next),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Linked assessments (ids only — does not score)',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
              ),
              for (final p in papers.where((p) => p.subject == _subject).take(20))
                CheckboxListTile(
                  dense: true,
                  value: _papers.contains(p.id),
                  onChanged: (v) => setState(() {
                    if (v == true) {
                      _papers.add(p.id);
                    } else {
                      _papers.remove(p.id);
                    }
                  }),
                  title: Text(p.title),
                  subtitle: const Text('Exam paper'),
                ),
              for (final h in homework.where((h) => h.subject == _subject).take(20))
                CheckboxListTile(
                  dense: true,
                  value: _homework.contains(h.id),
                  onChanged: (v) => setState(() {
                    if (v == true) {
                      _homework.add(h.id);
                    } else {
                      _homework.remove(h.id);
                    }
                  }),
                  title: Text(h.description, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: const Text('Homework'),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}

Future<void> showCurriculumFeedbackDialog(
  BuildContext context, {
  String? unitId,
}) async {
  await CurriculumService.instance.ensureLoaded();
  if (!context.mounted) return;
  final units = CurriculumService.instance
      .unitsForSchool()
      .where((u) => u.isPublished || ModuleAccess.canManage('curriculum'))
      .toList();
  var selected = unitId ?? (units.isEmpty ? '' : units.first.id);
  if (selected.isNotEmpty && !units.any((u) => u.id == selected)) {
    selected = units.isEmpty ? '' : units.first.id;
  }
  final body = TextEditingController();
  var rating = 4;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setLocal) => AlertDialog(
        title: const Text('Curriculum feedback'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                key: ValueKey('cf-$selected'),
                initialValue: selected,
                decoration: const InputDecoration(labelText: 'Topic'),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('School-wide comment'),
                  ),
                  for (final u in units)
                    DropdownMenuItem(value: u.id, child: Text(u.title)),
                ],
                onChanged: (v) => setLocal(() => selected = v ?? selected),
              ),
              Text('$rating / 5'),
              Slider(
                value: rating.toDouble(),
                min: 1,
                max: 5,
                divisions: 4,
                onChanged: (v) => setLocal(() => rating = v.round()),
              ),
              TextField(
                controller: body,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Comment'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Submit'),
          ),
        ],
      ),
    ),
  );
  final text = body.text;
  body.dispose();
  if (ok != true || text.trim().isEmpty) return;
  await CurriculumService.instance.addFeedback(
    curriculumUnitId: selected,
    body: text,
    rating: rating,
  );
}
