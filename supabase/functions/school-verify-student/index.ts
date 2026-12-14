import { corsHeaders, errorResponse, jsonResponse, serve } from "../_shared/cors.ts";
import {
  adminClient,
  assertNotRateLimited,
  calendarDateIso,
  clientIp,
  findStudentRegistryRecord,
  getDoc,
  sameCalendarDay,
} from "../_shared/school_auth.ts";
import {
  clipPublicField,
  publicStudentMatchBody,
} from "../_shared/public_student_match.ts";

/**
 * Public parent-link check: school + student id + date of birth.
 * No JWT — parents open the invite on a new phone with an empty roster.
 * Returns a confirmation label only (given name + class). Never parent or
 * guardian contacts, medical notes, or the rest of the student row.
 */
serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }
  try {
    const body = await req.json().catch(() => ({}));
    const schoolId = clipPublicField(body?.schoolId, 24).toUpperCase();
    const studentId = clipPublicField(body?.studentId, 24).toUpperCase();
    const dobIso = calendarDateIso(body?.dateOfBirth);
    if (!schoolId || schoolId.length < 3 || !studentId || !dobIso) {
      return errorResponse(
        "School ID, student ID, and date of birth are required.",
        400,
        "invalid",
      );
    }

    const sb = adminClient();
    const ip = clientIp(req);
    await assertNotRateLimited(
      sb,
      `public_verify_student_${ip}`,
      8,
      15 * 60 * 1000,
    );

    const school = await getDoc(sb, "school_registry", schoolId, schoolId) ||
      await getDoc(sb, "school_registry", schoolId);
    if (!school) {
      return errorResponse("Student not found.", 404, "not_found");
    }

    const found = await findStudentRegistryRecord(sb, studentId, schoolId);
    const student = found?.data;
    const active = student?.isActive !== false;
    if (!student || !active || !sameCalendarDay(student.dateOfBirth, dobIso)) {
      return errorResponse("Student not found.", 404, "not_found");
    }

    const resolvedId = String(found?.id || student.studentId || studentId)
      .trim()
      .toUpperCase();
    const payload = publicStudentMatchBody({
      schoolId,
      studentId: resolvedId,
      fullName: student.fullName,
      className: student.className,
    });
    if (!payload.givenName) {
      return errorResponse("Student not found.", 404, "not_found");
    }
    return jsonResponse(payload);
  } catch (e) {
    const msg = String((e as Error)?.message || e);
    if (msg.includes("rate_limited")) {
      return errorResponse(
        "Too many attempts. Try again later.",
        429,
        "rate_limited",
      );
    }
    console.error(e);
    return errorResponse(msg, 500, "invalid");
  }
});
