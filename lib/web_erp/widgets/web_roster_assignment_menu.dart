import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/rbac/module_access.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/theme/classroom_palette.dart';
import 'package:mayabela/widgets/assign_teacher_classes_dialog.dart';
import 'package:mayabela/widgets/staff_role_labels.dart';
import 'package:mayabela/widgets/staff_roles_dialog.dart';

/// Compact assignment/role trigger so the directory column stays narrow.
class WebRosterAssignmentMenu extends StatelessWidget {
  const WebRosterAssignmentMenu({
    super.key,
    required this.teacher,
    required this.staffMode,
    this.onChanged,
  });

  final AdminTeacherRecord teacher;
  final bool staffMode;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    final s = AppLocale.instance.strings;
    final unassigned = staffMode
        ? teacher.staffRoles.isEmpty
        : teacher.classAssignments.isEmpty &&
              teacher.assignedClass.trim().isEmpty;
    final label = staffMode ? _staffLabel(s) : _classLabel(s);
    final canEdit = staffMode
        ? AuthService.canAssignStaffRoles
        : ModuleAccess.canAssignTeachers;
    final lines = staffMode
        ? _staffLines(s)
        : classroomAssignmentSummary(teacher, s)
              .split('; ')
              .map((line) => line.trim())
              .where((line) => line.isNotEmpty)
              .toList();

    return PopupMenuButton<String>(
      key: Key('assignment-menu-${teacher.teacherId}'),
      tooltip: staffMode ? s.staffRolesTitle : s.assignTeacherClasses,
      offset: const Offset(0, 36),
      enabled: lines.isNotEmpty || canEdit,
      onSelected: (value) async {
        if (value == 'edit-classes') {
          final saved = await showAssignTeacherClassesDialog(
            context: context,
            teacher: teacher,
          );
          if (saved) onChanged?.call();
          return;
        }
        if (value == 'edit-roles') {
          await showStaffRolesDialog(
            context: context,
            teacher: teacher,
            onSaved: onChanged,
          );
        }
      },
      itemBuilder: (context) => [
        if (lines.isEmpty)
          PopupMenuItem<String>(
            enabled: false,
            child: Text(staffMode ? s.noRoleYet : s.unassigned),
          )
        else
          for (final line in lines)
            PopupMenuItem<String>(
              enabled: false,
              child: Text(line, maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
        if (canEdit) ...[
          const PopupMenuDivider(),
          PopupMenuItem<String>(
            value: staffMode ? 'edit-roles' : 'edit-classes',
            child: Text(staffMode ? s.staffRolesTitle : s.assignTeacherClasses),
          ),
        ],
      ],
      child: _AssignmentChip(
        label: label,
        unassigned: unassigned,
        enabled: lines.isNotEmpty || canEdit,
      ),
    );
  }

  String _classLabel(AppStrings s) {
    final names = teacher.assignedClassNames;
    if (names.isEmpty) return s.unassigned;
    if (names.length == 1) return names.first;
    return '${names.first} ${s.moreAssignments(names.length - 1)}';
  }

  String _staffLabel(AppStrings s) {
    final text = staffRolesSummary(
      teacher.staffRoles,
      s,
      schoolId: teacher.schoolId,
    ).trim();
    return text.isEmpty ? s.unassigned : text;
  }

  List<String> _staffLines(AppStrings s) {
    final text = _staffLabel(s);
    if (text == s.unassigned) return const [];
    return [text];
  }
}

class _AssignmentChip extends StatelessWidget {
  const _AssignmentChip({
    required this.label,
    required this.unassigned,
    required this.enabled,
  });

  final String label;
  final bool unassigned;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final color = unassigned ? ClassroomPalette.orange : ClassroomPalette.teal;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 188, minHeight: 36),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.28)),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                unassigned
                    ? Icons.hourglass_empty_rounded
                    : Icons.class_outlined,
                size: 16,
                color: color,
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: color,
                    fontWeight: FontWeight.w600,
                    fontSize: 12.5,
                    height: 1.2,
                  ),
                ),
              ),
              Icon(
                enabled ? Icons.expand_more_rounded : Icons.lock_outline,
                size: 18,
                color: color.withValues(alpha: 0.85),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
