import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/persistence/cloud_save_honesty.dart';
import 'package:mayabela/services/section_teacher_assignment_service.dart';
import 'package:mayabela/services/teacher_registry_service.dart';
import 'package:mayabela/widgets/subject_multi_picker.dart';

/// Add registered homeroom teachers to this section. Existing homeroom
/// teachers stay — this does not pick a single “the” homeroom teacher.
Future<void> showAssignHomeroomTeacherDialog({
  required BuildContext context,
  required String className,
  String? currentTeacherId,
  Iterable<String> currentTeacherIds = const [],
}) async {
  final s = AppLocale.instance.strings;
  final schoolId = AuthService.activeSchoolId;
  final alreadyOnClass = <String>{
    for (final teacher
        in TeacherRegistryService.instance.staffTeachersForSchool(schoolId))
      if (TeacherRegistryService.actsAsHomeroomFor(teacher, className))
        teacher.teacherId.trim().toUpperCase(),
    for (final raw in [...currentTeacherIds, ?currentTeacherId])
      if (raw.trim().isNotEmpty) raw.trim().toUpperCase(),
  };
  final teachers =
      TeacherRegistryService.instance
          .staffTeachersForSchool(schoolId)
          .where(
            (t) =>
                t.isActive &&
                TeacherRegistryService.isRegisteredHomeroom(t) &&
                !alreadyOnClass.contains(t.teacherId.trim().toUpperCase()),
          )
          .toList()
        ..sort((a, b) => a.fullName.compareTo(b.fullName));

  final selected = <String>{};

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          return AlertDialog(
            title: Text(s.homeroomTeachers),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    className,
                    style: TextStyle(
                      color: Colors.grey.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    s.selectHomeroomTeachersHint,
                    style: TextStyle(
                      color: Colors.grey.shade600,
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (teachers.isEmpty)
                    Text(s.noTeachersInSection)
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 360),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: teachers.length,
                        itemBuilder: (context, index) {
                          final t = teachers[index];
                          final id = t.teacherId.trim().toUpperCase();
                          return CheckboxListTile(
                            dense: true,
                            value: selected.contains(id),
                            title: Text(t.fullName),
                            subtitle: Text(t.teacherId),
                            onChanged: (checked) {
                              setLocal(() {
                                if (checked == true) {
                                  selected.add(id);
                                } else {
                                  selected.remove(id);
                                }
                              });
                            },
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(s.cancel),
              ),
              FilledButton(
                onPressed: teachers.isEmpty || selected.isEmpty
                    ? null
                    : () => Navigator.pop(ctx, true),
                child: Text(s.save),
              ),
            ],
          );
        },
      );
    },
  );

  if (ok != true || selected.isEmpty || !context.mounted) return;
  final outcome = await SectionTeacherAssignmentService.instance
      .setHomeroomTeachers(className: className, teacherIds: selected);
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      CloudSaveHonesty.snackBar(
        savedOk: s.teacherUpdated,
        outcome: outcome,
        strings: s,
      ),
    );
  }
}

Future<void> showAssignSubjectTeacherDialog({
  required BuildContext context,
  required String className,
  String? teacherId,
  List<String> initialSubjects = const [],
}) async {
  final s = AppLocale.instance.strings;
  final schoolId = AuthService.activeSchoolId;
  final teachers =
      TeacherRegistryService.instance
          .staffTeachersForSchool(schoolId)
          .where((t) => t.isActive)
          .toList()
        ..sort((a, b) => a.fullName.compareTo(b.fullName));

  String? selected = teacherId?.trim().toUpperCase();
  if (selected != null &&
      selected.isNotEmpty &&
      !teachers.any((t) => t.teacherId == selected)) {
    selected = null;
  }
  var subjects = List<String>.from(initialSubjects);

  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setLocal) {
          return AlertDialog(
            title: Text(s.subjectTeacher),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      className,
                      style: TextStyle(
                        color: Colors.grey.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (teachers.isEmpty)
                      Text(s.noTeachersInSection)
                    else
                      DropdownButtonFormField<String>(
                        initialValue: selected,
                        decoration: InputDecoration(
                          labelText: s.teachersTab,
                          border: const OutlineInputBorder(),
                        ),
                        items: teachers
                            .map(
                              (t) => DropdownMenuItem(
                                value: t.teacherId,
                                child: Text('${t.fullName} (${t.teacherId})'),
                              ),
                            )
                            .toList(),
                        onChanged: teacherId != null
                            ? null
                            : (v) => setLocal(() => selected = v),
                      ),
                    const SizedBox(height: 12),
                    SubjectMultiPicker(
                      selected: subjects,
                      onChanged: (values) => setLocal(() => subjects = values),
                      accent: Colors.indigo,
                      label: s.subject,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(s.cancel),
              ),
              FilledButton(
                onPressed: selected == null || subjects.isEmpty
                    ? null
                    : () => Navigator.pop(ctx, true),
                child: Text(s.save),
              ),
            ],
          );
        },
      );
    },
  );

  if (ok != true || selected == null || !context.mounted) return;
  final outcome = await SectionTeacherAssignmentService.instance
      .upsertSubjectTeacher(
        className: className,
        teacherId: selected!,
        subjects: subjects,
      );
  if (context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      CloudSaveHonesty.snackBar(
        savedOk: s.teacherUpdated,
        outcome: outcome,
        strings: s,
      ),
    );
  }
}
