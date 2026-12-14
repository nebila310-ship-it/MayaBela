import 'package:flutter/foundation.dart';

import 'package:mayabela/models/announcement.dart';
import 'package:mayabela/models/app_notification.dart';
import 'package:mayabela/models/exam_models.dart';
import 'package:mayabela/models/markbook.dart';
import 'package:mayabela/services/auth_service.dart';
import 'package:mayabela/services/curriculum_service.dart';
import 'package:mayabela/services/markbook_service.dart';
import 'package:mayabela/services/notification_service.dart';
import 'package:mayabela/services/persistence/exam_persistence_service.dart';
import 'package:mayabela/services/rbac/module_access.dart';
import 'package:mayabela/services/rbac/school_role_catalog_service.dart';
import 'package:mayabela/services/school_data_service.dart';
import 'package:mayabela/services/student_registry_service.dart';
import 'package:mayabela/services/teacher_access_service.dart';
import 'package:mayabela/utils/short_registry_id.dart';

/// Question bank, exam papers, attempts, and markbook push.
class ExamService extends ChangeNotifier {
  ExamService._();
  static final instance = ExamService._();

  final List<ExamQuestion> _questions = [];
  final List<ExamPaper> _papers = [];
  final List<ExamAttempt> _attempts = [];
  bool _loaded = false;

  List<ExamQuestion> get questions => List.unmodifiable(_questions);
  List<ExamPaper> get papers => List.unmodifiable(_papers);
  List<ExamAttempt> get attempts => List.unmodifiable(_attempts);

