import {
  callerFromMeta,
  guardRegistryRecord,
  mayWriteAdmissions,
  preserveTeacherClassAssignments,
} from "./registry_write_policy.ts";

function expect(condition: boolean, message: string) {
  if (!condition) throw new Error(message);
}

const teacher = callerFromMeta({
  role: "teacher",
  username: "Teacher1",
  staffRoles: [],
  permissions: ["access_support"],
});
const studentAffairs = callerFromMeta({
  role: "teacher",
  username: "sa1",
  staffRoles: ["student_affairs"],
  permissions: ["view_students", "manage_students"],
});
const principal = callerFromMeta({
  role: "teacher",
  username: "pri1",
  staffRoles: ["principal"],
  permissions: ["view_all_school_data", "manage_digital_ops", "manage_classes"],
});
const registrar = callerFromMeta({
  role: "teacher",
  username: "reg1",
  staffRoles: ["registrar"],
  permissions: ["manage_students"],
});
const parent = callerFromMeta({
  role: "parent",
  username: "par1",
  linkedStudentIds: ["STU1"],
});
const student = callerFromMeta({
  role: "student",
  username: "stu1",
  linkedStudentId: "stu1",
});
const legacyStudent = callerFromMeta({ role: "student", username: "STU7" });
const admin = callerFromMeta({ role: "admin", username: "owner" });

Deno.test("admissions are written by the registrar desk only", () => {
  expect(mayWriteAdmissions(registrar), "registrar must write admissions");
  expect(mayWriteAdmissions(admin), "school admin must write admissions");
  expect(!mayWriteAdmissions(teacher), "classroom teacher must not");
  expect(!mayWriteAdmissions(parent), "parent must not");
  const row = { id: "APP-1", studentName: "A" };
  expect(
    guardRegistryRecord("admission_applications", row, registrar) !== null,
    "registrar upsert",
  );
  expect(
    guardRegistryRecord("admission_applications", row, teacher) === null,
    "classroom teacher blocked on the record guard",
  );
});

Deno.test("students write only their own exam attempts", () => {
  const own = { id: "a1", studentId: "STU1" };
  const other = { id: "a2", studentId: "STU2" };
  expect(guardRegistryRecord("exam_attempts", own, student) !== null, "own attempt");
  expect(guardRegistryRecord("exam_attempts", other, student) === null, "other attempt");
  expect(
    guardRegistryRecord("exam_attempts", { id: "a3", studentId: "STU7" }, legacyStudent) !==
      null,
    "student without linkedStudentId falls back to username",
  );
  expect(
    guardRegistryRecord("exam_attempts", other, teacher) !== null,
    "teachers still save attempts they mark",
  );
  const unlabelled = guardRegistryRecord("exam_attempts", { id: "a4" }, student);
  expect(unlabelled?.studentId === "STU1", "attempt without an id is the student's own");
  const hijack = guardRegistryRecord(
    "exam_attempts",
    {
      id: "a2",
      studentId: "STU1",
      status: "scored",
      pushedToMarkbook: true,
      scoredBy: "Teacher1",
      answers: [{ questionId: "q1", pointsAwarded: 10 }],
    },
    student,
    { studentId: "STU2", status: "submitted", answers: [] },
  );
  expect(hijack === null, "cannot rebind another student's attempt");
  const graded = guardRegistryRecord(
    "exam_attempts",
    {
      id: "a1",
      studentId: "STU1",
      status: "scored",
      pushedToMarkbook: true,
      scoredBy: "Teacher1",
      maxPoints: 1,
      awardedPoints: 99,
      percent: 100,
      answers: [{
        questionId: "q1",
        choiceId: "c",
        pointsAwarded: 99,
        score: 99,
      }],
    },
    student,
  );
  expect(graded?.status === "submitted", "a student cannot mark an attempt scored");
  expect(graded?.pushedToMarkbook === false, "a student cannot push to the markbook");
  expect(graded?.scoredBy === undefined, "a student cannot name the scorer");
  expect(graded?.maxPoints === undefined, "a student cannot set the total");
  expect(graded?.awardedPoints === undefined, "a student cannot set awarded points");
  expect(graded?.percent === undefined, "a student cannot set the percent");
  const answers = graded?.answers as Array<Record<string, unknown>>;
  expect(answers?.[0]?.pointsAwarded === undefined, "a student cannot set the score");
  expect(answers?.[0]?.score === undefined, "a student cannot set an alias score");
  expect(answers?.[0]?.choiceId === "c", "the chosen answer is kept");
  const kept = guardRegistryRecord(
    "exam_attempts",
    {
      id: "a1",
      studentId: "STU1",
      status: "inProgress",
      pushedToMarkbook: false,
      answers: [{ questionId: "q1", pointsAwarded: 0 }],
    },
    student,
    {
      studentId: "STU1",
      status: "scored",
      scoredBy: "Teacher1",
      pushedToMarkbook: true,
      answers: [{ questionId: "q1", pointsAwarded: 8 }],
    },
  );
  expect(kept?.status === "scored", "a saved score stays");
  expect(kept?.pushedToMarkbook === true, "a saved markbook flag stays");
  expect(kept?.scoredBy === "Teacher1", "the stored scorer stays");
});

