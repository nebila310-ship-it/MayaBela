// Per-record write rules for school-upsert-registry. That function writes
// with the service role, so the SQL write guard does not run; these rules
// stand in for it. Kept free of I/O so they can be unit tested.

export type RegistryCaller = {
  role: string;
  username: string;
  staffRoles: string[];
  permissions: string[];
  studentIds: string[];
  linkedTeacherId?: string;
  displayName?: string;
  assignedClassNames?: string[];
};

// Fields only the Student Affairs desk (or the desk a case is escalated to)
// may change. Reporters file the case; the desk runs it.
export const DISCIPLINE_DESK_FIELDS = [
  "status",
  "outcome",
  "outcomeNotes",
  "hearingAt",
  "calendarEventId",
  "parentInvited",
  "escalatedTo",
  "handledByName",
] as const;

const DISCIPLINE_NEW_CASE_DEFAULTS: Record<string, unknown> = {
  status: "submitted",
  outcome: "none",
  outcomeNotes: "",
  hearingAt: null,
  parentInvited: false,
  escalatedTo: "",
  handledByName: "",
};

const STAFF_ROLE_ALIASES: Record<string, string> = {
  academic_admin: "section_director",
  hr_admin: "human_resource",
  finance: "accountant",
  vice_principal: "vice_president",
  finance_manager: "accountant",
  transport_head: "transport_admin",
};

export function canonicalStaffRole(role: unknown): string {
  const key = String(role ?? "").trim().toLowerCase();
  return STAFF_ROLE_ALIASES[key] ?? key;
}

function teacherAssignmentItems(raw: unknown): unknown[] {
  if (Array.isArray(raw)) return raw;
  if (raw && typeof raw === "object") {
    return Object.values(raw as Record<string, unknown>);
  }
  if (typeof raw === "string" && raw.trim()) {
    try {
      const decoded = JSON.parse(raw);
      if (Array.isArray(decoded)) return decoded;
      if (decoded && typeof decoded === "object") {
        return Object.values(decoded as Record<string, unknown>);
      }
    } catch {
      /* ignore */
    }
  }
  return [];
}

export function teacherClassAssignmentCount(raw: unknown): number {
  let count = 0;
  for (const item of teacherAssignmentItems(raw)) {
    if (!item || typeof item !== "object") continue;
    const row = item as Record<string, unknown>;
    const name = String(row.className ?? row.class_name ?? "").trim();
    if (name) count++;
  }
  return count;
}

export function teacherAssignedClassText(
  record: Record<string, unknown> | null | undefined,
): string {
  if (!record) return "";
  const fromField = String(
    record.assignedClass ?? record.assigned_class ?? "",
  ).trim();
  if (fromField) return fromField;
  const names = record.assignedClassNames ?? record.assigned_class_names;
  if (!Array.isArray(names)) return "";
  return names.map((n) => String(n).trim()).filter(Boolean).join(", ");
}

/**
 * Directory upserts replace the whole JSONB row. A later save that omits
 * nested `classAssignments` (photo, role, phone) must not blank LKG/PKG/UKG.
 */
export function preserveTeacherClassAssignments(
  incoming: Record<string, unknown>,
  prior: Record<string, unknown> | null | undefined,
): Record<string, unknown> {
  if (!prior) return incoming;
  const next = { ...incoming };
  const incomingCount = teacherClassAssignmentCount(
    next.classAssignments ?? next.class_assignments,
  );
  const priorCount = teacherClassAssignmentCount(
    prior.classAssignments ?? prior.class_assignments,
  );
  if (incomingCount === 0 && priorCount > 0) {
    next.classAssignments = prior.classAssignments ?? prior.class_assignments;
  }
  if (!teacherAssignedClassText(next) && teacherAssignedClassText(prior)) {
    next.assignedClass = prior.assignedClass ?? prior.assigned_class;
    if (prior.assignedClassNames != null) {
      next.assignedClassNames = prior.assignedClassNames;
    } else if (prior.assigned_class_names != null) {
      next.assignedClassNames = prior.assigned_class_names;
    }
  }
  return next;
}

/** True for the built-in key or a titled copy (`custom_principal_kg`). */
export function holdsStaffRole(roles: string[], want: string): boolean {
  const target = canonicalStaffRole(want);
  if (!target) return false;
  return roles.some((raw) => {
    const key = canonicalStaffRole(raw);
    return key === target || key.startsWith(`custom_${target}_`);
  });
}

function lowerTrim(value: unknown): string {
  return String(value ?? "").trim().toLowerCase();
}

