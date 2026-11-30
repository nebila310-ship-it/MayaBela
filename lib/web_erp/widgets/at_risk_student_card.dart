import 'package:flutter/material.dart';

import 'package:mayabela/models/attendance_intelligence_models.dart';
import 'package:mayabela/services/attendance_intelligence_service.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/theme/classroom_palette.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';
import 'package:mayabela/widgets/student_photo_avatar.dart';

Color standingBandColor(StandingBand band) => switch (band) {
      StandingBand.red => ClassroomPalette.red,
      StandingBand.orange => ClassroomPalette.orange,
      StandingBand.green => ClassroomPalette.green,
      StandingBand.pending => ClassroomPalette.muted,
    };

/// Expandable student card: auto grade/attendance, teacher participation and
/// behaviour scores, incidents to date, and red / orange / green standing.
class AtRiskStudentCard extends StatefulWidget {
  const AtRiskStudentCard({
    super.key,
    required this.profile,
    required this.canAssess,
  });

  final StudentRiskProfile profile;
  final bool canAssess;

  @override
  State<AtRiskStudentCard> createState() => _AtRiskStudentCardState();
}

class _AtRiskStudentCardState extends State<AtRiskStudentCard> {
  late final TextEditingController _notes;
  late AtRiskAssessmentStatus _status;
  late Map<String, TextEditingController> _scores;
  bool _saving = false;

  StudentRiskProfile get p => widget.profile;

  bool _teacherOwned(AtRiskFactorScore factor) =>
      factor.id == AtRiskFactorIds.participation ||
      factor.id == AtRiskFactorIds.behaviour ||
      !AtRiskFactorIds.builtIn.contains(factor.id);

  @override
  void initState() {
    super.initState();
    _notes = TextEditingController(text: p.assessment?.notes ?? '');
    _status = p.assessment?.status ?? AtRiskAssessmentStatus.none;
    _scores = {
      for (final factor in p.factorScores.where(_teacherOwned))
        factor.id: TextEditingController(
          text: p.assessment?.scores[factor.id]?.toStringAsFixed(0) ??
              (factor.overridden ? factor.score?.toStringAsFixed(0) ?? '' : ''),
        ),
    };
  }

