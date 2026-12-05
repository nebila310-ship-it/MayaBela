import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/models/attendance_intelligence_models.dart';
import 'package:mayabela/services/attendance_intelligence_service.dart';
import 'package:mayabela/services/teacher_access_service.dart';
import 'package:mayabela/theme/teacher_theme.dart';
import 'package:mayabela/utils/scroll_safe_area.dart';
import 'package:mayabela/web_erp/widgets/at_risk_student_card.dart';
import 'package:mayabela/widgets/class_picker_bar.dart';

/// Teacher view of class at-risk flags and academic/attendance insights.
class TeacherAttendanceInsightsScreen extends StatefulWidget {
  const TeacherAttendanceInsightsScreen({super.key});

  @override
  State<TeacherAttendanceInsightsScreen> createState() =>
      _TeacherAttendanceInsightsScreenState();
}

class _TeacherAttendanceInsightsScreenState
    extends State<TeacherAttendanceInsightsScreen> {
  final _intel = AttendanceIntelligenceService.instance;
  final _access = TeacherAccessService.instance;
  String? _selectedClass;

  List<String> get _classOptions =>
      _access.myClasses.map((a) => a.className).toSet().toList()..sort();

  @override
  void initState() {
    super.initState();
    if (_classOptions.isNotEmpty) _selectedClass = _classOptions.first;
    _intel.ensureLoaded();
  }

  @override
  Widget build(BuildContext context) {
    const accent = TeacherTheme.primaryDark;
    return ListenableBuilder(
      listenable: Listenable.merge([AppLocale.instance, _intel]),
      builder: (context, _) {
        final className = _selectedClass;
        final profiles = className == null
            ? const <StudentRiskProfile>[]
            : _intel.profiles(className: className);
        final insights = className == null
            ? const <TeacherClassInsight>[]
            : _intel.teacherInsights(className: className);
        return Scaffold(
          backgroundColor: const Color(0xFFCFDBEA),
          appBar: AppBar(
            backgroundColor: accent,
            title: Text(AppLocale.instance.strings.dashboardTitle('at_risk')),
          ),
          body: Column(
            children: [
              if (_classOptions.isNotEmpty)
                ClassPickerBar(
                  label: AppLocale.instance.strings.className,
                  options: _classOptions,
                  selected: _selectedClass,
                  accent: accent,
                  onSelected: (value) => setState(() => _selectedClass = value),
                )
              else
                const Expanded(
                  child: Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No classes assigned.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ),
              if (_classOptions.isNotEmpty)
                Expanded(
                  child: ListView(
                    padding: listPagePadding(context),
                    children: [
                      const Text(
                        'Score participation and behaviour here. Grades come from '
                        'the markbook and attendance from smart attendance. Red is '
                        'below 75%, orange 75%–85%, green above 85%.',
                      ),
                      const SizedBox(height: 10),
                      for (final insight in insights)
                        Card(
                          child: ListTile(
                            title: Text(insight.className),
                            subtitle: Text(insight.note),
                          ),
                        ),
                      const SizedBox(height: 8),
                      if (profiles.isEmpty)
                        const Card(
                          child: ListTile(
                            title: Text('No students to review for this class.'),
                          ),
                        )
                      else
                        for (final p in profiles)
                          AtRiskStudentCard(
                            key: ValueKey('t-${p.className}-${p.studentName}'),
                            profile: p,
                            canAssess: true,
                          ),
                    ],
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}