function upperTrim(value: unknown): string {
  return String(value ?? "").trim().toUpperCase();
}

function stringList(value: unknown): string[] {
  return Array.isArray(value) ? value.map((v) => String(v ?? "")) : [];
}

/** School catalog defaults: Department Head reviews, Vice Principal approves. */
export type ExamPaperWorkflow = {
  reviewerRole: string;
  approverRole: string;
};

export const DEFAULT_EXAM_PAPER_WORKFLOW: ExamPaperWorkflow = {
  reviewerRole: "department_head",
  approverRole: "vice_president",
};

export function callerFromMeta(meta: Record<string, unknown>): RegistryCaller {
  const studentIds = [
    upperTrim(meta.linkedStudentId || meta.linked_student_id),
    ...stringList(meta.linkedStudentIds).map(upperTrim),
  ];
  // Same fallback as the SQL read rules: a student without the claim is
  // identified by username.
  if (String(meta.role ?? "") === "student") {
    studentIds.push(upperTrim(meta.username || meta.userName));
  }
  return {
    role: String(meta.role ?? "").trim(),
    username: lowerTrim(meta.username || meta.userName),
    staffRoles: stringList(meta.staffRoles).map(canonicalStaffRole),
    permissions: stringList(meta.permissions),
    studentIds: studentIds.filter((id) => id.length > 0),
    linkedTeacherId: upperTrim(meta.linkedTeacherId || meta.linked_teacher_id),
    displayName: String(meta.fullName || meta.displayName || "").trim(),
    assignedClassNames: stringList(meta.assignedClassNames),
  };
}

function isOwner(c: RegistryCaller): boolean {
  return c.role === "admin" || holdsStaffRole(c.staffRoles, "full_access");
}

function hasAny(c: RegistryCaller, ...perms: string[]): boolean {
  return isOwner(c) || perms.some((p) => c.permissions.includes(p));
}

/**
 * Academic office that may edit any exam item. Matches ExamService.isExamOffice:
 * school owner, Full Access, Vice Principal, Section Director. approve_grades
 * alone is not enough — Department Head holds that permission and only reviews.
 */
export function isExamOffice(caller: RegistryCaller): boolean {
  return caller.role === "admin" ||
    holdsStaffRole(caller.staffRoles, "full_access") ||
    holdsStaffRole(caller.staffRoles, "vice_president") ||
    holdsStaffRole(caller.staffRoles, "section_director");
}

function canonReviewStatus(raw: unknown): string {
  switch (lowerTrim(raw)) {
    case "pending":
      return "pending";
    case "reviewed":
      return "reviewed";
    case "approved":
      return "approved";
    case "changesrequested":
      return "changesRequested";
    default:
      return "none";
  }
}

function sameExamGate(workflow: ExamPaperWorkflow): boolean {
  const reviewer = canonicalStaffRole(workflow.reviewerRole);
  const approver = canonicalStaffRole(workflow.approverRole);
  return reviewer !== "" && reviewer === approver;
}

function nextExamReviewStatus(
  incomingRaw: unknown,
  priorRaw: unknown,
  hasPrior: boolean,
  owner: boolean,
  reviewer: boolean,
  approver: boolean,
  sameGate: boolean,
): string {
  const incoming = canonReviewStatus(incomingRaw);
  const prior = hasPrior ? canonReviewStatus(priorRaw ?? "none") : "none";
  if (approver && incoming === "approved") {
    if (!hasPrior) return sameGate ? "approved" : "none";
    if (prior === "reviewed" || prior === "approved" || sameGate) {
      return "approved";
    }
    return prior;
  }
  if (
    approver &&
    incoming === "changesRequested" &&
    hasPrior &&
    (prior === "reviewed" || prior === "approved")
  ) {
    return "changesRequested";
  }
  if (
    reviewer &&
    hasPrior &&
    prior === "pending" &&
    (incoming === "reviewed" || incoming === "changesRequested")
  ) {
    return incoming;
  }
  if (owner) {
    if (hasPrior && (prior === "reviewed" || prior === "approved")) return prior;
    if (incoming === "pending" || incoming === "none") return incoming;
    if (hasPrior && incoming === "changesRequested") return "changesRequested";
    return hasPrior ? prior : "none";
  }
  return hasPrior ? prior : "none";
}