  @override
  void dispose() {
    _notes.dispose();
    for (final c in _scores.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!widget.canAssess || _saving) return;
    setState(() => _saving = true);
    final scores = <String, double>{};
    for (final factor in p.factorScores.where(_teacherOwned)) {
      final raw = _scores[factor.id]?.text.trim() ?? '';
      final n = double.tryParse(raw);
      if (n != null) scores[factor.id] = n.clamp(0, 100);
    }
    await AttendanceIntelligenceService.instance.saveAssessment(
      AtRiskAssessment(
        studentName: p.studentName,
        className: p.className,
        status: _status,
        notes: _notes.text.trim(),
        scores: scores,
        updatedBy: AuthService.currentUser?.username,
        updatedAt: DateTime.now(),
      ),
    );
    if (!mounted) return;
    setState(() => _saving = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Scores saved for ${p.studentName}.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final standing = p.standing;
    final tone = standingBandColor(p.band);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: WebErpTheme.cardDecoration(context),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(width: 6, constraints: const BoxConstraints(minHeight: 72), color: tone),
              Expanded(
                child: Material(
          color: Colors.transparent,
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              leading: StudentPhotoAvatar(
                studentId: p.studentId,
                name: p.studentName,
                radius: 20,
              ),
              title: Text(p.studentName),
              subtitle: Text(
                '${p.className} · ${p.band.label}'
                '${standing == null ? '' : ' · average ${standing.toStringAsFixed(0)}%'}\n'
                'Attendance ${(p.attendanceRate * 100).round()}% from smart attendance · '
                '${p.hasGrades ? 'marks ${p.gradeAverage!.toStringAsFixed(0)}%' : 'no marks yet'}',
              ),
              trailing: Chip(
                label: Text(p.band.shortLabel),
                backgroundColor: tone.withValues(alpha: 0.16),
                side: BorderSide(color: tone),
                visualDensity: VisualDensity.compact,
              ),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Grades and attendance are taken automatically. Teachers score '
                    'participation and behaviour after reviewing incidents to date.'
                    '${p.patterns.isEmpty ? '' : '\n${p.patterns.map((x) => x.label).join(' · ')}'}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: 8),
                for (final factor in p.factorScores) _factorRow(context, factor),
                if (p.factor(AtRiskFactorIds.behaviour) != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Behavioural incidents to date',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  if (p.incidents.isEmpty)
                    Text(
                      'No behavioural incidents on file for this student yet.',
                      style: Theme.of(context).textTheme.bodySmall,
                    )
                  else
                    for (final incident in p.incidents) _incidentRow(incident),
                ],
                if (widget.canAssess) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Teacher scores',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Enter participation and a behaviour score after reading the incidents. '
                    'The four-factor average turns red below 75%, orange from 75% to 85%, and green above 85%.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<AtRiskAssessmentStatus>(
                    key: ValueKey('assess-status-${p.studentName}-$_status'),
                    initialValue: _status,
                    decoration: const InputDecoration(
                      labelText: 'Review status',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final value in AtRiskAssessmentStatus.values)
                        DropdownMenuItem(
                          value: value,
                          child: Text(_statusLabel(value)),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _status = v);
                    },
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    key: const Key('at-risk-assessment-notes'),
                    controller: _notes,
                    minLines: 2,
                    maxLines: 4,
                    decoration: const InputDecoration(
                      labelText: 'Assessment notes',
                      hintText: 'What you observed after the incidents…',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Saving…' : 'Save teacher scores'),
                    ),
                  ),
                ],
              ],
            ),
          ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _incidentRow(BehaviourIncident incident) {
    final day =
        '${incident.createdAt.year}-${incident.createdAt.month.toString().padLeft(2, '0')}-${incident.createdAt.day.toString().padLeft(2, '0')}';
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: ListTile(
        dense: true,
        contentPadding: EdgeInsets.zero,
        leading: Icon(
          incident.open ? Icons.report_outlined : Icons.check_circle_outline,
          size: 18,
        ),
        title: Text(incident.title),
        subtitle: Text(
          '$day · ${incident.kindLabel} · ${incident.statusLabel}'
          '${incident.description.trim().isEmpty ? '' : '\n${incident.description}'}',
        ),
      ),
    );
  }

  Widget _factorRow(BuildContext context, AtRiskFactorScore factor) {
    final teacherOwned = _teacherOwned(factor);
    if (teacherOwned) {
      _scores.putIfAbsent(
        factor.id,
        () => TextEditingController(
          text: factor.overridden ? factor.score?.toStringAsFixed(0) ?? '' : '',
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Icon(
              factor.hasScore
                  ? Icons.check_circle_outline
                  : Icons.help_outline,
              size: 18,
              color: factor.hasScore
                  ? standingBandColor(p.band)
                  : ClassroomPalette.muted,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  factor.label,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  factor.hasScore
                      ? '${factor.score!.toStringAsFixed(0)}% · ${factor.detail ?? ''}'
                      : (factor.detail ?? 'No data yet'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (widget.canAssess && teacherOwned)
            SizedBox(
              width: 88,
              child: TextField(
                key: Key('score-${p.studentName}-${factor.id}'),
                controller: _scores[factor.id],
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Score',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ),
        ],
      ),
    );
  }

  static String _statusLabel(AtRiskAssessmentStatus status) => switch (status) {
        AtRiskAssessmentStatus.none => 'Not reviewed',
        AtRiskAssessmentStatus.watching => 'Watching',
        AtRiskAssessmentStatus.intervention => 'Intervention',
        AtRiskAssessmentStatus.cleared => 'Cleared by staff',
      };
}
