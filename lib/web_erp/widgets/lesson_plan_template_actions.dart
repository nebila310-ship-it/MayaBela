import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import 'package:mayabela/l10n/app_strings.dart';
import 'package:mayabela/models/lesson_plan_models.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/lesson_plan_pace_service.dart';
import 'package:mayabela/services/lesson_plan_service.dart';
import 'package:mayabela/services/lesson_plan_template_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/utils/web_file_utils.dart';

/// Download the readable template, or upload a filled file so the ERP fills weeks.
class LessonPlanTemplateActions extends StatelessWidget {
  const LessonPlanTemplateActions({
    super.key,
    this.className = '',
    this.subject = '',
    this.saveOnUpload = true,
    this.onImported,
    this.onDraft,
  });

  final String className;
  final String subject;
  final bool saveOnUpload;
  final ValueChanged<List<LessonPlan>>? onImported;
  final Future<void> Function(LessonPlanTemplateDraft draft)? onDraft;

  String get _schoolId => AuthService.activeSchoolId ?? '';

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        OutlinedButton.icon(
          onPressed: () => _download(context, LessonPlanCadence.weekly),
          icon: const Icon(Icons.download_outlined, size: 18),
          label: Text(tr('Download weekly template')),
        ),
        OutlinedButton.icon(
          onPressed: () => _download(context, LessonPlanCadence.term),
          icon: const Icon(Icons.calendar_month_outlined, size: 18),
          label: Text(tr('Download year / term template')),
        ),
        FilledButton.tonalIcon(
          onPressed: () => _upload(context),
          icon: const Icon(Icons.upload_file_outlined, size: 18),
          label: Text(tr('Upload filled plan')),
        ),
      ],
    );
  }

  Future<void> _download(
    BuildContext context,
    LessonPlanCadence cadence,
  ) async {
    final school = SchoolRegistryService.instance.lookup(_schoolId);
    final term = LessonPlanPace.termFor(_schoolId);
    final weeks = cadence == LessonPlanCadence.term
        ? LessonPlanPace.mondaysIn(term)
        : [LessonPlan.mondayOf(DateTime.now())];
    final bytes = LessonPlanTemplateService.buildWorkbookBytes(
      cadence: cadence,
      className: className,
      subject: subject,
      academicYear: school?.academicYear ?? '',
      termLabel: term.name,
      weekStarts: weeks,
    );
    final name = cadence == LessonPlanCadence.term
        ? 'lesson_plan_term_template.xlsx'
        : 'lesson_plan_weekly_template.xlsx';
    await WebFileUtils.downloadBytes(fileName: name, bytes: bytes);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          cadence == LessonPlanCadence.term
              ? 'Fill one row per week, then upload. The system reads the file.'
              : 'Fill this week, then upload. The system reads the file.',
        ),
      ),
    );
  }

  Future<void> _upload(BuildContext context) async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx', 'xls'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final bytes = result.files.single.bytes;
    if (bytes == null) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(tr('Could not read that file. Try again.'))),
      );
      return;
    }
    late final LessonPlanTemplateDraft draft;
    try {
      draft = LessonPlanTemplateService.parseBytes(bytes);
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not read the workbook ($e).')),
      );
      return;
    }
    if (draft.rows.isEmpty) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            draft.skipped.isEmpty
                ? 'Use the MaJo Bridge lesson-plan template so the system can read it.'
                : draft.skipped.first,
          ),
        ),
      );
      return;
    }
    if (!saveOnUpload) {
      await onDraft?.call(draft);
      return;
    }
    final cadence = draft.rows.length > 1
        ? LessonPlanCadence.term
        : LessonPlanCadence.weekly;
    final imported = await LessonPlanService.instance.importTemplateRows(
      draft.rows,
      cadence: cadence,
    );
    if (!context.mounted) return;
    onImported?.call(imported);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          imported.length == 1
              ? 'Read 1 weekly plan from the file.'
              : 'Read ${imported.length} weekly plans from the file.',
        ),
      ),
    );
  }
}