function mergeExamReviews(
  incoming: unknown,
  prior: Record<string, unknown> | null | undefined,
  caller: RegistryCaller,
  allowApproved: boolean,
): unknown[] {
  const oldReviews = Array.isArray(prior?.reviews) ? prior.reviews : [];
  const nextReviews = Array.isArray(incoming) ? incoming : [];
  if (nextReviews.length !== oldReviews.length + 1) return oldReviews.slice();
  const last = nextReviews[nextReviews.length - 1];
  if (!last || typeof last !== "object") return oldReviews.slice();
  const row = last as Record<string, unknown>;
  if (lowerTrim(row.reviewerUsername) !== caller.username) return oldReviews.slice();
  const decision = String(row.decision ?? "");
  const allowed = decision === "reviewed" ||
    decision === "changesRequested" ||
    (allowApproved && decision === "approved");
  if (!allowed) return oldReviews.slice();
  return [...oldReviews, last];
}

function guardExamQuestion(
  record: Record<string, unknown>,
  caller: RegistryCaller,
  prior?: Record<string, unknown> | null,
): Record<string, unknown> | null {
  if (caller.role !== "admin" && caller.role !== "teacher") return null;
  if (isExamOffice(caller)) return record;
  if (!caller.username) return prior ? { ...prior } : null;
  if (!prior) return { ...record, createdBy: caller.username };
  const owner = lowerTrim(prior.createdBy);
  if (owner !== "" && owner === caller.username) {
    return { ...record, createdBy: prior.createdBy };
  }
  return { ...prior };
}

function guardExamPaper(
  record: Record<string, unknown>,
  caller: RegistryCaller,
  prior: Record<string, unknown> | null | undefined,
  workflow: ExamPaperWorkflow,
): Record<string, unknown> | null {
  if (caller.role !== "admin" && caller.role !== "teacher") return null;
  if (isExamOffice(caller)) return record;
  const reviewer = holdsStaffRole(caller.staffRoles, workflow.reviewerRole);
  const approver = holdsStaffRole(caller.staffRoles, workflow.approverRole);
  const hasPrior = prior != null;
  const owner = !hasPrior
    ? caller.username !== ""
    : caller.username !== "" && lowerTrim(prior?.createdBy) === caller.username;
  if (hasPrior && !owner && !reviewer && !approver) return { ...prior };
  if (!hasPrior && !owner) return null;

  const base: Record<string, unknown> = !owner && hasPrior
    ? { ...prior }
    : {
      ...record,
      createdBy: hasPrior ? prior?.createdBy ?? caller.username : caller.username,
    };
  const next = nextExamReviewStatus(
    record.reviewStatus,
    prior?.reviewStatus,
    hasPrior,
    owner,
    reviewer,
    approver,
    sameExamGate(workflow),
  );
  base.reviewStatus = next;
  if (owner && !reviewer && !approver) {
    base.reviews = hasPrior && Array.isArray(prior?.reviews) ? prior.reviews : [];
  } else if (reviewer || approver) {
    base.reviews = mergeExamReviews(
      record.reviews,
      prior,
      caller,
      next === "approved",
    );
  }
  if (owner) {
    const paperStatus = String(base.status ?? "draft");
    if (paperStatus === "published" && next !== "approved") {
      base.status = "draft";
    } else if (
      paperStatus === "closed" &&
      next !== "approved" &&
      String(prior?.status ?? "") !== "closed"
    ) {
      base.status = String(prior?.status ?? "draft");
    }
  }
  return base;
}

export function isDisciplineDesk(c: RegistryCaller): boolean {
  return hasAny(c, "manage_students") ||
    holdsStaffRole(c.staffRoles, "student_affairs");
}

/** A classroom teacher may file a case only for a class they are assigned. */
export function disciplineClassAllowed(
  caller: RegistryCaller,
  className: string,
): boolean {
  if (caller.role === "admin" || isDisciplineDesk(caller)) return true;
  const want = className.trim().toUpperCase();
  if (!want) return false;
  return (caller.assignedClassNames ?? []).some(
    (name) => name.trim().toUpperCase() === want,
  );
}

/** Academic office that may acknowledge curriculum notes. Matches canManage('academic'). */
export function isCurriculumLead(caller: RegistryCaller): boolean {
  return hasAny(
    caller,
    "manage_classes",
    "manage_subjects",
    "assign_teachers",
    "manage_timetables",
  ) ||
    holdsStaffRole(caller.staffRoles, "department_head") ||
    holdsStaffRole(caller.staffRoles, "vice_president") ||
    holdsStaffRole(caller.staffRoles, "section_director");
}

const DISCIPLINE_IDENTITY_FIELDS = [
  "studentId",
  "studentName",
  "className",
  "reporterId",
  "reporterName",
  "reporterRole",
  "kind",
  "title",
  "description",
  "conductCode",
  "createdAt",
  "schoolId",
] as const;