  @visibleForTesting
  static void resetForTests() {
    instance._questions.clear();
    instance._papers.clear();
    instance._attempts.clear();
    instance._loaded = true;
  }

  Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    await ExamPersistenceService.instance.loadIntoService();
  }

  String get _schoolId =>
      (AuthService.activeSchoolId ?? AuthService.currentUser?.schoolId ?? '')
          .trim()
          .toUpperCase();

  String get currentActor =>
      (AuthService.currentUser?.username ?? '').trim();

  bool ownedByCurrentUser(String? createdBy) {
    final actor = currentActor.toLowerCase();
    if (actor.isEmpty || createdBy == null || createdBy.trim().isEmpty) {
      return false;
    }
    return createdBy.trim().toLowerCase() == actor;
  }

  /// Academic office (owner / VP / section director) sees every school item.
  bool get isExamOffice {
    final user = AuthService.currentUser;
    if (user == null) return false;
    if (user.roleKey == AuthService.roleAdmin) return true;
    return ModuleAccess.canManage('examinations');
  }

  bool get _canUseTeacherVault {
    final user = AuthService.currentUser;
    if (user == null) return false;
    if (user.roleKey == AuthService.roleAdmin) return true;
    if (AuthService.isClassroomTeacher) return true;
    return ModuleAccess.canView('exam_bank') ||
        ModuleAccess.canManage('examinations');
  }

  bool canViewQuestion(ExamQuestion question, [String? schoolId]) {
    final sid = (schoolId ?? _schoolId).toUpperCase();
    if (sid.isNotEmpty && question.schoolId != sid) return false;
    if (isExamOffice) return true;
    if (ownedByCurrentUser(question.createdBy)) return true;
    return question.inSchoolVault && _canUseTeacherVault;
  }

  bool canEditQuestion(ExamQuestion question) =>
      isExamOffice || ownedByCurrentUser(question.createdBy);

  bool canViewPaper(ExamPaper paper, [String? schoolId]) {
    final sid = (schoolId ?? _schoolId).toUpperCase();
    if (sid.isNotEmpty && paper.schoolId != sid) return false;
    if (_isPublicReader) return false;
    if (isExamOffice) return true;
    if (ownedByCurrentUser(paper.createdBy)) return true;
    if (paper.inSchoolVault && _canUseTeacherVault) return true;
    if (paper.isInApprovalQueue || paper.isApproved) {
      return SchoolRoleCatalogService.instance.currentUserOnExamPaperWorkflow(
        schoolId: paper.schoolId,
      );
    }
    return false;
  }

  bool get _isPublicReader {
    final role = AuthService.currentUser?.roleKey;
    return role == AuthService.roleStudent || role == AuthService.roleParent;
  }

  bool canEditPaper(ExamPaper paper) =>
      isExamOffice || ownedByCurrentUser(paper.createdBy);

  List<ExamQuestion> questionsForTeacher([String? username, String? schoolId]) {
    final actor = (username ?? currentActor).trim().toLowerCase();
    if (actor.isEmpty) return const [];
    return questionsForSchool(schoolId)
        .where((q) => (q.createdBy ?? '').trim().toLowerCase() == actor)
        .toList();
  }

  List<ExamPaper> papersForTeacher([String? username, String? schoolId]) {
    final actor = (username ?? currentActor).trim().toLowerCase();
    if (actor.isEmpty) return const [];
    return papersForSchool(schoolId)
        .where((p) => (p.createdBy ?? '').trim().toLowerCase() == actor)
        .toList();
  }

  List<ExamQuestion> vaultQuestions([String? schoolId]) => questionsForSchool(
        schoolId,
      ).where((q) => q.inSchoolVault).toList();

  List<ExamPaper> vaultPapers([String? schoolId]) =>
      papersForSchool(schoolId).where((p) => p.inSchoolVault).toList();

  List<ExamQuestion> questionsVisibleToCurrentUser([String? schoolId]) =>
      questionsForSchool(schoolId).where(canViewQuestion).toList();

  List<String> bankCategories({
    String? schoolId,
    bool mineOnly = false,
    bool vaultOnly = false,
  }) {
    final names = <String>{...ExamBankCategories.suggested};
    final questions = vaultOnly
        ? vaultQuestions(schoolId)
        : mineOnly
            ? questionsForTeacher(null, schoolId)
            : questionsForSchool(schoolId);
    final papers = vaultOnly
        ? vaultPapers(schoolId)
        : mineOnly
            ? papersForTeacher(null, schoolId)
            : papersForSchool(schoolId);
    for (final question in questions) {
      if (question.category.trim().isNotEmpty) {
        names.add(question.category.trim());
      }
    }
    for (final paper in papers) {
      if (paper.category.trim().isNotEmpty) names.add(paper.category.trim());
    }
    return names.toList()..sort();
  }

  List<ExamQuestion> questionsForSchool([String? schoolId]) {
    final sid = (schoolId ?? _schoolId).toUpperCase();
    if (sid.isEmpty) return questions;
    return _questions.where((q) => q.schoolId == sid).toList();
  }

  List<ExamPaper> papersForSchool([String? schoolId]) {
    final sid = (schoolId ?? _schoolId).toUpperCase();
    if (sid.isEmpty) return papers;
    return _papers.where((p) => p.schoolId == sid).toList();
  }

  List<ExamPaper> papersForKind(ExamKind kind, [String? schoolId]) =>
      papersForSchool(schoolId).where((p) => p.kind == kind).toList();

  List<ExamPaper> historicalPapersForSchool([String? schoolId]) {
    final now = DateTime.now();
    return papersForSchool(schoolId)
        .where((p) => p.isHistoricalAt(now))
        .toList();
  }

  List<ExamPaper> openPapersForClass(String className, {String? schoolId}) {
    if (AuthService.currentUser?.roleKey == AuthService.roleParent) {
      return const [];
    }
    final now = DateTime.now();
    return papersForSchool(schoolId)
        .where(
          (p) =>
              StudentRegistryService.classNamesMatch(p.className, className) &&
              p.isOnlineSit &&
              p.isOpenAt(now),
        )
        .toList();
  }

  ExamQuestion? questionById(String id) {
    for (final q in _questions) {
      if (q.id == id) return q;
    }
    return null;
  }

  ExamPaper? paperById(String id) {
    for (final p in _papers) {
      if (p.id == id) return p;
    }
    return null;
  }

  ExamAttempt? attemptById(String id) {
    for (final a in _attempts) {
      if (a.id == id) return a;
    }
    return null;
  }

  ExamAttempt? attemptFor({
    required String paperId,
    required String studentName,
  }) {
    for (final a in _attempts) {
      if (a.paperId == paperId && a.studentName == studentName) return a;
    }
    return null;
  }

  List<ExamAttempt> attemptsForPaper(String paperId) =>
      _attempts.where((a) => a.paperId == paperId).toList();

  List<ExamAttempt> scoringQueue([String? schoolId]) {
    final sid = (schoolId ?? _schoolId).toUpperCase();
    return _attempts
        .where(
          (a) =>
              a.needsManualScore &&
              (sid.isEmpty || a.schoolId == sid),
        )
        .toList();
  }

  List<ExamAttempt> scoringQueueForCurrentUser([String? schoolId]) {
    final queue = scoringQueue(schoolId);
    if (isExamOffice) return queue;
    return queue.where((attempt) {
      final paper = paperById(attempt.paperId);
      if (paper != null && canEditPaper(paper)) return true;
      final className =
          attempt.className.trim().isEmpty ? paper?.className : attempt.className;
      if (className == null || className.trim().isEmpty) return false;
      return TeacherAccessService.instance.assignmentFor(className) != null;
    }).toList();
  }

  int unscoredCount([String? schoolId]) =>
      scoringQueueForCurrentUser(schoolId).length;

  List<ExamQuestion> questionsOnPaper(ExamPaper paper) {
    final student =
        AuthService.currentUser?.roleKey == AuthService.roleStudent;
    if (student) {
      if (paper.sittingQuestions.isNotEmpty) {
        return [for (final q in paper.sittingQuestions) q.withoutAnswerKey()];
      }
      return const [];
    }
    final fromBank = [
      for (final id in paper.questionIds)
        if (questionById(id) != null) questionById(id)!,
    ];
    if (fromBank.isNotEmpty) return fromBank;
    return List.of(paper.sittingQuestions);
  }

  void _refreshSittingQuestions(ExamPaper paper) {
    paper.sittingQuestions = [
      for (final id in paper.questionIds)
        if (questionById(id) != null) questionById(id)!.withoutAnswerKey(),
    ];
  }

  /// Unit or section this paper covers: typed label, else the linked unit title.
  String coverageFor(ExamPaper paper) {
    final typed = paper.coverageLabel.trim();
    if (typed.isNotEmpty) return typed;
    final unitId = (paper.curriculumUnitId ?? '').trim();
    if (unitId.isEmpty) return '';
    return CurriculumService.instance.unitById(unitId)?.title.trim() ?? '';
  }

  Future<ExamQuestion> createQuestion({
    required String subject,
    required String prompt,
    required ExamQuestionType type,
    double points = 1,
    List<ExamChoice> choices = const [],
    String? correctChoiceId,
    String? gradeLevel,
    List<String> attachmentPaths = const [],
    String? schoolId,
    String category = '',
    ExamVaultAccess vaultAccess = ExamVaultAccess.private,
  }) async {
    final created = await createManyQuestions([
      ExamQuestionWrite(
        subject: subject,
        prompt: prompt,
        type: type,
        points: points,
        choices: choices,
        correctChoiceId: correctChoiceId,
        gradeLevel: gradeLevel,
        attachmentPaths: attachmentPaths,
        schoolId: schoolId,
        category: category,
        vaultAccess: vaultAccess,
      ),
    ]);
    return created.first;
  }

  /// Saves many questions in one persist so teachers are not stuck
  /// save-then-new-question for a whole paper.
  Future<List<ExamQuestion>> createManyQuestions(
    List<ExamQuestionWrite> writes,
  ) async {
    if (writes.isEmpty) return const [];
    final now = DateTime.now();
    final created = <ExamQuestion>[];
    for (final write in writes) {
      final question = ExamQuestion(
        id: _allocateId(
          'Q',
          [..._questions.map((q) => q.id), ...created.map((q) => q.id)],
        ),
        schoolId: (write.schoolId ?? _schoolId).toUpperCase(),
        subject: write.subject.trim(),
        prompt: ExamQuestion.promptFromInput(write.prompt, write.attachmentPaths),
        type: write.type,
        points: write.points,
        choices: List.of(write.choices),
        correctChoiceId: write.correctChoiceId,
        gradeLevel: write.gradeLevel,
        attachmentPaths: List.of(write.attachmentPaths),
        category: write.category.trim(),
        vaultAccess: write.vaultAccess,
        createdBy: AuthService.currentUser?.username,
        createdAt: now,
        updatedAt: now,
      );
      _questions.add(question);
      created.add(question);
    }
    await _persist();
    return created;
  }

  Future<ExamQuestion?> updateQuestion(
    String id, {
    String? subject,
    String? prompt,
    double? points,
    List<ExamChoice>? choices,
    String? correctChoiceId,
    List<String>? attachmentPaths,
    String? category,
    ExamVaultAccess? vaultAccess,
  }) async {
    final question = questionById(id);
    if (question == null) return null;
    if (subject != null) question.subject = subject.trim();
    if (prompt != null) question.prompt = prompt.trim();
    if (points != null) question.points = points;
    if (choices != null) question.choices = choices;
    if (correctChoiceId != null) question.correctChoiceId = correctChoiceId;
    if (attachmentPaths != null) {
      question.attachmentPaths = List.of(attachmentPaths);
    }
    if (category != null) question.category = category.trim();
    if (vaultAccess != null) question.vaultAccess = vaultAccess;
    question.updatedAt = DateTime.now();
    await _persist();
    return question;
  }

  Future<ExamPaper> createPaper({
    required String title,
    required String className,
    required String subject,
    List<String> questionIds = const [],
    String markbookCategoryId = 'final',
    DateTime? startAt,
    DateTime? endAt,
    List<String> attachmentPaths = const [],
    ExamKind kind = ExamKind.school,
    ExamSittingMode sittingMode = ExamSittingMode.online,
    String? schoolId,
    String category = '',
    ExamVaultAccess vaultAccess = ExamVaultAccess.private,
    String? curriculumUnitId,
    String coverageLabel = '',
  }) async {
    final now = DateTime.now();
    final paper = ExamPaper(
      id: _allocateId('EX', _papers.map((p) => p.id)),
      schoolId: (schoolId ?? _schoolId).toUpperCase(),
      title: title.trim(),
      className: className.trim(),
      subject: subject.trim(),
      questionIds: List.of(questionIds),
      markbookCategoryId: markbookCategoryId,
      startAt: startAt,
      endAt: endAt,
      attachmentPaths: List.of(attachmentPaths),
      kind: kind,
      sittingMode: sittingMode,
      category: category.trim(),
      vaultAccess: vaultAccess,
      createdBy: AuthService.currentUser?.username,
      createdAt: now,
      updatedAt: now,
      curriculumUnitId: (curriculumUnitId ?? '').trim().isEmpty
          ? null
          : curriculumUnitId!.trim(),
      coverageLabel: coverageLabel.trim(),
    );
    _refreshSittingQuestions(paper);
    _papers.add(paper);
    await _persist();
    await CurriculumService.instance.syncExamPaperUnit(
      paperId: paper.id,
      nextUnitId: paper.curriculumUnitId,
    );
    return paper;
  }

  Future<ExamPaper?> updatePaper(
    String id, {
    String? title,
    List<String>? questionIds,
    String? markbookCategoryId,
    DateTime? startAt,
    DateTime? endAt,
    bool clearWindow = false,
    List<String>? attachmentPaths,
    ExamKind? kind,
    ExamSittingMode? sittingMode,
    String? category,
    ExamVaultAccess? vaultAccess,
    String? curriculumUnitId,
    bool clearCurriculumUnit = false,
    String? coverageLabel,
  }) async {
    final paper = paperById(id);
    if (paper == null) return null;
    if (title != null) paper.title = title.trim();
    if (questionIds != null) {
      paper.questionIds = List.of(questionIds);
      _refreshSittingQuestions(paper);
    }
    if (markbookCategoryId != null) {
      paper.markbookCategoryId = markbookCategoryId;
    }
    if (clearWindow) {
      paper.startAt = null;
      paper.endAt = null;
    } else {
      if (startAt != null) paper.startAt = startAt;
      if (endAt != null) paper.endAt = endAt;
    }
    if (attachmentPaths != null) {
      paper.attachmentPaths = List.of(attachmentPaths);
    }
    if (kind != null) paper.kind = kind;
    if (sittingMode != null) paper.sittingMode = sittingMode;
    if (category != null) paper.category = category.trim();
    if (vaultAccess != null) paper.vaultAccess = vaultAccess;
    if (coverageLabel != null) paper.coverageLabel = coverageLabel.trim();
    final previousUnitId = paper.curriculumUnitId;
    if (clearCurriculumUnit) {
      paper.curriculumUnitId = null;
    } else if (curriculumUnitId != null) {
      final next = curriculumUnitId.trim();
      paper.curriculumUnitId = next.isEmpty ? null : next;
    }
    paper.updatedAt = DateTime.now();
    await _persist();
    await CurriculumService.instance.syncExamPaperUnit(
      paperId: paper.id,
      previousUnitId: previousUnitId,
      nextUnitId: paper.curriculumUnitId,
    );
    return paper;
  }

  Future<ExamPaper?> setPaperStatus(String id, ExamPaperStatus status) async {
    final paper = paperById(id);
    if (paper == null) return null;
    if (status == ExamPaperStatus.published && !paper.isApproved) {
      throw StateError(
        'Approve this draft exam before publishing it for a sitting. '
        'Parents never see the paper.',
      );
    }
    paper.status = status;
    paper.updatedAt = DateTime.now();
    _refreshSittingQuestions(paper);
    await _persist();
    return paper;
  }

  /// Queue a prepared paper for the selected reviewer. Parents never see it.
  Future<ExamPaper?> submitPaperForReview(String id) async {
    final paper = paperById(id);
    if (paper == null) return null;
    if (!canEditPaper(paper)) {
      throw StateError('not_author');
    }
    if (!paper.hasContent) {
      throw StateError('empty_paper');
    }
    paper.status = ExamPaperStatus.draft;
    paper.reviewStatus = ExamPaperReviewStatus.pending;
    paper.updatedAt = DateTime.now();
    await _persist();
    _notifyExamSubmitted(paper);
    return paper;
  }

  Future<ExamPaper?> withdrawPaperFromReview(String id) async {
    final paper = paperById(id);
    if (paper == null) return null;
    if (!canEditPaper(paper)) {
      throw StateError('not_author');
    }
    paper.status = ExamPaperStatus.draft;
    if (paper.reviewStatus != ExamPaperReviewStatus.approved) {
      paper.reviewStatus = ExamPaperReviewStatus.none;
    }
    paper.updatedAt = DateTime.now();
    await _persist();
    return paper;
  }

  Future<ExamPaperReview> reviewPaper({
    required String paperId,
    required ExamPaperReviewDecision decision,
    String notes = '',
  }) async {
    final paper = paperById(paperId);
    if (paper == null) {
      throw StateError('not_found');
    }
    final catalog = SchoolRoleCatalogService.instance;
    _assertExamDecisionAllowed(paper, decision, catalog);
    final user = AuthService.currentUser;
    final review = ExamPaperReview(
      id: _allocateId('XR', paper.reviews.map((r) => r.id)),
      schoolId: paper.schoolId,
      paperId: paper.id,
      decision: decision,
      reviewerUsername: user?.username ?? '',
      reviewerRole: user?.staffRoles.isNotEmpty == true
          ? user!.staffRoles.first
          : user?.roleKey,
      notes: notes.trim(),
      createdAt: DateTime.now(),
    );
    paper.reviews = [...paper.reviews, review];
    paper.reviewStatus = switch (decision) {
      ExamPaperReviewDecision.reviewed => ExamPaperReviewStatus.reviewed,
      ExamPaperReviewDecision.approved => ExamPaperReviewStatus.approved,
      ExamPaperReviewDecision.changesRequested =>
        ExamPaperReviewStatus.changesRequested,
    };
    paper.status = ExamPaperStatus.draft;
    paper.updatedAt = DateTime.now();
    await _persist();
    _notifyTeacherOfExamReview(paper, review);
    if (decision == ExamPaperReviewDecision.reviewed) {
      _notifyExamApprover(paper);
    }
    return review;
  }

  void _assertExamDecisionAllowed(
    ExamPaper paper,
    ExamPaperReviewDecision decision,
    SchoolRoleCatalogService catalog,
  ) {
    switch (decision) {
      case ExamPaperReviewDecision.reviewed:
        if (!paper.isAwaitingReview) {
          throw StateError('not_pending');
        }
        if (!catalog.currentUserCanReviewExamPapers(schoolId: paper.schoolId)) {
          throw StateError('not_reviewer');
        }
      case ExamPaperReviewDecision.approved:
        if (!catalog.currentUserCanApproveExamPapers(schoolId: paper.schoolId)) {
          throw StateError('not_approver');
        }
        if (paper.isAwaitingApproval) return;
        if (!paper.isAwaitingReview) {
          throw StateError('not_awaiting_approval');
        }
        final owner = AuthService.currentUser?.roleKey == AuthService.roleAdmin;
        final sameRole = catalog.examPaperReviewerRoleKey(
              schoolId: paper.schoolId,
            ) ==
            catalog.examPaperApproverRoleKey(schoolId: paper.schoolId);
        if (!owner && !sameRole) {
          throw StateError('needs_review_first');
        }
      case ExamPaperReviewDecision.changesRequested:
        if (paper.isAwaitingReview) {
          if (!catalog.currentUserCanReviewExamPapers(
            schoolId: paper.schoolId,
          )) {
            throw StateError('not_reviewer');
          }
          return;
        }
        if (paper.isAwaitingApproval) {
          if (!catalog.currentUserCanApproveExamPapers(
            schoolId: paper.schoolId,
          )) {
            throw StateError('not_approver');
          }
          return;
        }
        throw StateError('not_in_queue');
    }
  }

  int awaitingExamReviewCount([String? schoolId]) => papersForSchool(schoolId)
      .where((p) => p.isAwaitingReview)
      .length;

  int awaitingExamApprovalCount([String? schoolId]) => papersForSchool(schoolId)
      .where((p) => p.isAwaitingApproval)
      .length;

  int pendingExamReviewCount([String? schoolId]) =>
      awaitingExamReviewCount(schoolId) + awaitingExamApprovalCount(schoolId);

  List<ExamPaper> papersVisibleToCurrentUser([String? schoolId]) =>
      papersForSchool(schoolId).where(canViewPaper).toList();

  List<ExamPaperDraftGroup> draftGroups([String? schoolId]) {
    final papers = papersVisibleToCurrentUser(schoolId)
        .where((p) => p.status != ExamPaperStatus.closed)
        .toList()
      ..sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    final buckets = <String, List<ExamPaper>>{};
    for (final paper in papers) {
      final key = '${paper.className}\u0001${paper.subject}';
      buckets.putIfAbsent(key, () => []).add(paper);
    }
    final groups = [
      for (final entry in buckets.entries)
        ExamPaperDraftGroup(
          className: entry.value.first.className,
          subject: entry.value.first.subject,
          papers: entry.value,
        ),
    ];
    groups.sort((a, b) {
      final byClass = a.className.compareTo(b.className);
      if (byClass != 0) return byClass;
      return a.subject.compareTo(b.subject);
    });
    return groups;
  }

  List<ExamPaperReview> reviewsForSchool([String? schoolId]) {
    final out = <ExamPaperReview>[];
    for (final paper in papersForSchool(schoolId)) {
      out.addAll(paper.reviews);
    }
    out.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return out;
  }

  void _notifyExamSubmitted(ExamPaper paper) {
    final fromRole =
        AuthService.currentUser?.roleKey ?? AuthService.roleTeacher;
    final fullName = AuthService.currentUser?.fullName?.trim() ?? '';
    final fromName = fullName.isNotEmpty
        ? fullName
        : AuthService.displayNameForRole(fromRole);
    final reviewer =
        SchoolRoleCatalogService.instance.examPaperReviewerRoleKey(
      schoolId: paper.schoolId,
    );
    NotificationService.instance.push(
      title: 'Draft exam ready for review',
      body: '${paper.title} for ${paper.className} · ${paper.subject} '
          'is waiting for review. Parents do not see it.',
      type: NotificationType.general,
      fromRole: fromRole,
      fromName: fromName,
      recipientRole: AuthService.roleTeacher,
      recipientStaffRole: reviewer,
      targetClassName: paper.className,
      showOnMessagesBadge: false,
    );
  }

  void _notifyTeacherOfExamReview(ExamPaper paper, ExamPaperReview review) {
    final teacher = (paper.createdBy ?? '').trim();
    if (teacher.isEmpty) return;
    final title = switch (review.decision) {
      ExamPaperReviewDecision.approved => 'Draft exam approved',
      ExamPaperReviewDecision.reviewed =>
        'Draft exam reviewed — waiting for approval',
      ExamPaperReviewDecision.changesRequested => 'Draft exam needs changes',
    };
    final body = switch (review.decision) {
      ExamPaperReviewDecision.approved =>
        '${paper.title} is approved and ready for print. Parents do not see it.',
      ExamPaperReviewDecision.reviewed =>
        '${paper.title} was reviewed and is waiting for approval.',
      ExamPaperReviewDecision.changesRequested =>
        '${paper.title} needs changes'
            '${review.notes.isEmpty ? '.' : ': ${review.notes}'}',
    };
    NotificationService.instance.push(
      title: title,
      body: body,
      type: NotificationType.general,
      fromRole: AuthService.roleAdmin,
      fromName: AuthService.currentUser?.fullName ?? 'Academic leadership',
      recipientRole: AuthService.roleTeacher,
      recipientUsername: teacher,
      targetClassName: paper.className,
      showOnMessagesBadge: false,
    );
  }

  void _notifyExamApprover(ExamPaper paper) {
    final approver =
        SchoolRoleCatalogService.instance.examPaperApproverRoleKey(
      schoolId: paper.schoolId,
    );
    NotificationService.instance.push(
      title: 'Draft exam ready for approval',
      body: '${paper.title} for ${paper.className} · ${paper.subject} '
          'was reviewed and is waiting for approval. Parents do not see it.',
      type: NotificationType.general,
      fromRole: AuthService.currentUser?.roleKey ?? AuthService.roleAdmin,
      fromName: AuthService.currentUser?.fullName ?? 'Academic leadership',
      recipientRole: AuthService.roleTeacher,
      recipientStaffRole: approver,
      targetClassName: paper.className,
      showOnMessagesBadge: false,
    );
  }

  /// Copies questions, kind, sitting, and files into a new draft. Not a new product.
  Future<ExamPaper> duplicatePaper(String id, {String? title}) async {
    final paper = paperById(id);
    if (paper == null) {
      throw StateError('Exam paper not found.');
    }
    final label = (title ?? '').trim();
    return createPaper(
      title: label.isEmpty ? '${paper.title} (template)' : label,
      className: paper.className,
      subject: paper.subject,
      questionIds: List.of(paper.questionIds),
      markbookCategoryId: paper.markbookCategoryId,
      attachmentPaths: List.of(paper.attachmentPaths),
      kind: paper.kind,
      sittingMode: paper.sittingMode,
      schoolId: paper.schoolId,
      category: paper.category,
      vaultAccess: ExamVaultAccess.private,
      curriculumUnitId: paper.curriculumUnitId,
      coverageLabel: paper.coverageLabel,
    );
  }

  /// Copies a vault (or own) question onto the signed-in teacher's list.
  Future<ExamQuestion> copyQuestionToMyBank(String id) async {
    final question = questionById(id);
    if (question == null || !canViewQuestion(question)) {
      throw StateError('Exam question not found.');
    }
    return createQuestion(
      subject: question.subject,
      prompt: question.prompt,
      type: question.type,
      points: question.points,
      choices: List.of(question.choices),
      correctChoiceId: question.correctChoiceId,
      gradeLevel: question.gradeLevel,
      attachmentPaths: List.of(question.attachmentPaths),
      schoolId: question.schoolId,
      category: question.category,
      vaultAccess: ExamVaultAccess.private,
    );
  }

  /// Copies a vault paper and its questions onto the signed-in teacher's list.
  Future<ExamPaper> copyPaperToMyBank(String id) async {
    final paper = paperById(id);
    if (paper == null || !canViewPaper(paper)) {
      throw StateError('Exam paper not found.');
    }
    final questionIds = <String>[];
    for (final questionId in paper.questionIds) {
      final question = questionById(questionId);
      if (question == null || !canViewQuestion(question)) continue;
      if (ownedByCurrentUser(question.createdBy)) {
        questionIds.add(question.id);
        continue;
      }
      final copy = await copyQuestionToMyBank(question.id);
      questionIds.add(copy.id);
    }
    return createPaper(
      title: '${paper.title} (my copy)',
      className: paper.className,
      subject: paper.subject,
      questionIds: questionIds,
      markbookCategoryId: paper.markbookCategoryId,
      attachmentPaths: List.of(paper.attachmentPaths),
      kind: paper.kind,
      sittingMode: paper.sittingMode,
      schoolId: paper.schoolId,
      category: paper.category,
      vaultAccess: ExamVaultAccess.private,
      curriculumUnitId: paper.curriculumUnitId,
      coverageLabel: paper.coverageLabel,
    );
  }

  Future<ExamAttempt> startAttempt({
    required String paperId,
    required String studentName,
    String? studentId,
    String? className,
    String? schoolId,
  }) async {
    final existing = attemptFor(paperId: paperId, studentName: studentName);
    if (existing != null) return existing;
    final paper = paperById(paperId);
    if (paper == null) {
      throw StateError('Exam paper not found.');
    }
    if (!paper.isOnlineSit) {
      throw StateError(
        'This paper is offline / lockdown. Staff print or attach files; '
        'students do not sit it in the portal.',
      );
    }
    if (paper.status == ExamPaperStatus.closed) {
      throw StateError('This paper is closed.');
    }
    if (!paper.isOpenAt(DateTime.now())) {
      throw StateError(
        'This paper is not open. Publish it and check the sitting window.',
      );
    }
    final now = DateTime.now();
    final questions = questionsOnPaper(paper);
    final attempt = ExamAttempt(
      id: _allocateId('AT', _attempts.map((a) => a.id)),
      paperId: paperId,
      schoolId: (schoolId ?? paper.schoolId).toUpperCase(),
      studentName: studentName.trim(),
      className: (className ?? paper.className).trim(),
      studentId: studentId ??
          StudentRegistryService.instance.lookupByName(studentName)?.studentId,
      answers: [
        for (final q in questions) ExamAnswer(questionId: q.id),
      ],
      maxPoints: questions.fold(0, (sum, q) => sum + q.points),
      startedAt: now,
      updatedAt: now,
    );
    _attempts.add(attempt);
    await _persist();
    return attempt;
  }

  /// Staff enter a percent for an offline / national paper — no portal sit.
  Future<ExamAttempt> recordStaffOfflineResult({
    required String paperId,
    required String studentName,
    required double percent,
    String? studentId,
    String? className,
  }) async {
    final paper = paperById(paperId);
    if (paper == null) {
      throw StateError('Exam paper not found.');
    }
    if (paper.isOnlineSit) {
      throw StateError(
        'This paper is an online sitting. Students sit it in the portal; '
        'use the scoring desk for those attempts.',
      );
    }
    final clamped = percent.clamp(0, 100).toDouble();
    final now = DateTime.now();
    final existing = attemptFor(paperId: paperId, studentName: studentName);
    if (existing != null) {
      existing.answers = [
        ExamAnswer(questionId: '_staff_percent', pointsAwarded: clamped),
      ];
      existing.maxPoints = 100;
      existing.status = ExamAttemptStatus.scored;
      existing.submittedAt ??= now;
      existing.scoredAt = now;
      existing.scoredBy = AuthService.currentUser?.username;
      existing.updatedAt = now;
      existing.pushedToMarkbook = false;
      if (studentId != null && studentId.trim().isNotEmpty) {
        existing.studentId = studentId.trim().toUpperCase();
      }
      await _persist();
      return existing;
    }
    final attempt = ExamAttempt(
      id: _allocateId('AT', _attempts.map((a) => a.id)),
      paperId: paperId,
      schoolId: paper.schoolId,
      studentName: studentName.trim(),
      className: (className ?? paper.className).trim(),
      studentId: (studentId ??
              StudentRegistryService.instance.lookupByName(studentName)?.studentId)
          ?.trim()
          .toUpperCase(),
      answers: [
        ExamAnswer(questionId: '_staff_percent', pointsAwarded: clamped),
      ],
      maxPoints: 100,
      status: ExamAttemptStatus.scored,
      startedAt: now,
      updatedAt: now,
      submittedAt: now,
      scoredAt: now,
      scoredBy: AuthService.currentUser?.username,
    );
    _attempts.add(attempt);
    await _persist();
    return attempt;
  }

  Future<ExamAttempt?> saveAnswers(
    String attemptId,
    List<ExamAnswer> answers,
  ) async {
    final attempt = attemptById(attemptId);
    if (attempt == null || attempt.status != ExamAttemptStatus.inProgress) {
      return null;
    }
    attempt.answers = answers;
    attempt.updatedAt = DateTime.now();
    await _persist();
    return attempt;
  }

  /// Auto-scores MCQ. Short/essay stay unscored until a teacher awards points.
  Future<ExamAttempt?> submitAttempt(String attemptId) async {
    final attempt = attemptById(attemptId);
    if (attempt == null || attempt.status != ExamAttemptStatus.inProgress) {
      return null;
    }
    final paper = paperById(attempt.paperId);
    final questions = paper == null ? const <ExamQuestion>[] : questionsOnPaper(paper);
    var allAuto = true;
    for (final question in questions) {
      final answer = attempt.answers.cast<ExamAnswer?>().firstWhere(
            (a) => a?.questionId == question.id,
            orElse: () => null,
          );
      if (answer == null) {
        attempt.answers = [...attempt.answers, ExamAnswer(questionId: question.id)];
      }
      final current = attempt.answers.firstWhere((a) => a.questionId == question.id);
      if (question.isMcq &&
          (question.correctChoiceId ?? '').trim().isNotEmpty) {
        final ok = current.choiceId != null &&
            current.choiceId == question.correctChoiceId;
        current.pointsAwarded = ok ? question.points : 0;
      } else {
        allAuto = false;
      }
    }
    attempt.maxPoints = questions.fold(0, (sum, q) => sum + q.points);
    attempt.status =
        allAuto ? ExamAttemptStatus.scored : ExamAttemptStatus.submitted;
    attempt.submittedAt = DateTime.now();
    attempt.updatedAt = attempt.submittedAt!;
    if (allAuto) {
      attempt.scoredAt = attempt.submittedAt;
      attempt.scoredBy = 'auto';
    }
    await _persist();
    return attempt;
  }

  Future<ExamAttempt?> awardPoints({
    required String attemptId,
    required String questionId,
    required double points,
    String? scoredBy,
  }) async {
    final attempt = attemptById(attemptId);
    if (attempt == null) return null;
    final answer = attempt.answers.cast<ExamAnswer?>().firstWhere(
          (a) => a?.questionId == questionId,
          orElse: () => null,
        );
    if (answer == null) {
      attempt.answers = [
        ...attempt.answers,
        ExamAnswer(questionId: questionId, pointsAwarded: points),
      ];
    } else {
      answer.pointsAwarded = points;
    }
    final paper = paperById(attempt.paperId);
    final questions = paper == null ? const <ExamQuestion>[] : questionsOnPaper(paper);
    final complete = questions.every((q) {
      final a = attempt.answers.cast<ExamAnswer?>().firstWhere(
            (x) => x?.questionId == q.id,
            orElse: () => null,
          );
      return a?.pointsAwarded != null;
    });
    if (complete) {
      attempt.status = ExamAttemptStatus.scored;
      attempt.scoredAt = DateTime.now();
      attempt.scoredBy = scoredBy ?? AuthService.currentUser?.username;
    } else {
      attempt.status = ExamAttemptStatus.submitted;
    }
    attempt.updatedAt = DateTime.now();
    await _persist();
    return attempt;
  }

  /// Writes the attempt percent into the paper's markbook category (draft).
  bool pushAttemptToMarkbook(String attemptId, {String? teacherId}) {
    final attempt = attemptById(attemptId);
    final paper = attempt == null ? null : paperById(attempt.paperId);
    if (attempt == null || paper == null) return false;
    if (attempt.status != ExamAttemptStatus.scored) return false;

    final data = SchoolDataService.instance;
    data.addSubjectToGradeReport(
      studentName: attempt.studentName,
      className: attempt.className.isEmpty ? paper.className : attempt.className,
      subject: paper.subject,
      teacherId: teacherId ?? AuthService.currentUser?.username ?? 'exam',
    );
    SubjectGrade? grade;
    final report = data.getGradeReportForStudent(attempt.studentName);
    if (report != null) {
      for (final item in report.subjects) {
        if (item.subject == paper.subject) {
          grade = item;
          break;
        }
      }
    }
    if (grade == null || !grade.canTeacherEdit) return false;

    final marks = MarkbookService.instance.marksForSubject(grade);
    final category = paper.markbookCategoryId;
    final next = [
      for (final mark in marks)
        AssessmentMark(
          categoryId: mark.categoryId,
          label: mark.label,
          weightPercent: mark.weightPercent,
          score: mark.categoryId == category ? attempt.percent : mark.score,
          maxScore: mark.maxScore,
          enteredAt: mark.categoryId == category ? DateTime.now() : mark.enteredAt,
        ),
    ];
    if (!next.any((m) => m.categoryId == category)) {
      next.add(
        AssessmentMark(
          categoryId: category,
          label: category,
          weightPercent: 0,
          score: attempt.percent,
          enteredAt: DateTime.now(),
        ),
      );
    }
    final ok = data.updateSubjectGrade(
      studentName: attempt.studentName,
      className: attempt.className.isEmpty ? paper.className : attempt.className,
      subject: paper.subject,
      score: MarkbookMath.weightedPercentage(
        next,
        missingCountsAsZero:
            MarkbookService.instance.settingsForSchool().missingCountsAsZero,
      ),
      assessments: next,
      enteredByTeacherId: teacherId ?? AuthService.currentUser?.username,
    );
    if (ok) {
      attempt.pushedToMarkbook = true;
      attempt.updatedAt = DateTime.now();
      unawaitedPersist();
    }
    return ok;
  }

  int pushScoredAttemptsToMarkbook(String paperId, {String? teacherId}) {
    var count = 0;
    for (final attempt in attemptsForPaper(paperId)) {
      if (attempt.status != ExamAttemptStatus.scored) continue;
      if (pushAttemptToMarkbook(attempt.id, teacherId: teacherId)) count++;
    }
    return count;
  }

  void applyPersistedData({
    List<ExamQuestion>? questions,
    List<ExamPaper>? papers,
    List<ExamAttempt>? attempts,
    bool merge = false,
  }) {
    void mergeList<T>(List<T> local, List<T> incoming, String Function(T) idOf) {
      if (!merge) {
        local
          ..clear()
          ..addAll(incoming);
        return;
      }
      final byId = {for (final item in local) idOf(item): item};
      for (final item in incoming) {
        byId[idOf(item)] = item;
      }
      local
        ..clear()
        ..addAll(byId.values);
    }

    if (AuthService.currentUser?.roleKey == AuthService.roleStudent) {
      _questions.clear();
    } else if (questions != null) {
      mergeList(_questions, questions, (q) => q.id);
    }
    if (papers != null) {
      mergeList(_papers, papers, (p) => p.id);
    }
    if (attempts != null) {
      mergeList(_attempts, attempts, (a) => a.id);
    }
    _loaded = true;
    notifyListeners();
  }

  List<Map<String, dynamic>> questionMaps() =>
      _questions.map((q) => q.toMap()).toList();
  List<Map<String, dynamic>> paperMaps() =>
      _papers.map((p) => p.toMap()).toList();
  List<Map<String, dynamic>> attemptMaps() =>
      _attempts.map((a) => a.toMap()).toList();

  Future<void> _persist() async {
    notifyListeners();
    await ExamPersistenceService.instance.saveFromService();
  }

  void unawaitedPersist() {
    notifyListeners();
    ExamPersistenceService.instance.saveFromService();
  }

  String _allocateId(String prefix, Iterable<String> existing) {
    return ShortRegistryId.allocate(
      prefix: prefix,
      existingIds: existing,
      isTaken: (id) => existing.contains(id),
    );
  }
}

