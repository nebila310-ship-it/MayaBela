import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/models/attendance_intelligence_models.dart';
import 'package:mayabela/services/attendance_intelligence_service.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/rbac/module_access.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';
import 'package:mayabela/web_erp/utils/web_viewport.dart';
import 'package:mayabela/web_erp/widgets/at_risk_policy_panel.dart';
import 'package:mayabela/web_erp/widgets/at_risk_student_card.dart';

/// Staff desk: absence patterns, weighted at-risk, admin evaluate / assess.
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

  List<String> get _classes {
    final schoolId = AuthService.activeSchoolId;
    final names = <String>{
      ...StudentRegistryService.instance.classNamesForSchool(schoolId),
      ...SchoolRegistryService.instance.sectionsForSchool(schoolId),
    };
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
      return Center(
        child: Text(tr('You do not have access to at-risk flags.')),
      );
    }
    _intel.ensureLoaded();
    return ListenableBuilder(
      listenable: _intel,
      builder: (context, _) {
        final policy = _intel.policy;
        final gradeCut =
            policy.factor(AtRiskFactorIds.grade)?.threshold ??
            AttendanceIntelligenceThresholds.lowGradeThreshold;
        final profiles = _intel.profiles(className: _className);
        final atRisk = profiles.where((p) => p.isAtRisk).toList();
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
                    tr('Attendance intelligence'),
                    style: WebErpTheme.sectionTitle(context),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Weighted flags: grades (below ${gradeCut.toStringAsFixed(0)}%), '
                    'attendance, participation, and behaviour. Expand a student to '
                    'see each factor and to evaluate. This reads the live register '
                    'and markbook — it does not enter grades. Predictive / ML scoring '
                    'comes later.',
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
                          decoration: InputDecoration(
                            labelText: tr('Class'),
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            DropdownMenuItem<String?>(
                              value: null,
                              child: Text(tr('All classes')),
                            ),
                            for (final name in _classes)
                              DropdownMenuItem(value: name, child: Text(name)),
                          ],
                          onChanged: (v) => setState(() => _className = v),
                        ),
                      ),
                      TextButton(
                        onPressed: () => widget.onNavigate?.call('attendance'),
                        child: Text(tr('Daily attendance')),
                      ),
                      TextButton(
                        onPressed: () => widget.onNavigate?.call('grades'),
                        child: Text(tr('Grade overview')),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TabBar(
                    controller: _tabs,
                    isScrollable: true,
                    tabs: [
                      Tab(text: 'At-risk (${atRisk.length})'),
                      Tab(text: 'Patterns (${patterned.length})'),
                      Tab(text: tr('Attendance vs grades')),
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
                  _list(
                    atRisk,
                    empty:
                        'No students currently meet the weighted at-risk rule.',
                    showPolicy: true,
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

  Widget _list(
    List<StudentRiskProfile> items, {
    required String empty,
    bool showPolicy = false,
  }) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (showPolicy) AtRiskPolicyPanel(canManage: _canManage),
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
              canAssess: _canManage,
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
          tr(
            'Each row is one student: absence rate from the live register, '
            'average from the Phase B markbook, plus the weighted standing. '
            'Nothing here writes a score.',
          ),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        if (both.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: WebErpTheme.cardDecoration(context),
            child: Text(
              tr('Need both attendance sessions and subject marks to compare.'),
            ),
          )
        else
          for (final p in both)
            AtRiskStudentCard(
              key: ValueKey('cmp-${p.className}-${p.studentName}'),
              profile: p,
              canAssess: _canManage,
            ),
      ],
    );
  }

  Widget _insightsTab(List<TeacherClassInsight> insights) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          tr(
            'Class-level picture from the same attendance, markbook, participation, '
            'and behaviour rows. Use this for academic check-ins, not HR or payroll.',
          ),
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 12),
        if (insights.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: WebErpTheme.cardDecoration(context),
            child: Text(tr('No class insights yet.')),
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
                    '${item.atRiskCount} at-risk · '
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
