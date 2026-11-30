import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'package:mayabela/models/exam_models.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/exam_service.dart';
import 'package:mayabela/services/school_registry_service.dart';
import 'package:mayabela/utils/web_file_utils.dart';

/// Staff print of an approved paper. Does not include answers. Never for parents.
abstract final class ExamPaperPrintService {
  static String fileNameFor(ExamPaper paper) {
    final classToken = paper.className.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    final subjectToken = paper.subject.replaceAll(RegExp(r'[^A-Za-z0-9]+'), '_');
    return 'exam_${classToken}_${subjectToken}_${paper.id}.pdf';
  }

  static Future<Uint8List> buildPdf(ExamPaper paper) async {
    final schoolName = SchoolRegistryService.instance
            .lookup(paper.schoolId)
            ?.name
            .trim() ??
        'School';
    final questions = ExamService.instance.questionsOnPaper(paper);
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        header: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              schoolName,
              style: pw.TextStyle(
                fontSize: 11,
                color: PdfColors.grey700,
              ),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              paper.title,
              style: pw.TextStyle(
                fontSize: 16,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            pw.Text(
              [
                paper.className,
                paper.subject,
                if (ExamService.instance.coverageFor(paper).isNotEmpty)
                  ExamService.instance.coverageFor(paper),
              ].join('  ·  '),
              style: const pw.TextStyle(fontSize: 11),
            ),
            pw.SizedBox(height: 8),
            pw.Divider(),
          ],
        ),
        build: (context) {
          if (questions.isEmpty) {
            return [
              pw.Text(
                paper.attachmentPaths.isEmpty
                    ? 'No questions on this paper.'
                    : 'This paper is a file attachment. Print the attached file.',
              ),
            ];
          }
          return [
            for (var i = 0; i < questions.length; i++)
              pw.Padding(
                padding: const pw.EdgeInsets.only(bottom: 14),
                child: _questionBlock(i + 1, questions[i]),
              ),
          ];
        },
        footer: (context) => pw.Text(
          'Staff copy - not for parents  ·  ${paper.id}  ·  '
          'Page ${context.pageNumber} of ${context.pagesCount}',
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600),
        ),
      ),
    );
    return doc.save();
  }

  static pw.Widget _questionBlock(int number, ExamQuestion question) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.Text(
          '$number. ${question.displayPrompt}  (${question.points.toStringAsFixed(0)} pts)',
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12),
        ),
        if (question.isMcq)
          for (final choice in question.choices)
            pw.Padding(
              padding: const pw.EdgeInsets.only(left: 12, top: 4),
              child: pw.Text('${choice.id}. ${choice.text}'),
            )
        else
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 8),
            child: pw.Container(
              height: question.type == ExamQuestionType.essay ? 72 : 36,
              decoration: pw.BoxDecoration(
                border: pw.Border.all(color: PdfColors.grey400),
              ),
            ),
          ),
      ],
    );
  }

  static Future<void> download(ExamPaper paper) async {
    if (AuthService.currentUser?.roleKey == AuthService.roleParent) {
      throw StateError('Parents cannot print exam papers.');
    }
    final bytes = await buildPdf(paper);
    await WebFileUtils.downloadBytes(
      fileName: fileNameFor(paper),
      bytes: bytes,
    );
  }
}