Deno.test("students and parents cannot award or hijack scholarships", () => {
  const awarded = guardRegistryRecord(
    "scholarships",
    { id: "SCH1", studentId: "STU1", status: "awarded", snapshotAverage: 99 },
    student,
  );
  expect(awarded?.status === "applied", "a new application stays applied");
  expect(awarded?.studentId === "STU1", "the application stays on the caller");
  const eligible = guardRegistryRecord(
    "scholarships",
    { id: "SCH2", studentId: "STU1", status: "eligible" },
    student,
  );
  expect(eligible?.status === "eligible", "a qualifying application stays eligible");
  const hijack = guardRegistryRecord(
    "scholarships",
    { id: "SCH9", studentId: "STU1", status: "awarded" },
    student,
    { studentId: "STU2", status: "eligible" },
  );
  expect(hijack === null, "cannot overwrite another student's scholarship");
  const parentHijack = guardRegistryRecord(
    "scholarships",
    { id: "SCH9", studentId: "STU1", status: "awarded" },
    parent,
    { studentId: "STU2", status: "applied" },
  );
  expect(parentHijack === null, "a parent cannot hijack a scholarship");
  const frozen = guardRegistryRecord(
    "scholarships",
    { id: "SCH1", studentId: "STU1", status: "awarded", snapshotAverage: 100 },
    parent,
    { studentId: "STU1", status: "eligible", snapshotAverage: 70 },
  );
  expect(frozen?.status === "eligible", "the stored decision stays");
  expect(frozen?.snapshotAverage === 70, "the stored average stays");
  expect(
    guardRegistryRecord(
      "scholarships",
      { id: "SCH3", studentId: "STU9", status: "awarded" },
      studentAffairs,
    )?.status === "awarded",
    "the desk can still award",
  );
  expect(
    guardRegistryRecord("exam_attempts", { id: "a9", studentId: "STU1" }, parent) ===
      null,
    "a parent cannot write an exam attempt",
  );
});

Deno.test("curriculum feedback: authors own notes, academic leads review all", () => {
  const mine = { id: "CF1", authorUsername: "teacher1", status: "open" };
  const theirs = { id: "CF2", authorUsername: "someone", status: "resolved" };
  expect(guardRegistryRecord("curriculum_feedback", mine, teacher) !== null, "own note");
  expect(guardRegistryRecord("curriculum_feedback", theirs, teacher) === null, "other note");
  expect(
    guardRegistryRecord("curriculum_feedback", theirs, principal) !== null,
    "academic lead resolves any note",
  );
  expect(
    guardRegistryRecord("curriculum_feedback", theirs, parent) === null,
    "parent cannot edit someone else's note",
  );
});

