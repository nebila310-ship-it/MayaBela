import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/services/class_structure_service.dart';
import 'package:mayabela/services/persistence/browser_storage_policy.dart';
import 'package:mayabela/services/persistence/teacher_persistence_service.dart';
import 'package:mayabela/services/rbac/module_access.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/widgets/admin_edit_dialog.dart';
import 'package:mayabela/widgets/admin_form_ui.dart';
import 'package:mayabela/widgets/teacher_class_assignment_editor.dart';

/// Opens the class/section assignment editor used on teacher profiles.
Future<bool> showAssignTeacherClassesDialog({
  required BuildContext context,
  required AdminTeacherRecord teacher,
}) async {
  if (!ModuleAccess.canAssignTeachers) return false;
  final s = AppLocale.instance.strings;
  final schoolGrades = ClassStructureService.instance.gradesForSchool();
  final originalAssignments = teacherClassAssignmentsFromRecord(teacher);
  final assignmentEntries = teacherAssignmentEntriesFromRecord(
    teacher,
    schoolGrades: schoolGrades,
  );
  final theme = AdminFormTheme.teacher;

  final saved = await showAdminFormDialog(
    context: context,
    title: s.assignTeacherClasses,
    subtitle: teacher.fullName,
    accent: theme.primary,
    icon: Icons.class_outlined,
    saveBlockedReason: (_) {
      final built = buildTeacherClassAssignments(assignmentEntries);
      if (built.isEmpty && originalAssignments.isEmpty) {
        return s.atLeastOneClass;
      }
      return null;
    },
    canSave: (_) {
      final built = buildTeacherClassAssignments(assignmentEntries);
      return built.isNotEmpty || originalAssignments.isNotEmpty;
    },
    builder: (ctx, setDialogState) => TeacherClassAssignmentEditor(
      entries: assignmentEntries,
      schoolGrades: schoolGrades,
      accent: theme.primary,
      secondary: theme.secondary,
      onChanged: () => setDialogState(() {}),
    ),
  );

  if (saved != true) {
    disposeTeacherAssignmentEntries(assignmentEntries);
    return false;
  }

  final assignments = resolveTeacherClassAssignmentsForSave(
    entries: assignmentEntries,
    fallback: originalAssignments,
  );
  if (assignments.isEmpty) {
    disposeTeacherAssignmentEntries(assignmentEntries);
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(s.atLeastOneClass)));
    }
    return false;
  }

  await ensureTeacherAssignmentSections(assignmentEntries);
  await ClassStructureService.instance.syncAfterTeacherAssignments(
    previousClassNames: originalAssignments.map((a) => a.className),
    nextClassNames: assignments.map((a) => a.className),
  );
  final assignedClass = assignments.map((a) => a.className).toSet().join(', ');
  final roles = assignments.map((a) => a.role).toSet().toList();
  final derivedSubjects = TeacherRegistryService.subjectsFromAssignments(
    assignments,
  );

  final updated = teacher.copyWith(
    subjects: derivedSubjects.isNotEmpty ? derivedSubjects : teacher.subjects,
    classAssignments: assignments,
    assignedClass: assignedClass,
    roles: roles,
  );
  disposeTeacherAssignmentEntries(assignmentEntries);

  TeacherRegistryService.instance.updateTeacher(updated);
  SchoolDataService.instance.setTeacherAssignmentsFromRegistry(updated);
  try {
    await TeacherPersistenceService.instance.saveClassAssignments(updated);
  } catch (_) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            BrowserStoragePolicy.enforced
                ? 'Could not save class assignments to the cloud. Wait until Ready, then assign again.'
                : 'Could not upload class assignments. They are on this device only until the next sync.',
          ),
          backgroundColor: Colors.red.shade700,
          duration: const Duration(seconds: 8),
        ),
      );
    }
    return false;
  }
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(s.teacherUpdated), backgroundColor: Colors.green),
    );
  }
  return true;
}
