/** Boolean body for the public parent-link student match. */

export function clipPublicField(value: unknown, max: number): string {
  return String(value ?? "").trim().slice(0, max);
}

export type PublicStudentMatchBody = {
  ok: true;
};

export const PUBLIC_STUDENT_MATCH_KEYS = ["ok"] as const;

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
  "fullName",
  "givenName",
  "className",
  "studentId",
  "schoolId",
] as const;

export function publicStudentMatchBody(): PublicStudentMatchBody {
  return { ok: true };
}