Deno.test("authenticator enrolments: own row, or the go-live desk", () => {
  const mine = { id: "MFA1", username: "teacher1" };
  const theirs = { id: "MFA2", username: "pri1" };
  expect(guardRegistryRecord("mfa_enrollments", mine, teacher) !== null, "own enrolment");
  expect(guardRegistryRecord("mfa_enrollments", theirs, teacher) === null, "other enrolment");
  expect(
    guardRegistryRecord("mfa_enrollments", mine, principal) !== null,
    "go-live desk manages others",
  );
});

Deno.test("privacy records: authors own requests, privacy desk handles all", () => {
  const mine = { id: "PC1", authorUsername: "par1" };
  const theirs = { id: "PC2", authorUsername: "par2" };
  expect(guardRegistryRecord("privacy_consents", mine, parent) !== null, "own consent");
  expect(guardRegistryRecord("data_rights_requests", theirs, parent) === null, "other request");
  expect(guardRegistryRecord("data_rights_requests", theirs, teacher) === null, "teacher");
  expect(guardRegistryRecord("data_rights_requests", theirs, registrar) !== null, "registrar");
  expect(guardRegistryRecord("privacy_consents", theirs, principal) !== null, "principal");
});

Deno.test("discipline: teachers file cases, only the desk sets the outcome", () => {
  const filed = {
    id: "dc-1",
    title: "Fight at break",
    reporterId: "teacher1",
    status: "resolved",
    outcome: "suspension",
    outcomeNotes: "made up",
    escalatedTo: "principal",
  };
  const newCase = guardRegistryRecord("discipline_cases", filed, teacher, null)!;
  expect(newCase.title === "Fight at break", "teacher report is kept");
  expect(newCase.status === "submitted", "new case starts submitted");
  expect(newCase.outcome === "none", "new case has no outcome");
  expect(newCase.escalatedTo === "", "teacher cannot escalate on filing");

  const stored = {
    id: "dc-1",
    status: "hearingScheduled",
    outcome: "none",
    hearingAt: "2026-11-10T09:00:00Z",
    escalatedTo: "principal",
  };
  const resync = guardRegistryRecord("discipline_cases", filed, teacher, stored)!;
  expect(resync.status === "hearingScheduled", "teacher re-sync keeps desk status");
  expect(resync.hearingAt === "2026-11-10T09:00:00Z", "hearing kept");
  expect(!("outcomeNotes" in resync), "teacher outcome notes dropped");

  const desk = guardRegistryRecord("discipline_cases", filed, studentAffairs, stored)!;
  expect(desk.status === "resolved", "Student Affairs records the outcome");

  const escalated = guardRegistryRecord("discipline_cases", filed, principal, stored)!;
  expect(escalated.outcome === "suspension", "escalated desk records the outcome");

  const notEscalated = guardRegistryRecord(
    "discipline_cases",
    filed,
    principal,
    { ...stored, escalatedTo: "vice_president" },
  )!;
  expect(notEscalated.status === "hearingScheduled", "other desks cannot");
});

