import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/models/attendance_intelligence_models.dart';
import 'package:mayabela/services/attendance_intelligence_service.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';
import 'package:mayabela/widgets/student_photo_avatar.dart';

/// Expandable student card: factor scores plus staff evaluate / assess.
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

  @override
  void initState() {
    super.initState();
    _notes = TextEditingController(text: p.assessment?.notes ?? '');
    _status = p.assessment?.status ?? AtRiskAssessmentStatus.none;
    _scores = {
      for (final factor in p.factorScores)
        factor.id: TextEditingController(
          text: factor.overridden
              ? factor.score?.toStringAsFixed(0) ?? ''
              : (p.assessment?.scores[factor.id]?.toStringAsFixed(0) ?? ''),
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
    _scores.forEach((id, controller) {
      final n = double.tryParse(controller.text.trim());
      if (n != null) scores[id] = n.clamp(0, 100);
    });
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
      SnackBar(content: Text('Assessment saved for ${p.studentName}.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final standing = p.standing;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: DecoratedBox(
        decoration: WebErpTheme.cardDecoration(context),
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
              '${p.className} · ${p.level.detail}\n'
              'Attendance ${(p.attendanceRate * 100).round()}% · '
              'absent ${p.absent}/${p.sessions}'
              '${p.hasGrades ? ' · marks ${p.gradeAverage!.toStringAsFixed(0)}%' : ' · no marks yet'}'
              '${standing == null ? '' : ' · standing ${standing.toStringAsFixed(0)}%'}'
              '${p.assessment == null || p.assessment!.status == AtRiskAssessmentStatus.none ? '' : ' · ${_statusLabel(p.assessment!.status)}'}',
            ),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Failing weight ${(p.failingWeightShare * 100).round()}% of the school mix'
                  '${p.patterns.isEmpty ? '' : '\n${p.patterns.map((x) => x.label).join(' · ')}'}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(height: 8),
              for (final factor in p.factorScores) _factorRow(context, factor),
              if (widget.canAssess) ...[
                const SizedBox(height: 12),
                Text(tr('Evaluate and assess'),
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                const SizedBox(height: 4),
                Text(tr('Enter a score to include a factor that has no live data, or to override one that does. '
                  'Notes stay on this school record for the next review.'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<AtRiskAssessmentStatus>(
                  key: ValueKey('assess-status-${p.studentName}-$_status'),
                  initialValue: _status,
                  decoration: InputDecoration(
                    labelText: tr('Review status'),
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
                  decoration: InputDecoration(
                    labelText: tr('Assessment notes'),
                    hintText: tr('What staff observed, who was contacted, next step…'),
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? 'Saving…' : 'Save assessment'),
                  ),
                ),
              ],
            ],
          ),
        ),
        ),
      ),
    );
  }

  Widget _factorRow(BuildContext context, AtRiskFactorScore factor) {
    _scores.putIfAbsent(
      factor.id,
      () => TextEditingController(
        text: factor.overridden ? factor.score?.toStringAsFixed(0) ?? '' : '',
      ),
    );
    final scheme = Theme.of(context).colorScheme;
    final tone = factor.fails
        ? scheme.error
        : factor.hasScore
            ? scheme.primary
            : scheme.outline;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Icon(
              factor.fails
                  ? Icons.warning_amber_rounded
                  : factor.hasScore
                      ? Icons.check_circle_outline
                      : Icons.help_outline,
              size: 18,
              color: tone,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${factor.label} · weight ${factor.weight.toStringAsFixed(0)} · below ${factor.threshold.toStringAsFixed(0)}%',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  factor.hasScore
                      ? '${factor.score!.toStringAsFixed(0)}%'
                          '${factor.overridden ? ' (staff score)' : ''}'
                          '${factor.detail == null ? '' : ' · ${factor.detail}'}'
                      : (factor.detail ?? 'No data yet'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          if (widget.canAssess)
            SizedBox(
              width: 88,
              child: TextField(
                controller: _scores[factor.id],
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: tr('Score'),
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
