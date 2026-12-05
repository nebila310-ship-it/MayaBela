import 'package:flutter/material.dart';

import 'package:mayabela/models/attendance_intelligence_models.dart';
import 'package:mayabela/services/attendance_intelligence_service.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/rbac/module_access.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';
import 'package:mayabela/web_erp/utils/web_viewport.dart';
import 'package:mayabela/web_erp/widgets/at_risk_policy_panel.dart';
import 'package:mayabela/web_erp/widgets/at_risk_student_card.dart';

/// Staff desk: four-factor standing, teacher scores, smart attendance.
class WebAttendanceIntelligencePage extends StatefulWidget {
  const WebAttendanceIntelligencePage({super.key, this.onNavigate});

  final ValueChanged<String>? onNavigate;

  @override
  State<WebAttendanceIntelligencePage> createState() =>
      _WebAttendanceIntelligencePageState();
}

class _WebAttendanceIntelligencePageState
    extends State<WebAttendanceIntelligencePage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs;
  final _intel = AttendanceIntelligenceService.instance;
  String? _className;

  bool get _canView => ModuleAccess.canView('at_risk');
  bool get _canManage => ModuleAccess.canManage('at_risk');
  bool get _canScore =>
      _canView && AuthService.currentUser?.roleKey != AuthService.roleStudent;

  List<String> get _classes {
    final names = <String>{};
    for (final session in SchoolDataService.instance.attendanceSnapshot()) {
      names.add(session.className);
    }
    for (final report in SchoolDataService.instance.getAllGradeReports()) {
      names.add(report.className);
    }
    return names.where((n) => n.trim().isNotEmpty).toList()..sort();
  }

  @override
  void initState() {
    super.initState();
    _tabs = TabController(length: 4, vsync: this);
    _intel.ensureLoaded();
  }

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final narrow = WebViewport.isNarrow(context);
    if (!_canView) {
      return const Center(child: Text('You do not have access to at-risk flags.'));
    }
    return ListenableBuilder(
      listenable: _intel,
      builder: (context, _) {
        final profiles = _intel.profiles(className: _className);
        final scored = profiles.where((p) => p.isScored).toList();
        final pending = profiles.where((p) => !p.isScored).toList();
        final red = scored.where((p) => p.band == StandingBand.red).toList();
        final orange =
            scored.where((p) => p.band == StandingBand.orange).toList();
        final green = scored.where((p) => p.band == StandingBand.green).toList();
        final patterned = profiles.where((p) => p.patterns.isNotEmpty).toList();
        final insights = _intel.teacherInsights(className: _className);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                narrow ? 12 : 20,
                narrow ? 12 : 20,
                narrow ? 12 : 20,
                0,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Attendance intelligence',
                    style: WebErpTheme.sectionTitle(context),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Four-factor average: grades from the markbook, attendance from '
                    'smart attendance, plus teacher scores for participation and '
                    'behaviour. Red below 75%, orange 75%–85%, green above 85%. '
                    'Reds stay at the top. Students and parents never see these flags.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 220,
                        child: DropdownButtonFormField<String?>(
                          key: ValueKey('ai-class-$_className'),
                          initialValue: _className,
                          decoration: const InputDecoration(
                            labelText: 'Class',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('All classes'),
                            ),
                            for (final name in _classes)
                              DropdownMenuItem(value: name, child: Text(name)),
                          ],
                          onChanged: (v) => setState(() => _className = v),
                        ),
                      ),
                      TextButton(
                        onPressed: () => widget.onNavigate?.call('attendance'),
                        child: const Text('Daily attendance'),
                      ),
                      TextButton(
                        onPressed: () => widget.onNavigate?.call('grades'),
                        child: const Text('Grade overview'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TabBar(
                    controller: _tabs,
                    isScrollable: true,
                    tabs: [
                      Tab(
                        text:
                            'Standing (${red.length} red · ${orange.length} orange · ${green.length} green)',
                      ),
                      Tab(text: 'Patterns (${patterned.length})'),
                      Tab(text: 'Attendance vs grades'),
                      Tab(text: 'Teacher insights (${insights.length})'),
                    ],
                  ),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  _standingTab(
                    red: red,
                    orange: orange,
                    green: green,
                    pending: pending,
                  ),
                  _list(
                    patterned,
                    empty:
                        'No absence patterns detected yet. Take attendance for a few days.',
                  ),
                  _compareTab(profiles),
                  _insightsTab(insights),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _standingTab({
    required List<StudentRiskProfile> red,
    required List<StudentRiskProfile> orange,
    required List<StudentRiskProfile> green,
    required List<StudentRiskProfile> pending,
  }) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_canManage) AtRiskPolicyPanel(canManage: _canManage),
        _legend(),
        if (red.isEmpty && orange.isEmpty && green.isEmpty && pending.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: WebErpTheme.cardDecoration(context),
            child: const Text('No students on the register or markbook yet.'),
          )
        else ...[
          if (red.isNotEmpty) _section('Red — below 75%', red),
          if (orange.isNotEmpty) _section('Orange — 75% to 85%', orange),
          if (green.isNotEmpty) _section('Green — above 85%', green),
          if (pending.isNotEmpty)
            _section(
              'Needs teacher scores (participation and behaviour)',
              pending,
            ),
        ],
      ],
    );
  }

  Widget _legend() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final band in [
            StandingBand.red,
            StandingBand.orange,
            StandingBand.green,
            StandingBand.pending,
          ])
            Chip(
              label: Text(band.label),
              backgroundColor:
                  standingBandColor(band).withValues(alpha: 0.16),
              side: BorderSide(color: standingBandColor(band)),
            ),
        ],
      ),
    );
  }

  Widget _section(String title, List<StudentRiskProfile> items) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 8, top: 4),
            child: Text(title, style: Theme.of(context).textTheme.titleSmall),
          ),
          for (final p in items)
            AtRiskStudentCard(
              key: ValueKey('risk-${p.className}-${p.studentName}'),
              profile: p,
              canAssess: _canScore,
            ),
        ],
      ),
    );
  }

  Widget _list(List<StudentRiskProfile> items, {required String empty}) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: WebErpTheme.cardDecoration(context),
            child: Text(empty),
          )
        else
          for (final p in items)
            AtRiskStudentCard(
              key: ValueKey('risk-${p.className}-${p.studentName}'),
              profile: p,
              canAssess: _canScore,
            ),
      ],
    );
  }

  Widget _compareTab(List<StudentRiskProfile> profiles) {
    final both = profiles.where((p) => p.hasGrades && p.sessions > 0).toList()
      ..sort((a, b) => (a.gradeAverage ?? 0).compareTo(b.gradeAverage ?? 0));
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Each row is one student: smart attendance from the live register and '
          'average from the markbook. Teachers still enter participation and behaviour.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        if (both.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: WebErpTheme.cardDecoration(context),
            child: const Text(
              'Need both attendance sessions and subject marks to compare.',
            ),
          )
        else
          for (final p in both)
            AtRiskStudentCard(
              key: ValueKey('cmp-${p.className}-${p.studentName}'),
              profile: p,
              canAssess: _canScore,
            ),
      ],
    );
  }

  Widget _insightsTab(List<TeacherClassInsight> insights) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Class-level picture from the same attendance, markbook, and teacher '
          'scores. Use this for academic check-ins, not HR or payroll.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        if (insights.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: WebErpTheme.cardDecoration(context),
            child: const Text('No class insights yet.'),
          )
        else
          for (final item in insights)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: DecoratedBox(
                decoration: WebErpTheme.cardDecoration(context),
                child: ListTile(
                  title: Text(item.className),
                  subtitle: Text(
                    'Attendance ${(item.attendanceRate * 100).round()}% · '
                    '${item.gradeAverage == null ? 'no marks' : 'marks ${item.gradeAverage!.toStringAsFixed(0)}%'} · '
                    '${item.atRiskCount} red · '
                    '${item.highAbsenceCount} high absence · '
                    '${item.lowGradeCount} low marks\n${item.note}',
                  ),
                  isThreeLine: true,
                ),
              ),
            ),
      ],
    );
  }
}
