import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import {
  corsHeaders,
  errorResponse,
  jsonResponse,
  serve,
} from "../_shared/cors.ts";
import {
  adminClient,
  classTimetableDocId,
  teacherMayPublishClassTimetable,
  upsertDoc,
} from "../_shared/school_auth.ts";

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }
  try {
    const authHeader = req.headers.get("Authorization") || "";
    const jwt = authHeader.replace(/^Bearer\s+/i, "").trim();
    if (!jwt) {
      return errorResponse("Sign in required.", 401, "unauthenticated");
    }
    const userClient = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: authHeader } } },
    );
    const { data: userData, error: userErr } = await userClient.auth.getUser(
      jwt,
    );
    const user = userData.user;
    if (!user) {
      return errorResponse(
        `School sign-in required${userErr ? `: ${userErr.message}` : ""}.`,
        401,
        "unauthenticated",
      );
    }

    const body = await req.json();
    const meta: Record<string, unknown> = {
      ...((user.app_metadata || {}) as Record<string, unknown>),
      phone: user.phone ||
        (user.user_metadata as Record<string, unknown> | undefined)?.phone,
    };
    const schoolId = String(body?.schoolId || meta.schoolId || "")
      .trim()
      .toUpperCase();
    const callerSchool = String(meta.schoolId || meta.school_id || "")
      .trim()
      .toUpperCase();
    const record = (body?.record && typeof body.record === "object")
      ? { ...(body.record as Record<string, unknown>) }
      : null;
    const className = String(record?.className || "").trim();
    if (!schoolId || !record || !className) {
      return errorResponse(
        "schoolId, record, and className are required.",
        400,
        "invalid",
      );
    }
    if (!callerSchool || callerSchool !== schoolId) {
      return errorResponse("School mismatch.", 403, "denied");
    }

    const admin = adminClient();
    const allowed = await teacherMayPublishClassTimetable(
      admin,
      meta,
      className,
      schoolId,
    );
    if (!allowed) {
      return errorResponse(
        "Not allowed to publish this class timetable.",
        403,
        "denied",
      );
    }

    const docId = String(body?.docId || classTimetableDocId(className)).trim() ||
      classTimetableDocId(className);
    record.schoolId = schoolId;
    record.className = className;
    record.updatedAt = new Date().toISOString();
    await upsertDoc(admin, "class_timetables", docId, record, schoolId);
    return jsonResponse({ ok: true, docId });
  } catch (e) {
    return errorResponse(
      e instanceof Error ? e.message : "Request failed.",
      500,
      "failed",
    );
  }
});
