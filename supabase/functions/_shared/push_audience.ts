/** Audience filter for FCM send-push. Mirrors app_doc_notification_reaches_viewer. */

export type PushNotice = {
  recipientRole: string;
  recipientUsername: string;
  recipientUsernames: string[];
  recipientStaffId: string;
  recipientStaffRole: string;
  targetStudentId: string;
  targetClassName: string;
  type: string;
};

export type PushCandidate = {
  docId: string;
  token: string;
  roleKey: string;
  username: string;
  schoolId: string;
  staffRoles: string[];
  assignedClassNames: string[];
  linkedClassNames: string[];
  linkedStudentIds: string[];
  linkedTeacherId: string;
  linkedDriverId: string;
  linkedAdminId: string;
};

export function classNameAliases(name: string): string[] {
  const raw = name.trim().replace(/\s+/g, " ").toUpperCase();
  if (!raw) return [];
  const aliases = new Set<string>([raw]);
  const short = raw.match(/^([0-9]+)\s*([A-Z]{1,3})$/);
  const grade = raw.match(/^GRADE\s+([0-9]+)\s*([A-Z]{1,3})$/);
  const parts = short ?? grade;
  if (parts) {
    const digits = parts[1];
    const section = parts[2];
    aliases.add(digits + section);
    aliases.add(`${digits} ${section}`);
    aliases.add(`GRADE ${digits}${section}`);
    aliases.add(`GRADE ${digits} ${section}`);
  }
  return [...aliases];
}

export function classNamesOverlap(a: string, b: string): boolean {
  const left = new Set(classNameAliases(a));
  return classNameAliases(b).some((alias) => left.has(alias));
}

export function studentIdsMatch(a: string, b: string): boolean {
  const na = a.trim().toUpperCase();
  const nb = b.trim().toUpperCase();
  if (!na || !nb) return false;
  if (na === nb) return true;
  const strip = (value: string) => value.startsWith("STU-") ? value.slice(4) : value;
  const sa = strip(na);
  const sb = strip(nb);
  return sa.length > 0 && sa === sb;
}

function staffRaw(id: string): { kind: string; raw: string } {
  const value = id.trim().toUpperCase();
  const colon = value.indexOf(":");
  if (colon < 0) return { kind: "", raw: value };
  return { kind: value.slice(0, colon), raw: value.slice(colon + 1) };
}

export function staffIdMatches(candidate: PushCandidate, staffId: string): boolean {
  const target = staffRaw(staffId);
  if (!target.raw) return true;
  const ids = [
    { kind: "TEACHER", value: candidate.linkedTeacherId },
    { kind: "DRIVER", value: candidate.linkedDriverId },
    { kind: "ADMIN", value: candidate.linkedAdminId },
  ];
  for (const id of ids) {
    const raw = id.value.trim().toUpperCase();
    if (!raw) continue;
    if (target.kind && target.kind !== id.kind) continue;
    if (target.raw === raw || staffId.trim().toUpperCase() === `${id.kind}:${raw}`) {
      return true;
    }
  }
  return false;
}

function namesOneStudent(type: string): boolean {
  return [
    "grade",
    "fee",
    "bus",
    "qrscan",
    "dailyactivity",
    "dailyactivityseen",
    "general",
    "materialpurchase",
  ].includes(type);
}

function schoolWideForFamily(type: string): boolean {
  return type === "announcement" || type === "calendar";
}

function usernameList(notice: PushNotice): string[] {
  const names = [
    notice.recipientUsername,
    ...notice.recipientUsernames,
  ].map((u) => u.trim().toLowerCase()).filter(Boolean);
  return [...new Set(names)];
}

function familyClassMatches(
  candidate: PushCandidate,
  targetClass: string,
  studentClassById: Record<string, string>,
): boolean {
  const classNames = [
    ...candidate.assignedClassNames,
    ...candidate.linkedClassNames,
    ...candidate.linkedStudentIds.map((id) => {
      const upper = id.trim().toUpperCase();
      return studentClassById[upper] ||
        studentClassById[upper.replace(/^STU-/, "")] ||
        "";
    }),
  ];
  return classNames.some((name) => classNamesOverlap(name, targetClass));
}

export function parsePushNotice(data: Record<string, unknown>): PushNotice {
  const usernames = Array.isArray(data.recipientUsernames)
    ? data.recipientUsernames.map((u) => String(u || ""))
    : [];
  return {
    recipientRole: String(data.recipientRole || "").trim().toLowerCase(),
    recipientUsername: String(data.recipientUsername || "").trim(),
    recipientUsernames: usernames,
    recipientStaffId: String(data.recipientStaffId || "").trim(),
    recipientStaffRole: String(data.recipientStaffRole || "").trim().toLowerCase(),
    targetStudentId: String(data.targetStudentId || "").trim().toUpperCase(),
    targetClassName: String(data.targetClassName || "").trim(),
    type: String(data.type || "").trim().toLowerCase(),
  };
}