const FEEDBACK_LOCKED_FIELDS = [
  "authorUsername",
  "authorRole",
  "authorName",
  "curriculumUnitId",
  "schoolId",
  "createdAt",
  "status",
] as const;

function copyPriorField(
  out: Record<string, unknown>,
  prior: Record<string, unknown>,
  field: string,
) {
  if (field in prior) out[field] = prior[field];
  else delete out[field];
}

function guardDisciplineCase(
  record: Record<string, unknown>,
  caller: RegistryCaller,
  prior?: Record<string, unknown> | null,
): Record<string, unknown> | null {
  if (
    caller.role !== "admin" &&
    caller.role !== "teacher" &&
    caller.role !== "staff"
  ) {
    return null;
  }
  const desk = isDisciplineDesk(caller);
  const escalatedTo = canonicalStaffRole(prior?.escalatedTo);
  const escalated = Boolean(
    prior && escalatedTo && holdsStaffRole(caller.staffRoles, escalatedTo),
  );
  // Reporters file a case. They cannot retarget it or rewrite it later.
  // Another teacher who can see the class cannot take the case over.
  if (prior && !desk && !escalated) return { ...prior };

  const out = { ...record };
  if (!prior) {
    const reporterId = caller.linkedTeacherId || caller.username;
    if (reporterId) out.reporterId = reporterId;
    out.reporterName = caller.displayName || caller.username;
    out.reporterRole = caller.role;
  } else {
    for (const field of DISCIPLINE_IDENTITY_FIELDS) {
      copyPriorField(out, prior, field);
    }
  }
  if (!desk && !escalated) {
    for (const field of DISCIPLINE_DESK_FIELDS) {
      if (prior) {
        if (field in prior) out[field] = prior[field];
        else delete out[field];
      } else if (field in DISCIPLINE_NEW_CASE_DEFAULTS) {
        out[field] = DISCIPLINE_NEW_CASE_DEFAULTS[field];
      } else {
        delete out[field];
      }
    }
  }
  return out;
}

function guardCurriculumFeedback(
  record: Record<string, unknown>,
  caller: RegistryCaller,
  prior?: Record<string, unknown> | null,
): Record<string, unknown> | null {
  const lead = isCurriculumLead(caller);
  if (!prior) {
    if (!caller.username) return null;
    if (lowerTrim(record.authorUsername) !== caller.username && !lead) {
      return null;
    }
    return {
      ...record,
      authorUsername: lowerTrim(record.authorUsername) === caller.username
        ? record.authorUsername
        : caller.username,
      status: "open",
    };
  }
  const owns = caller.username !== "" &&
    lowerTrim(prior.authorUsername) === caller.username;
  if (!owns && !lead) return { ...prior };
  const out = { ...prior };
  if (owns) {
    if ("body" in record) out.body = record.body;
    if ("rating" in record) out.rating = record.rating;
    if (record.updatedAt != null) out.updatedAt = record.updatedAt;
  }
  if (lead) {
    const status = String(record.status ?? "");
    if (status === "open" || status === "acknowledged" || status === "resolved") {
      out.status = status;
    }
  }
  for (const field of FEEDBACK_LOCKED_FIELDS) {
    if (field === "status" && lead) continue;
    copyPriorField(out, prior, field);
  }
  return out;
}

/** Admissions are a registrar desk ('admissions' manage = manage_students). */
export function mayWriteAdmissions(c: RegistryCaller): boolean {
  return hasAny(c, "manage_students");
}

function ownsStudent(caller: RegistryCaller, studentId: string): boolean {
  return studentId.length > 0 && caller.studentIds.includes(studentId);
}

/**
 * A student or parent may apply only. Award, decline, and the stored
 * student id stay with the row that is already saved. Putting their own
 * studentId on someone else's docId does not take that scholarship.
 */
function guardStudentScholarship(
  record: Record<string, unknown>,
  caller: RegistryCaller,
  prior?: Record<string, unknown> | null,
): Record<string, unknown> | null {
  const priorSid = upperTrim(prior?.studentId);
  const incomingSid = upperTrim(record.studentId);
  if (prior) {
    if (!ownsStudent(caller, priorSid)) return null;
  } else if (!ownsStudent(caller, incomingSid)) {
    return null;
  }
  const out: Record<string, unknown> = {
    ...record,
    studentId: prior ? priorSid : incomingSid,
  };
  if (prior) {
    out.status = prior.status ?? "applied";
    if ("snapshotAverage" in prior) out.snapshotAverage = prior.snapshotAverage;
    if ("minAverage" in prior) out.minAverage = prior.minAverage;
    if ("createdBy" in prior) out.createdBy = prior.createdBy;
  } else {
    const status = lowerTrim(out.status);
    out.status = status === "eligible" || status === "draft"
      ? status
      : "applied";
  }
  return out;
}

