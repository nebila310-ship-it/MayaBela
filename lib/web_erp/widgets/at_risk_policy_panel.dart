import 'package:flutter/material.dart';

import 'package:mayabela/models/attendance_intelligence_models.dart';
import 'package:mayabela/services/attendance_intelligence_service.dart';
import 'package:mayabela/web_erp/theme/web_erp_theme.dart';

/// Admin editor for at-risk weights, cutoffs, and extra evaluation factors.
class AtRiskPolicyPanel extends StatefulWidget {
  const AtRiskPolicyPanel({super.key, required this.canManage});

  final bool canManage;

  @override
  State<AtRiskPolicyPanel> createState() => _AtRiskPolicyPanelState();
}

class _AtRiskPolicyPanelState extends State<AtRiskPolicyPanel> {
  late AtRiskPolicy _draft;
  final _share = TextEditingController();
  final _customLabel = TextEditingController();
  final _customWeight = TextEditingController(text: '10');
  final _customThreshold = TextEditingController(text: '75');
  bool _saving = false;

  AttendanceIntelligenceService get _intel =>
      AttendanceIntelligenceService.instance;

  @override
  void initState() {
    super.initState();
    _draft = _intel.policy;
    _share.text = (_draft.atRiskFailingShare * 100).round().toString();
  }

  @override
  void dispose() {
    _share.dispose();
    _customLabel.dispose();
    _customWeight.dispose();
    _customThreshold.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!widget.canManage || _saving) return;
    setState(() => _saving = true);
    final share = (double.tryParse(_share.text.trim()) ?? 50).clamp(1, 100) / 100;
    await _intel.savePolicy(_draft.copyWith(atRiskFailingShare: share));
    if (!mounted) return;
    setState(() {
      _draft = _intel.policy;
      _saving = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('At-risk rules saved for this school.')),
    );
  }

  Future<void> _reset() async {
    if (!widget.canManage || _saving) return;
    setState(() => _saving = true);
    await _intel.savePolicy(AtRiskPolicy.defaults);
    if (!mounted) return;
    setState(() {
      _draft = _intel.policy;
      _share.text = (_draft.atRiskFailingShare * 100).round().toString();
      _saving = false;
    });
  }

  void _addCustom() {
    final label = _customLabel.text.trim();
    if (label.isEmpty) return;
    final weight = double.tryParse(_customWeight.text.trim()) ?? 10;
    final threshold = double.tryParse(_customThreshold.text.trim()) ?? 75;
    final id =
        'custom_${label.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_')}';
    setState(() {
      _draft = _draft.withFactor(
        AtRiskFactor(
          id: id.isEmpty ? 'custom_${DateTime.now().millisecondsSinceEpoch}' : id,
          label: label,
          weight: weight.clamp(0, 100),
          threshold: threshold.clamp(0, 100),
          custom: true,
        ),
      );
      _customLabel.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DecoratedBox(
        decoration: WebErpTheme.cardDecoration(context),
        child: Material(
          color: Colors.transparent,
          child: ExpansionTile(
          leading: const Icon(Icons.tune_outlined),
          title: const Text('At-risk rules'),
          subtitle: Text(
            widget.canManage
                ? 'Four-factor average: grades and attendance are automatic; teachers score participation and behaviour. Red below 75%, orange 75%–85%, green above 85%.'
                : 'Red below 75%, orange 75%–85%, green above 85%. Teachers enter participation and behaviour.',
          ),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text(
              'Standing is the average of grades (markbook), attendance (smart '
              'attendance), participation (teacher), and behaviour (teacher, after '
              'incidents). Below 75% is red, 75%–85% is orange, above 85% is green. '
              'Reds stay at the top. You can still add extra factors for staff to score.',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 12),
            for (final factor in _draft.factors)
              _FactorEditor(
                factor: factor,
                readOnly: !widget.canManage,
                onChanged: (next) => setState(() => _draft = _draft.withFactor(next)),
                onRemove: factor.custom && widget.canManage
                    ? () => setState(() => _draft = _draft.withoutFactor(factor.id))
                    : null,
              ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _share,
                    enabled: widget.canManage,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'At-risk when failing weight reaches %',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            if (widget.canManage) ...[
              const SizedBox(height: 12),
              Text(
                'Add a custom factor',
                style: Theme.of(context).textTheme.titleSmall,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 220,
                    child: TextField(
                      controller: _customLabel,
                      decoration: const InputDecoration(
                        labelText: 'Name (e.g. Home support)',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 110,
                    child: TextField(
                      controller: _customWeight,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Weight',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 110,
                    child: TextField(
                      controller: _customThreshold,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Cutoff %',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  OutlinedButton(
                    onPressed: _addCustom,
                    child: const Text('Add factor'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? 'Saving…' : 'Save rules'),
                  ),
                  TextButton(
                    onPressed: _saving ? null : _reset,
                    child: const Text('Reset defaults'),
                  ),
                ],
              ),
            ],
          ],
        ),
        ),
      ),
    );
  }
}

class _FactorEditor extends StatelessWidget {
  const _FactorEditor({
    required this.factor,
    required this.readOnly,
    required this.onChanged,
    this.onRemove,
  });

  final AtRiskFactor factor;
  final bool readOnly;
  final ValueChanged<AtRiskFactor> onChanged;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Switch(
              value: factor.enabled,
              onChanged: readOnly
                  ? null
                  : (v) => onChanged(factor.copyWith(enabled: v)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 160,
                  child: Text(
                    factor.label,
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: TextFormField(
                    key: ValueKey('${factor.id}-w-${factor.weight}'),
                    initialValue: factor.weight.toStringAsFixed(0),
                    enabled: !readOnly,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Weight',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) {
                      final n = double.tryParse(v.trim());
                      if (n != null) onChanged(factor.copyWith(weight: n.clamp(0, 100)));
                    },
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: TextFormField(
                    key: ValueKey('${factor.id}-t-${factor.threshold}'),
                    initialValue: factor.threshold.toStringAsFixed(0),
                    enabled: !readOnly,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Below %',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    onChanged: (v) {
                      final n = double.tryParse(v.trim());
                      if (n != null) {
                        onChanged(factor.copyWith(threshold: n.clamp(0, 100)));
                      }
                    },
                  ),
                ),
                if (onRemove != null)
                  IconButton(
                    tooltip: 'Remove ${factor.label}',
                    onPressed: onRemove,
                    icon: const Icon(Icons.delete_outline),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