Deno.test("a teacher cannot retarget a discipline case or a curriculum note", () => {
  const storedCase = {
    id: "dc-9",
    studentId: "STU1",
    studentName: "Sara",
    className: "Grade 5A",
    reporterId: "teacher1",
    title: "Fight at break",
    description: "In the yard",
    status: "submitted",
    outcome: "none",
  };
  const retarget = guardRegistryRecord(
    "discipline_cases",
    {
      ...storedCase,
      studentId: "STU9",
      studentName: "Other",
      title: "Rewritten",
      description: "False",
    },
    teacher,
    storedCase,
  )!;
  expect(retarget.studentId === "STU1", "reporter cannot move the case");
  expect(retarget.title === "Fight at break", "reporter cannot rewrite the report");

  const other = callerFromMeta({ role: "teacher", username: "other" });
  const takeover = guardRegistryRecord(
    "discipline_cases",
    { ...storedCase, reporterId: "other", description: "I saw it" },
    other,
    storedCase,
  )!;
  expect(takeover.reporterId === "teacher1", "another teacher cannot take the case");
  expect(takeover.description === "In the yard", "another teacher cannot edit the report");

  const deskMove = guardRegistryRecord(
    "discipline_cases",
    { ...storedCase, studentId: "STU9", status: "resolved", outcome: "warning" },
    studentAffairs,
    storedCase,
  )!;
  expect(deskMove.studentId === "STU1", "the desk cannot retarget the student");
  expect(deskMove.status === "resolved", "the desk can still close the case");

  const forged = guardRegistryRecord(
    "discipline_cases",
    { id: "dc-new", reporterId: "principal", studentId: "STU1", status: "resolved" },
    teacher,
  )!;
  expect(forged.reporterId === "teacher1", "a new case is filed by the caller");
  expect(forged.reporterName === "teacher1", "a new case cannot name another reporter");
  expect(forged.reporterRole === "teacher", "a new case cannot claim another role");
  expect(forged.status === "submitted", "a new case cannot start resolved");

  const storedNote = {
    id: "CF2",
    authorUsername: "someone",
    authorRole: "teacher",
    curriculumUnitId: "U1",
    body: "The unit is too fast",
    status: "open",
  };
  const stolen = guardRegistryRecord(
    "curriculum_feedback",
    {
      ...storedNote,
      authorUsername: "teacher1",
      curriculumUnitId: "U9",
      body: "hacked",
      status: "resolved",
    },
    teacher,
    storedNote,
  )!;
  expect(stolen.authorUsername === "someone", "a teacher cannot claim someone else's note");
  expect(stolen.curriculumUnitId === "U1", "a teacher cannot move the note");
  expect(stolen.body === "The unit is too fast", "a teacher cannot rewrite the note");
  expect(stolen.status === "open", "a teacher cannot resolve someone else's note");

  const author = callerFromMeta({ role: "teacher", username: "someone" });
  const edited = guardRegistryRecord(
    "curriculum_feedback",
    { ...storedNote, body: "Slower please", curriculumUnitId: "U9", status: "resolved" },
    author,
    storedNote,
  )!;
  expect(edited.body === "Slower please", "the author can revise their note");
  expect(edited.curriculumUnitId === "U1", "the author cannot move their note");
  expect(edited.status === "open", "the author cannot resolve their own note");

  const resolved = guardRegistryRecord(
    "curriculum_feedback",
    {
      ...storedNote,
      authorUsername: "pri1",
      curriculumUnitId: "U9",
      body: "replaced",
      status: "resolved",
    },
    principal,
    storedNote,
  )!;
  expect(resolved.status === "resolved", "an academic lead can resolve the note");
  expect(resolved.authorUsername === "someone", "a lead cannot retarget the author");
  expect(resolved.curriculumUnitId === "U1", "a lead cannot move the note");
  expect(resolved.body === "The unit is too fast", "a lead cannot rewrite the note");
});

Deno.test("titled principal copies still hold the principal desk", () => {
  const titled = callerFromMeta({
    role: "teacher",
    username: "pri.kg",
    staffRoles: ["custom_principal_kg"],
    permissions: [],
  });
  const result = guardRegistryRecord(
    "privacy_consents",
    { id: "pc-1", authorUsername: "other" },
    titled,
  );
  expect(result != null, "Principal KG may write privacy consents");
});

Deno.test("staff role aliases are canonical", () => {
  const legacyVp = callerFromMeta({
    role: "teacher",
    username: "vp1",
    staffRoles: ["vice_principal"],
  });
  const result = guardRegistryRecord(
    "discipline_cases",
    { id: "dc-2", status: "dismissed" },
    legacyVp,
    { id: "dc-2", status: "escalated", escalatedTo: "vice_president" },
  )!;
  expect(result.status === "dismissed", "legacy vice_principal holds vice_president");
});