/**
 * Students save their own sitting. They cannot grade it, push it to the
 * markbook, name a teacher as the scorer, or re-bind another student's
 * attempt by swapping studentId on that docId.
 */
function guardStudentExamAttempt(
  record: Record<string, unknown>,
  caller: RegistryCaller,
  prior?: Record<string, unknown> | null,
): Record<string, unknown> | null {
  const priorSid = upperTrim(prior?.studentId);
  const incomingSid = upperTrim(record.studentId);
  if (prior) {
    if (!ownsStudent(caller, priorSid)) return null;
  } else if (incomingSid && !ownsStudent(caller, incomingSid)) {
    return null;
  }
  const sid = priorSid || incomingSid || caller.studentIds[0] || "";
  if (!sid) return null;
  const out: Record<string, unknown> = { ...record, studentId: sid };
  const priorStatus = String(prior?.status ?? "");
  if (prior && (priorStatus === "scored" || priorStatus === "submitted")) {
    out.status = prior.status;
    out.answers = prior.answers ?? [];
    if ("scoredBy" in prior) out.scoredBy = prior.scoredBy;
    else delete out.scoredBy;
    if ("scoredAt" in prior) out.scoredAt = prior.scoredAt;
    else delete out.scoredAt;
    out.pushedToMarkbook = prior.pushedToMarkbook === true;
    if ("maxPoints" in prior) out.maxPoints = prior.maxPoints;
    return out;
  }
  out.pushedToMarkbook = false;
  delete out.scoredBy;
  delete out.scoredAt;
  delete out.maxPoints;
  delete out.awardedPoints;
  delete out.percent;
  delete out.grade;
  delete out.marks;
  delete out.score;
  delete out.totalScore;
  const status = String(out.status ?? "inProgress");
  out.status = status === "submitted" || status === "scored"
    ? "submitted"
    : "inProgress";
  if (Array.isArray(out.answers)) {
    out.answers = out.answers.map((answer) => {
      if (!answer || typeof answer !== "object") return answer;
      const copy = { ...(answer as Record<string, unknown>) };
      delete copy.pointsAwarded;
      delete copy.points;
      delete copy.score;
      delete copy.marks;
      delete copy.grade;
      return copy;
    });
  }
  return out;
}

/**
 * Returns the record to store, or null when this caller may not write it.
 * [prior] is the stored row, when the collection needs it.
 */
export function guardRegistryRecord(
  collection: string,
  record: Record<string, unknown>,
  caller: RegistryCaller,
  prior?: Record<string, unknown> | null,
  workflow?: ExamPaperWorkflow | null,
): Record<string, unknown> | null {
  switch (collection) {
    case "admission_applications":
      return mayWriteAdmissions(caller) ? record : null;
    case "exam_questions":
      return guardExamQuestion(record, caller, prior);
    case "exam_papers":
      return guardExamPaper(
        record,
        caller,
        prior,
        workflow ?? DEFAULT_EXAM_PAPER_WORKFLOW,
      );
    case "exam_attempts": {
      if (caller.role === "parent") return null;
      if (caller.role !== "student") return record;
      return guardStudentExamAttempt(record, caller, prior);
    }
    case "scholarships": {
      if (caller.role !== "student" && caller.role !== "parent") return record;
      return guardStudentScholarship(record, caller, prior);
    }
    case "curriculum_feedback":
      return guardCurriculumFeedback(record, caller, prior);
    case "mfa_enrollments": {
      // The go-live desk enrols and disables authenticators for others.
      if (hasAny(caller, "manage_school_settings", "manage_digital_ops")) {
        return record;
      }
      return lowerTrim(record.username) === caller.username ? record : null;
    }
    case "privacy_consents":
    case "data_rights_requests": {
      const desk = hasAny(caller, "manage_students", "manage_school_settings") ||
        holdsStaffRole(caller.staffRoles, "principal") ||
        holdsStaffRole(caller.staffRoles, "vice_president") ||
        holdsStaffRole(caller.staffRoles, "registrar");
      if (desk) return record;
      return lowerTrim(record.authorUsername) === caller.username
        ? record
        : null;
    }
    case "discipline_cases":
      return guardDisciplineCase(record, caller, prior);
    default:
      return record;
  }
}
