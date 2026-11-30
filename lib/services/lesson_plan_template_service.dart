import 'dart:typed_data';

import 'package:excel_plus/excel_plus.dart';

import 'package:mayabela/models/lesson_plan_models.dart';

/// One week row read from the downloadable lesson-plan workbook.
class LessonPlanTemplateRow {
  const LessonPlanTemplateRow({
    required this.weekStart,
    required this.title,
    required this.className,
    required this.subject,
    this.weekNumber,
    this.academicYear = '',
    this.termLabel = '',
    this.objectives = '',
    this.successCriteria = '',
    this.keyVocabulary = '',
    this.priorKnowledge = '',
    this.starter = '',
    this.activities = '',
    this.plenary = '',
    this.differentiation = '',
    this.assessment = '',
    this.homeLearning = '',
    this.inclusionNotes = '',
    this.durationMinutes,
    this.periodLabel = '',
  });

  final DateTime weekStart;
  final int? weekNumber;
  final String academicYear;
  final String termLabel;
  final String className;
  final String subject;
  final String title;
  final String objectives;
  final String successCriteria;
  final String keyVocabulary;
  final String priorKnowledge;
  final String starter;
  final String activities;
  final String plenary;
  final String differentiation;
  final String assessment;
  final String homeLearning;
  final String inclusionNotes;
  final int? durationMinutes;
  final String periodLabel;
}

class LessonPlanTemplateDraft {
  const LessonPlanTemplateDraft({
    required this.rows,
    this.skipped = const [],
  });

  final List<LessonPlanTemplateRow> rows;
  final List<String> skipped;

  bool get isEmpty => rows.isEmpty;
}

/// Downloadable workbook teachers fill, then upload so the ERP can read the weeks.
abstract final class LessonPlanTemplateService {
  static const magic = 'MAJOBRIDGE_LESSON_PLAN_V1';
  static const weeklySheet = 'Weekly plans';
  static const readmeSheet = 'Read me';

  static const headers = [
    'week_start',
    'week_number',
    'academic_year',
    'term',
    'class',
    'subject',
    'title',
    'objectives',
    'success_criteria',
    'key_vocabulary',
    'prior_knowledge',
    'starter',
    'activities',
    'plenary',
    'differentiation',
    'assessment',
    'home_learning',
    'inclusion_notes',
    'duration_minutes',
    'period',
  ];

  static bool looksLikeTemplate(List<int> bytes) {
    try {
      return parseBytes(bytes).rows.isNotEmpty ||
          _decode(bytes).tables.values.any(_sheetHasHeaders);
    } catch (_) {
      return false;
    }
  }

  static LessonPlanTemplateDraft parseBytes(List<int> bytes) {
    final excel = _decode(bytes);
    final skipped = <String>[];
    final rows = <LessonPlanTemplateRow>[];
    for (final entry in excel.tables.entries) {
      final table = [
        for (final row in entry.value.rows)
          [for (final cell in row) _cellText(cell?.value)],
      ];
      if (!_sheetHasHeadersFromTable(table)) continue;
      final header = _headerIndex(table);
      if (header == null) continue;
      for (var r = header.dataStart; r < table.length; r++) {
        final row = table[r];
        if (_rowEmpty(row)) continue;
        final parsed = _rowFrom(
          row,
          header.map,
          loc: '${entry.key} row ${r + 1}',
          skipped: skipped,
        );
        if (parsed != null) rows.add(parsed);
      }
    }
    return LessonPlanTemplateDraft(rows: rows, skipped: skipped);
  }

  static List<int> buildWorkbookBytes({
    required LessonPlanCadence cadence,
    String className = '',
    String subject = '',
    String academicYear = '',
    String termLabel = '',
    List<DateTime> weekStarts = const [],
  }) {
    final excel = Excel.createExcel();
    final defaultName = excel.sheets.keys.first;
    excel.rename(defaultName, weeklySheet);
    _writeSheet(excel[readmeSheet], [
      [magic],
      [''],
      [
        cadence == LessonPlanCadence.term
            ? 'Year / term lesson plan — one row is one week. Fill every week, save, and upload. The system reads this file instead of typing each box.'
            : 'Weekly lesson plan — fill one row for this week, save, and upload. The system reads this file instead of typing each box.',
      ],
      [''],
      ['Rules'],
      ['1. Do not rename the header row on "$weeklySheet".'],
      ['2. week_start must be a Monday as YYYY-MM-DD (example: 2026-09-07).'],
      ['3. class and subject must match the class you teach.'],
      ['4. Fill title, objectives, and activities so the week counts as prepared.'],
      ['5. Empty rows are skipped.'],
    ]);
    final weeks = weekStarts.isEmpty
        ? [LessonPlan.mondayOf(DateTime.now())]
        : weekStarts.map(LessonPlan.mondayOf).toList();
    final body = <List<String>>[
      headers,
      for (var i = 0; i < weeks.length; i++)
        _sampleRow(
          weekStart: weeks[i],
          weekNumber: i + 1,
          academicYear: academicYear,
          termLabel: termLabel,
          className: className.isEmpty ? 'Grade 4A' : className,
          subject: subject.isEmpty ? 'Science' : subject,
        ),
    ];
    _writeSheet(excel[weeklySheet], body);
    return excel.encode() ?? Uint8List(0);
  }

  static List<String> _sampleRow({
    required DateTime weekStart,
    required int weekNumber,
    required String academicYear,
    required String termLabel,
    required String className,
    required String subject,
  }) {
    return [
      _isoDate(weekStart),
      '$weekNumber',
      academicYear,
      termLabel,
      className,
      subject,
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      '',
      '40',
      '',
    ];
  }

