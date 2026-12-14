/** Confirmation-only body for the public parent-link student match. */

export function clipPublicField(value: unknown, max: number): string {
  return String(value ?? "").trim().slice(0, max);
}

/** First token of the legal name. Never the rest of the name or contacts. */
export function publicGivenName(fullName: unknown): string {
  const first = clipPublicField(fullName, 120).split(/\s+/).find((part) =>
    part.length > 0
  ) ?? "";
  return first.slice(0, 40);
}

export type PublicStudentMatchBody = {
  ok: true;
  schoolId: string;
  studentId: string;
  givenName: string;
  /** Same as givenName so older apps still show a confirm label. */
  fullName: string;
  className: string | null;
};

export const PUBLIC_STUDENT_MATCH_KEYS = [
  "ok",
  "schoolId",
  "studentId",
  "givenName",
  "fullName",
  "className",
] as const;

/**
 * Fields that must never appear on the unauthenticated match response.
 * Includes historical keys this function used to return.
 */
export const PUBLIC_STUDENT_MATCH_FORBIDDEN_KEYS = [
  "fatherName",
  "fatherPhone",
  "motherName",
  "motherPhone",
  "guardianName",
  "guardianPhone",
  "dateOfBirth",
  "grade",
  "email",
  "address",
  "phone",
  "medical",
  "photoUrl",
] as const;

export function publicStudentMatchBody(args: {
  schoolId: string;
  studentId: string;
  fullName: unknown;
  className?: unknown;
}): PublicStudentMatchBody {
  const givenName = publicGivenName(args.fullName);
  const className = clipPublicField(args.className, 80) || null;
  return {
    ok: true,
    schoolId: args.schoolId,
    studentId: args.studentId,
    givenName,
    fullName: givenName,
    className,
  };
}