/// Draft exams for one class + subject, shown as a tile on the exam desk.
class ExamPaperDraftGroup {
  const ExamPaperDraftGroup({
    required this.className,
    required this.subject,
    required this.papers,
  });

  final String className;
  final String subject;
  final List<ExamPaper> papers;

  int get waitingCount =>
      papers.where((p) => p.isInApprovalQueue).length;

  int get printReadyCount => papers.where((p) => p.isPrintReady).length;

  int get draftCount => papers
      .where(
        (p) =>
            p.reviewStatus == ExamPaperReviewStatus.none ||
            p.reviewStatus == ExamPaperReviewStatus.changesRequested,
      )
      .length;
}

/// One question to create; used by [ExamService.createManyQuestions].
class ExamQuestionWrite {
  const ExamQuestionWrite({
    required this.subject,
    required this.prompt,
    required this.type,
    this.points = 1,
    this.choices = const [],
    this.correctChoiceId,
    this.gradeLevel,
    this.attachmentPaths = const [],
    this.schoolId,
    this.category = '',
    this.vaultAccess = ExamVaultAccess.private,
  });

  final String subject;
  final String prompt;
  final ExamQuestionType type;
  final double points;
  final List<ExamChoice> choices;
  final String? correctChoiceId;
  final String? gradeLevel;
  final List<String> attachmentPaths;
  final String? schoolId;
  final String category;
  final ExamVaultAccess vaultAccess;
}
