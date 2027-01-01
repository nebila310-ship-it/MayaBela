import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/services/rbac/staff_permissions.dart';
import 'package:mayabela/web_erp/utils/web_viewport.dart';
import 'package:mayabela/widgets/staff_role_labels.dart';

export 'package:mayabela/widgets/staff_role_labels.dart';

/// Table-style role picker (same mental model as the staff directory Role column).
/// Prefer this over stacked checkboxes so the chosen role is obvious.
/// On narrow/phone widths, uses tappable list rows instead of a DataTable.
class StaffRolePickerTable extends StatefulWidget {
  const StaffRolePickerTable({
    super.key,
    required this.roles,
    required this.selected,
    required this.onChanged,
    this.multiSelect = false,
    this.accent = const Color(0xFF4527A0),
    this.isRoleEnabled,
    this.emptyHint = 'No roles available.',
  });

  final List<StaffRole> roles;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;

  /// When false, tapping a role replaces the selection (one role only).
  final bool multiSelect;
  final Color accent;
  final bool Function(StaffRole role)? isRoleEnabled;
  final String emptyHint;

  @override
  State<StaffRolePickerTable> createState() => _StaffRolePickerTableState();
}

class _StaffRolePickerTableState extends State<StaffRolePickerTable> {
  final _query = TextEditingController();

  @override
  void initState() {
    super.initState();
    _query.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<StaffRole> get _visibleRoles {
    final q = _query.text.trim().toLowerCase();
    if (q.isEmpty) return widget.roles;
    return [
      for (final role in widget.roles)
        if (_roleMatches(role, q)) role,
    ];
  }

  bool _roleMatches(StaffRole role, String q) {
    return role.key.contains(q) ||
        role.labelEn.toLowerCase().contains(q) ||
        role.labelAm.toLowerCase().contains(q) ||
        role.labelOm.toLowerCase().contains(q);
  }

  void _toggle(StaffRole role) {
    final enabled = widget.isRoleEnabled?.call(role) ?? true;
    if (!enabled) return;
    final next = Set<String>.from(widget.selected);
    if (widget.multiSelect) {
      if (next.contains(role.key)) {
        next.remove(role.key);
      } else {
        next.add(role.key);
      }
    } else {
      if (next.contains(role.key) && next.length == 1) {
        next.clear();
      } else {
        next
          ..clear()
          ..add(role.key);
      }
    }
    widget.onChanged(next);
  }

  String _typeLabel(StaffRole role) {
    if (role.ownerOnly) return 'Owner only';
    if (role.basedOn != null && role.basedOn!.isNotEmpty) {
      final source = StaffRoles.lookup(role.basedOn!);
      return source == null
          ? 'Titled position'
          : 'From ${source.labelEn}';
    }
    if (role.builtIn) return 'Built-in';
    return 'Custom';
  }

  @override
  Widget build(BuildContext context) {
    final s = AppLocale.instance.strings;
    if (widget.roles.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Text(
          widget.emptyHint,
          style: TextStyle(color: Colors.grey.shade600),
        ),
      );
    }

    final selectedLabel = widget.selected.isEmpty
        ? 'None selected'
        : staffRolesSummary(widget.selected.toList(), s);
    final narrow = WebViewport.isNarrow(context);
    final visible = _visibleRoles;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: widget.selected.isEmpty
                ? Colors.orange.shade50
                : widget.accent.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: widget.selected.isEmpty
                  ? Colors.orange.shade200
                  : widget.accent.withValues(alpha: 0.35),
            ),
          ),
          child: Row(
            children: [
              Icon(
                widget.selected.isEmpty
                    ? Icons.warning_amber_rounded
                    : Icons.check_circle_outline,
                size: 18,
                color: widget.selected.isEmpty
                    ? Colors.orange.shade800
                    : widget.accent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.multiSelect
                      ? 'Selected role(s): $selectedLabel'
                      : 'Selected role: $selectedLabel',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: widget.selected.isEmpty
                        ? Colors.orange.shade900
                        : null,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _query,
          decoration: InputDecoration(
            isDense: true,
            prefixIcon: const Icon(Icons.search, size: 20),
            hintText: 'Search roles (IT, nurse, unit leader…)',
            suffixIcon: _query.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear',
                    icon: const Icon(Icons.clear, size: 18),
                    onPressed: _query.clear,
                  ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          widget.multiSelect
              ? 'Tap a row to add or remove a role.'
              : 'Tap one row to choose the role for this staff member.',
          style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
        ),
        const SizedBox(height: 4),
        if (visible.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'No matching roles. Try another search, or add a custom role.',
              style: TextStyle(color: Colors.grey.shade600),
            ),
          )
        else if (narrow)
          Column(
            children: [
              for (final role in visible)
                Builder(
                  builder: (context) {
                    final enabled = widget.isRoleEnabled?.call(role) ?? true;
                    final isSelected = widget.selected.contains(role.key);
                    return Material(
                      color: isSelected
                          ? widget.accent.withValues(alpha: 0.12)
                          : enabled
                              ? null
                              : Colors.grey.shade100,
                      child: ListTile(
                        enabled: enabled,
                        selected: isSelected,
                        onTap: enabled ? () => _toggle(role) : null,
                        title: Text(
                          staffRoleLabel(role, s),
                          style: TextStyle(
                            fontWeight:
                                isSelected ? FontWeight.w700 : FontWeight.w500,
                          ),
                        ),
                        subtitle: Text(
                          _typeLabel(role),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade700,
                          ),
                        ),
                        trailing: isSelected
                            ? Icon(
                                Icons.check_circle,
                                color: widget.accent,
                                size: 22,
                              )
                            : Icon(
                                Icons.circle_outlined,
                                color: Colors.grey.shade400,
                                size: 22,
                              ),
                      ),
                    );
                  },
                ),
            ],
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: DataTable(
              showCheckboxColumn: false,
              headingRowHeight: 40,
              dataRowMinHeight: 44,
              dataRowMaxHeight: 56,
              columns: const [
                DataColumn(label: Text('Role')),
                DataColumn(label: Text('Type')),
                DataColumn(label: Text('Status')),
              ],
              rows: [
                for (final role in visible)
                  DataRow(
                    selected: widget.selected.contains(role.key),
                    color: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.selected)) {
                        return widget.accent.withValues(alpha: 0.12);
                      }
                      if (states.contains(WidgetState.disabled)) {
                        return Colors.grey.shade100;
                      }
                      return null;
                    }),
                    onSelectChanged:
                        (widget.isRoleEnabled?.call(role) ?? true)
                            ? (_) => _toggle(role)
                            : null,
                    cells: [
                      DataCell(
                        Text(
                          staffRoleLabel(role, s),
                          style: TextStyle(
                            fontWeight: widget.selected.contains(role.key)
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      DataCell(
                        Text(
                          _typeLabel(role),
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade700,
                          ),
                        ),
                      ),
                      DataCell(
                        widget.selected.contains(role.key)
                            ? Text(
                                'Selected',
                                style: TextStyle(
                                  color: widget.accent,
                                  fontWeight: FontWeight.w700,
                                ),
                              )
                            : Text(
                                '—',
                                style: TextStyle(color: Colors.grey.shade400),
                              ),
                      ),
                    ],
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