  static void _writeSheet(Sheet sheet, List<List<String>> rows) {
    for (var r = 0; r < rows.length; r++) {
      for (var c = 0; c < rows[r].length; c++) {
        sheet
            .cell(CellIndex.indexByColumnRow(columnIndex: c, rowIndex: r))
            .value = TextCellValue(rows[r][c]);
      }
    }
  }

  static Excel _decode(List<int> bytes) =>
      Excel.decodeBytes(bytes is Uint8List ? bytes : Uint8List.fromList(bytes));

  static bool _sheetHasHeaders(Sheet sheet) {
    final table = [
      for (final row in sheet.rows)
        [for (final cell in row) _cellText(cell?.value)],
    ];
    return _sheetHasHeadersFromTable(table);
  }

  static bool _sheetHasHeadersFromTable(List<List<String>> table) {
    return _headerIndex(table) != null;
  }

  static ({Map<String, int> map, int dataStart})? _headerIndex(
    List<List<String>> table,
  ) {
    for (var r = 0; r < table.length && r < 8; r++) {
      final map = <String, int>{};
      for (var c = 0; c < table[r].length; c++) {
        final key = _norm(table[r][c]);
        if (key.isEmpty) continue;
        map[key] = c;
      }
      final hasWeek = _col(map, const ['week_start', 'week start', 'monday']) !=
          null;
      final hasClass = _col(map, const ['class', 'class name']) != null;
      final hasSubject = _col(map, const ['subject']) != null;
      if (hasWeek && hasClass && hasSubject) {
        return (map: map, dataStart: r + 1);
      }
    }
    return null;
  }

  static LessonPlanTemplateRow? _rowFrom(
    List<String> row,
    Map<String, int> header, {
    required String loc,
    required List<String> skipped,
  }) {
    String at(List<String> aliases) {
      final i = _col(header, aliases);
      if (i == null || i >= row.length) return '';
      return row[i].trim();
    }

    final className = at(const ['class', 'class name']);
    final subject = at(const ['subject']);
    final weekRaw = at(const ['week_start', 'week start', 'monday']);
    final weekStart = _parseDate(weekRaw);
    if (className.isEmpty || subject.isEmpty || weekStart == null) {
      skipped.add('$loc: need class, subject, and week_start (YYYY-MM-DD).');
      return null;
    }
    final title = at(const ['title', 'topic', 'lesson title']);
    return LessonPlanTemplateRow(
      weekStart: LessonPlan.mondayOf(weekStart),
      weekNumber: int.tryParse(at(const ['week_number', 'week number', 'week'])),
      academicYear: at(const ['academic_year', 'academic year', 'year']),
      termLabel: at(const ['term', 'term_label']),
      className: className,
      subject: subject,
      title: title.isEmpty
          ? '$subject week ${_isoDate(LessonPlan.mondayOf(weekStart))}'
          : title,
      objectives: at(const ['objectives', 'learning objectives']),
      successCriteria: at(const ['success_criteria', 'success criteria']),
      keyVocabulary: at(const ['key_vocabulary', 'key vocabulary', 'vocabulary']),
      priorKnowledge: at(const ['prior_knowledge', 'prior knowledge']),
      starter: at(const ['starter', 'hook', 'starter / hook']),
      activities: at(const ['activities', 'main teaching', 'main']),
      plenary: at(const ['plenary']),
      differentiation: at(const ['differentiation']),
      assessment: at(const ['assessment']),
      homeLearning: at(const ['home_learning', 'home learning', 'homework']),
      inclusionNotes: at(const ['inclusion_notes', 'inclusion', 'sen']),
      durationMinutes: int.tryParse(at(const ['duration_minutes', 'duration'])),
      periodLabel: at(const ['period', 'period / block']),
    );
  }

  static int? _col(Map<String, int> header, List<String> aliases) {
    for (final alias in aliases) {
      final i = header[_norm(alias)];
      if (i != null) return i;
    }
    return null;
  }

  static String _norm(String raw) =>
      raw.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

  static bool _rowEmpty(List<String> row) =>
      row.every((cell) => cell.trim().isEmpty);

  static String _isoDate(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  static DateTime? _parseDate(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    final iso = DateTime.tryParse(text);
    if (iso != null) return DateTime(iso.year, iso.month, iso.day);
    final parts = text.split(RegExp(r'[./-]'));
    if (parts.length == 3) {
      final a = int.tryParse(parts[0]);
      final b = int.tryParse(parts[1]);
      final c = int.tryParse(parts[2]);
      if (a != null && b != null && c != null) {
        if (a > 31) return DateTime(a, b, c);
        if (c > 31) return DateTime(c, b, a);
      }
    }
    return null;
  }

  static String _cellText(Object? value) {
    if (value == null) return '';
    if (value is DateTimeCellValue) {
      return _isoDate(DateTime(value.year, value.month, value.day));
    }
    if (value is TextCellValue) return value.value.toString().trim();
    if (value is IntCellValue) return value.value.toString();
    if (value is DoubleCellValue) {
      if (value.value == value.value.roundToDouble()) {
        return value.value.round().toString();
      }
      return value.value.toString();
    }
    if (value is BoolCellValue) return value.value ? 'Yes' : 'No';
    if (value is FormulaCellValue) {
      return (value.cachedValue ?? value.formula).trim();
    }
    return value.toString().trim();
  }
}
