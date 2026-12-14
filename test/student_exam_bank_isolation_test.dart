import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mayabela/models/exam_models.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/exam_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final now = DateTime.utc(2026, 12, 14, 12);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AuthService.currentUser = null;
    ExamService.resetForTests();
  });

  tearDown(() {
    AuthService.currentUser = null;
    ExamService.resetForTests();
  });

  ExamQuestion vaultQuestion() => ExamQuestion(
        id: 'Q-VAULT',
        schoolId: 'MAYU-INTL',
        subject: 'Math',
        prompt: '2 + 2?',
        type: ExamQuestionType.mcq,
        points: 5,
        choices: const [
          ExamChoice(id: 'A', text: '3'),
          ExamChoice(id: 'B', text: '4'),
        ],
        correctChoiceId: 'B',
        vaultAccess: ExamVaultAccess.vault,
        createdAt: now,
        updatedAt: now,
      );

  test('sitting snapshot omits the correct answer', () {
    final sitting = vaultQuestion().withoutAnswerKey();
    expect(sitting.correctChoiceId, isNull);
    expect(sitting.toSittingMap().containsKey('correctChoiceId'), isFalse);
    expect(sitting.prompt, '2 + 2?');
    expect(sitting.choices.map((c) => c.id), ['A', 'B']);
  });

  test('a student apply does not keep the vaulted question bank', () {
    AuthService.currentUser = RegisteredUser(
      username: 'teacher.sci',
      password: 'x',
      roleKey: AuthService.roleTeacher,
      schoolId: 'MAYU-INTL',
    );
    ExamService.instance.applyPersistedData(questions: [vaultQuestion()]);
    expect(ExamService.instance.questions.map((q) => q.id), contains('Q-VAULT'));
    expect(
      ExamService.instance.questionById('Q-VAULT')?.correctChoiceId,
      'B',
    );

    AuthService.currentUser = RegisteredUser(
      username: 'student.sara',
      password: 'x',
      roleKey: AuthService.roleStudent,
      schoolId: 'MAYU-INTL',
      linkedStudentId: 'STU-EX1',
    );
    ExamService.instance.applyPersistedData(
      questions: [vaultQuestion()],
      merge: true,
    );
    expect(ExamService.instance.questions, isEmpty);
  });

  test('student sits from paper snapshot without the answer key', () {
    final paper = ExamPaper(
      id: 'EX-PUB',
      schoolId: 'MAYU-INTL',
      title: 'Term quiz',
      className: 'Grade 4A',
      subject: 'Math',
      questionIds: const ['Q-VAULT'],
      status: ExamPaperStatus.published,
      sittingQuestions: [vaultQuestion().withoutAnswerKey()],
      createdAt: now,
      updatedAt: now,
    );

    AuthService.currentUser = RegisteredUser(
      username: 'student.sara',
      password: 'x',
      roleKey: AuthService.roleStudent,
      schoolId: 'MAYU-INTL',
      linkedStudentId: 'STU-EX1',
    );
    ExamService.instance.applyPersistedData(
      questions: [vaultQuestion()],
      papers: [paper],
    );

    expect(ExamService.instance.questions, isEmpty);
    final sitting = ExamService.instance.questionsOnPaper(paper);
    expect(sitting, hasLength(1));
    expect(sitting.single.prompt, '2 + 2?');
    expect(sitting.single.correctChoiceId, isNull);
    expect(paper.toMap()['sittingQuestions'], isA<List>());
    expect(
      (paper.toMap()['sittingQuestions'] as List).single,
      isNot(contains('correctChoiceId')),
    );
  });
}