export function parsePushCandidate(
  docId: string,
  data: Record<string, unknown>,
): PushCandidate {
  const list = (value: unknown) =>
    (Array.isArray(value) ? value : []).map((x) => String(x || "").trim())
      .filter(Boolean);
  const ids = [
    ...list(data.linkedStudentIds),
    String(data.linkedStudentId || "").trim(),
  ].map((id) => id.toUpperCase()).filter(Boolean);
  return {
    docId,
    token: String(data.token || "").trim(),
    roleKey: String(data.roleKey || "").trim().toLowerCase(),
    username: String(data.username || docId || "").trim().toLowerCase(),
    schoolId: String(data.schoolId || "").trim().toUpperCase(),
    staffRoles: list(data.staffRoles).map((r) => r.toLowerCase()),
    assignedClassNames: list(data.assignedClassNames),
    linkedClassNames: list(data.linkedClassNames),
    linkedStudentIds: [...new Set(ids)],
    linkedTeacherId: String(data.linkedTeacherId || "").trim(),
    linkedDriverId: String(data.linkedDriverId || "").trim(),
    linkedAdminId: String(data.linkedAdminId || "").trim(),
  };
}

export function classesFromTeacherRecord(
  data: Record<string, unknown>,
): string[] {
  const names = new Set<string>();
  for (const value of [
    ...(Array.isArray(data.assignedClassNames) ? data.assignedClassNames : []),
    ...String(data.assignedClass || "").split(","),
  ]) {
    const trimmed = String(value || "").trim();
    if (trimmed) names.add(trimmed);
  }
  if (Array.isArray(data.classAssignments)) {
    for (const assignment of data.classAssignments) {
      const className = String(
        (assignment as Record<string, unknown> | null)?.className || "",
      ).trim();
      if (className) names.add(className);
    }
  }
  return [...names];
}

export function mergeTeacherOntoCandidate(
  candidate: PushCandidate,
  teacher: Record<string, unknown> | undefined,
): PushCandidate {
  if (!teacher) return candidate;
  const classes = classesFromTeacherRecord(teacher);
  const teacherId = String(teacher.teacherId || teacher.id || "").trim();
  return {
    ...candidate,
    assignedClassNames: candidate.assignedClassNames.length
      ? candidate.assignedClassNames
      : classes,
    linkedTeacherId: candidate.linkedTeacherId || teacherId,
  };
}

export function mergeAccountOntoCandidate(
  candidate: PushCandidate,
  account: Record<string, unknown> | undefined,
): PushCandidate {
  if (!account) return candidate;
  const extra = parsePushCandidate(candidate.docId, account);
  return {
    ...candidate,
    staffRoles: candidate.staffRoles.length ? candidate.staffRoles : extra.staffRoles,
    assignedClassNames: candidate.assignedClassNames.length
      ? candidate.assignedClassNames
      : extra.assignedClassNames,
    linkedClassNames: candidate.linkedClassNames.length
      ? candidate.linkedClassNames
      : extra.linkedClassNames,
    linkedStudentIds: candidate.linkedStudentIds.length
      ? candidate.linkedStudentIds
      : extra.linkedStudentIds,
    linkedTeacherId: candidate.linkedTeacherId || extra.linkedTeacherId,
    linkedDriverId: candidate.linkedDriverId || extra.linkedDriverId,
    linkedAdminId: candidate.linkedAdminId || extra.linkedAdminId,
  };
}

export function filterPushCandidates(
  notice: PushNotice,
  candidates: PushCandidate[],
  opts: { schoolId?: string; studentClassById?: Record<string, string> } = {},
): PushCandidate[] {
  const schoolId = (opts.schoolId || "").trim().toUpperCase();
  const studentClassById = opts.studentClassById || {};
  const users = usernameList(notice);
  const staffRole = notice.recipientStaffRole;
  const staffId = notice.recipientStaffId;
  const addressed = users.length > 0 || staffId.length > 0;

  if (!notice.recipientRole && !staffRole && users.length === 0 && !staffId) {
    return [];
  }

  return candidates.filter((candidate) => {
    if (!candidate.token) return false;
    if (schoolId && candidate.schoolId && candidate.schoolId !== schoolId) {
      return false;
    }

    if (staffRole) {
      if (!candidate.staffRoles.includes(staffRole)) return false;
    } else if (notice.recipientRole) {
      const role = candidate.roleKey;
      if (
        role !== notice.recipientRole &&
        `${role}s` !== notice.recipientRole &&
        notice.recipientRole !== "all"
      ) {
        return false;
      }
    }

    if (users.length > 0 && !users.includes(candidate.username)) return false;
    if (staffId && !staffIdMatches(candidate, staffId)) return false;

    const role = notice.recipientRole || candidate.roleKey;
    if (role === "parent" || role === "student") {
      if (notice.targetStudentId) {
        return candidate.linkedStudentIds.some((id) =>
          studentIdsMatch(id, notice.targetStudentId)
        );
      }
      if (!addressed) {
        if (role === "student" && candidate.linkedStudentIds.length === 0) {
          return false;
        }
        if (namesOneStudent(notice.type)) return false;
        if (notice.targetClassName) {
          return familyClassMatches(
            candidate,
            notice.targetClassName,
            studentClassById,
          );
        }
        if (!schoolWideForFamily(notice.type)) return false;
      }
    } else if (role === "teacher") {
      if (!addressed && !staffRole && namesOneStudent(notice.type)) {
        return false;
      }
      if (!addressed && !staffRole && notice.targetClassName) {
        if (candidate.assignedClassNames.length === 0) return false;
        if (
          !candidate.assignedClassNames.some((name) =>
            classNamesOverlap(name, notice.targetClassName)
          )
        ) {
          return false;
        }
      }
    }

    if (
      notice.type === "message" &&
      !addressed &&
      !staffRole &&
      !notice.targetStudentId &&
      !notice.targetClassName
    ) {
      return false;
    }

    return true;
  });
}