Deno.test("teacher directory writes keep prior LKG/PKG/UKG assignments", () => {
  const prior = {
    teacherId: "TCH-1",
    assignedClass: "LKG A, PKG A, UKG A",
    classAssignments: [
      { className: "LKG A", role: "homeroomTeacher" },
      { className: "PKG A", role: "subjectTeacher" },
      { className: "UKG A", role: "subjectTeacher" },
    ],
  };
  const photoOnly = preserveTeacherClassAssignments(
    { teacherId: "TCH-1", photoPath: "schools/FN0597/t.jpg" },
    prior,
  );
  expect(
    Array.isArray(photoOnly.classAssignments) &&
      (photoOnly.classAssignments as unknown[]).length === 3,
    "photo save must keep nested classAssignments",
  );
  expect(
    String(photoOnly.assignedClass) === "LKG A, PKG A, UKG A",
    "photo save must keep assignedClass",
  );

  const emptyNested = preserveTeacherClassAssignments(
    { teacherId: "TCH-1", classAssignments: [], assignedClass: "" },
    prior,
  );
  expect(
    Array.isArray(emptyNested.classAssignments) &&
      (emptyNested.classAssignments as unknown[]).length === 3,
    "empty classAssignments must not wipe KG rows",
  );
});

Deno.test("a classroom teacher cannot approve a paper or rewrite another question", () => {
  const author = callerFromMeta({
    role: "teacher",
    username: "Teacher1",
    staffRoles: [],
    permissions: ["access_support"],
  });
  const other = callerFromMeta({
    role: "teacher",
    username: "Other",
    staffRoles: [],
  });
  const forged = guardRegistryRecord(
    "exam_papers",
    {
      id: "P1",
      title: "Midterm",
      questionIds: ["Q9"],
      reviewStatus: "approved",
      status: "published",
      reviews: [{ decision: "approved", reviewerUsername: "Teacher1" }],
      createdBy: "Teacher1",
    },
    author,
  )!;
  expect(forged.reviewStatus === "none", "new paper cannot be self-approved");
  expect(forged.status === "draft", "unapproved paper cannot be published");
  expect(Array.isArray(forged.reviews) && forged.reviews.length === 0, "author cannot forge reviews");
  expect(forged.createdBy === "teacher1", "new paper is stamped to the caller");

  const stored = {
    id: "Q1",
    prompt: "Capital of Kenya",
    correctChoiceId: "B",
    createdBy: "Other",
  };
  const stolen = guardRegistryRecord(
    "exam_questions",
    { ...stored, correctChoiceId: "A", createdBy: "Teacher1" },
    author,
    stored,
  )!;
  expect(stolen.correctChoiceId === "B", "another author's answer key stays");
  expect(stolen.createdBy === "Other", "createdBy stays with the author");

  const own = guardRegistryRecord(
    "exam_questions",
    { id: "Q2", correctChoiceId: "C", createdBy: "Someone" },
    author,
    { id: "Q2", correctChoiceId: "A", createdBy: "Teacher1" },
  )!;
  expect(own.correctChoiceId === "C", "author can update their own key");
  expect(own.createdBy === "Teacher1", "author cannot reassign createdBy");

  const pending = {
    id: "P1",
    title: "Midterm",
    questionIds: ["Q1"],
    reviewStatus: "pending",
    status: "draft",
    reviews: [],
    createdBy: "Teacher1",
  };
  const submitted = guardRegistryRecord(
    "exam_papers",
    { ...pending, reviewStatus: "pending" },
    author,
    { ...pending, reviewStatus: "none" },
  )!;
  expect(submitted.reviewStatus === "pending", "author can submit for review");

  const kept = guardRegistryRecord("exam_papers", pending, other, pending)!;
  expect(
    Array.isArray(kept.questionIds) && kept.questionIds[0] === "Q1",
    "other teacher cannot replace the paper",
  );
  expect(kept.reviewStatus === "pending", "other teacher cannot decide the paper");
});

Deno.test("only the catalog reviewer and approver can move an exam paper", () => {
  const head = callerFromMeta({
    role: "teacher",
    username: "dh1",
    staffRoles: ["department_head"],
    permissions: ["approve_grades", "manage_subjects"],
  });
  const affairs = callerFromMeta({
    role: "teacher",
    username: "sa1",
    staffRoles: ["student_affairs"],
    permissions: ["manage_students"],
  });
  const office = callerFromMeta({
    role: "teacher",
    username: "vp1",
    staffRoles: ["vice_principal"],
    permissions: ["approve_grades"],
  });
  const pending = {
    id: "P1",
    title: "Midterm",
    questionIds: ["Q1"],
    reviewStatus: "pending",
    status: "draft",
    reviews: [] as unknown[],
    createdBy: "teacher1",
  };
  const selfApproved = guardRegistryRecord(
    "exam_papers",
    { ...pending, reviewStatus: "approved" },
    head,
    pending,
  )!;
  expect(selfApproved.reviewStatus === "pending", "reviewer cannot approve");
  const reviewed = guardRegistryRecord(
    "exam_papers",
    {
      ...pending,
      title: "Replaced",
      questionIds: ["Q9"],
      reviewStatus: "reviewed",
      reviews: [{ decision: "reviewed", reviewerUsername: "dh1" }],
    },
    head,
    pending,
  )!;
  expect(reviewed.reviewStatus === "reviewed", "reviewer marks a pending paper reviewed");
  expect(reviewed.title === "Midterm", "reviewer cannot rewrite the paper");
  expect(
    Array.isArray(reviewed.reviews) && reviewed.reviews.length === 1,
    "reviewer appends their own review",
  );

  const notYet = guardRegistryRecord(
    "exam_papers",
    {
      ...pending,
      reviewStatus: "approved",
      reviews: [
        { decision: "reviewed", reviewerUsername: "dh1" },
        { decision: "approved", reviewerUsername: "sa1" },
      ],
    },
    affairs,
    {
      ...pending,
      reviewStatus: "pending",
      reviews: [{ decision: "reviewed", reviewerUsername: "dh1" }],
    },
    { reviewerRole: "department_head", approverRole: "student_affairs" },
  )!;
  expect(notYet.reviewStatus === "pending", "approver cannot skip a review when the roles differ");

  const approved = guardRegistryRecord(
    "exam_papers",
    {
      ...pending,
      questionIds: ["Q9"],
      reviewStatus: "approved",
      status: "published",
      reviews: [
        { decision: "reviewed", reviewerUsername: "dh1" },
        { decision: "approved", reviewerUsername: "sa1" },
      ],
    },
    affairs,
    {
      ...pending,
      reviewStatus: "reviewed",
      reviews: [{ decision: "reviewed", reviewerUsername: "dh1" }],
    },
    { reviewerRole: "department_head", approverRole: "student_affairs" },
  )!;
  expect(approved.reviewStatus === "approved", "approver signs a reviewed paper");
  expect(
    (approved.questionIds as string[])[0] === "Q1",
    "approver cannot replace question ids",
  );
  expect(approved.status === "draft", "approver who is not the author does not publish");

  const officeWrite = guardRegistryRecord(
    "exam_questions",
    { id: "Q1", correctChoiceId: "A", createdBy: "teacher1" },
    office,
    { id: "Q1", correctChoiceId: "B", createdBy: "teacher1" },
  )!;
  expect(officeWrite.correctChoiceId === "A", "exam office can edit the bank");
  const headKey = guardRegistryRecord(
    "exam_questions",
    { id: "Q1", correctChoiceId: "A", createdBy: "dh1" },
    head,
    { id: "Q1", correctChoiceId: "B", createdBy: "teacher1" },
  )!;
  expect(headKey.correctChoiceId === "B", "approve_grades does not unlock another author's key");

  const published = guardRegistryRecord(
    "exam_papers",
    { ...pending, reviewStatus: "none", status: "published" },
    callerFromMeta({ role: "teacher", username: "teacher1" }),
    { ...pending, reviewStatus: "approved", status: "draft", reviews: [] },
  )!;
  expect(published.reviewStatus === "approved", "author cannot clear an approval");
  expect(published.status === "published", "author can publish an approved paper");
});
