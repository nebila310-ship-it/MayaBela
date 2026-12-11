// send-push: fans an app_notifications row out to device FCM tokens.
//
// Triggered by a database trigger (pg_net) whenever a notification document
// is inserted into app_documents. Authenticated with the PUSH_TRIGGER_SECRET
// header rather than a user JWT. The function re-reads the notification row
// itself, so a forged request can only re-send content that actually exists.
//
// Secrets required:
//   FCM_SERVICE_ACCOUNT_B64 - base64 of the Firebase service account JSON
//   PUSH_TRIGGER_SECRET     - shared secret checked against x-push-secret
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import { corsHeaders, errorResponse, jsonResponse, serve } from "../_shared/cors.ts";
import {
  filterPushCandidates,
  mergeAccountOntoCandidate,
  mergeTeacherOntoCandidate,
  parsePushCandidate,
  parsePushNotice,
} from "../_shared/push_audience.ts";

function adminClient() {
  return createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { autoRefreshToken: false, persistSession: false } },
  );
}

function b64urlBytes(bytes: ArrayBuffer): string {
  return btoa(String.fromCharCode(...new Uint8Array(bytes)))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function b64url(text: string): string {
  return btoa(unescape(encodeURIComponent(text)))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToDer(pem: string): ArrayBuffer {
  const body = pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const raw = atob(body);
  const bytes = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
  return bytes.buffer;
}

let cachedToken: { token: string; exp: number } | null = null;

async function fcmAccessToken(sa: { client_email: string; private_key: string }): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.exp > now + 60) return cachedToken.token;

  const unsigned = `${b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }))}.${
    b64url(JSON.stringify({
      iss: sa.client_email,
      scope: "https://www.googleapis.com/auth/firebase.messaging",
      aud: "https://oauth2.googleapis.com/token",
      iat: now,
      exp: now + 3600,
    }))
  }`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToDer(sa.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsigned),
  );
  const jwt = `${unsigned}.${b64urlBytes(sig)}`;

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: `grant_type=${encodeURIComponent("urn:ietf:params:oauth:grant-type:jwt-bearer")}&assertion=${jwt}`,
  });
  const body = await res.json();
  if (!body.access_token) throw new Error(`token exchange failed: ${JSON.stringify(body)}`);
  cachedToken = { token: body.access_token, exp: now + 3300 };
  return body.access_token;
}

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }
  try {
    const secret = Deno.env.get("PUSH_TRIGGER_SECRET") || "";
    if (!secret || req.headers.get("x-push-secret") !== secret) {
      return errorResponse("Unauthorized.", 401, "denied");
    }

    const { doc_id } = await req.json();
    if (!doc_id) return errorResponse("doc_id required.", 400, "invalid");

    const sb = adminClient();
    const { data: row } = await sb
      .from("app_documents")
      .select("school_id,data")
      .eq("collection", "app_notifications")
      .eq("doc_id", doc_id)
      .maybeSingle();
    if (!row) return errorResponse("Notification not found.", 404, "not_found");

    const n = row.data as Record<string, unknown>;
    const schoolId = String(row.school_id || n.schoolId || "").trim().toUpperCase();
    const title = String(n.title || "MayaBela");
    const body = String(n.body || "");
    if (!schoolId) return jsonResponse({ ok: true, sent: 0, reason: "no school" });

    const notice = parsePushNotice(n);
    const { data: tokenRows } = await sb
      .from("app_documents")
      .select("doc_id,data")
      .eq("collection", "fcm_tokens")
      .eq("school_id", schoolId);
    let candidates = (tokenRows || []).map((t) =>
      parsePushCandidate(String(t.doc_id), (t.data || {}) as Record<string, unknown>)
    ).filter((t) => t.token);

    const needsAccount =
      Boolean(notice.recipientStaffRole) ||
      Boolean(notice.recipientStaffId) ||
      notice.recipientRole === "parent" ||
      notice.recipientRole === "student" ||
      (notice.recipientRole === "teacher" && Boolean(notice.targetClassName)) ||
      candidates.some((c) =>
        !c.staffRoles.length ||
        !c.assignedClassNames.length ||
        !c.linkedStudentIds.length ||
        !c.linkedTeacherId
      );
    if (needsAccount) {
      const { data: accountRows } = await sb
        .from("app_documents")
        .select("doc_id,data")
        .eq("collection", "app_auth_accounts")
        .eq("school_id", schoolId);
      const accountByUser = new Map(
        (accountRows || []).map((a) => {
          const d = (a.data || {}) as Record<string, unknown>;
          const uname = String(d.username || a.doc_id).trim().toLowerCase();
          return [uname, d] as const;
        }),
      );
      candidates = candidates.map((c) =>
        mergeAccountOntoCandidate(c, accountByUser.get(c.username))
      );
    }

    if (notice.recipientRole === "teacher" && notice.targetClassName) {
      const { data: teachers } = await sb
        .from("app_documents")
        .select("doc_id,data")
        .eq("collection", "teacher_registry")
        .eq("school_id", schoolId);
      const byUsername = new Map<string, Record<string, unknown>>();
      const byTeacherId = new Map<string, Record<string, unknown>>();
      for (const row of teachers || []) {
        const d = (row.data || {}) as Record<string, unknown>;
        const login = String(d.loginUsername || "").trim().toLowerCase();
        const teacherId = String(d.teacherId || row.doc_id || "").trim().toUpperCase();
        if (login) byUsername.set(login, d);
        if (teacherId) byTeacherId.set(teacherId, d);
      }
      candidates = candidates.map((c) =>
        mergeTeacherOntoCandidate(
          c,
          byUsername.get(c.username) ||
            byTeacherId.get(c.linkedTeacherId.trim().toUpperCase()),
        )
      );
    }

    let studentClassById: Record<string, string> = {};
    if (
      (notice.recipientRole === "parent" || notice.recipientRole === "student") &&
      notice.targetClassName
    ) {
      const { data: students } = await sb
        .from("app_documents")
        .select("doc_id,data")
        .eq("collection", "student_registry")
        .eq("school_id", schoolId);
      for (const s of students || []) {
        const className = String(
          ((s.data || {}) as Record<string, unknown>).className || "",
        ).trim();
        if (!className) continue;
        const id = String(s.doc_id || "").trim().toUpperCase();
        if (id) studentClassById[id] = className;
      }
    }

    candidates = filterPushCandidates(notice, candidates, {
      schoolId,
      studentClassById,
    });

    if (candidates.length === 0) {
      return jsonResponse({ ok: true, sent: 0 });
    }

    const sa = JSON.parse(atob(Deno.env.get("FCM_SERVICE_ACCOUNT_B64") || ""));
    const accessToken = await fcmAccessToken(sa);
    const endpoint = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;

    let sent = 0;
    const staleDocs: string[] = [];
    await Promise.all(candidates.map(async (c) => {
      const res = await fetch(endpoint, {
        method: "POST",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          message: {
            token: c.token,
            notification: { title, body },
            data: {
              type: String(n.type || "general"),
              notificationId: doc_id,
            },
            android: { priority: "HIGH" },
          },
        }),
      });
      if (res.ok) {
        sent++;
        return;
      }
      const err = await res.json().catch(() => ({}));
      const code = err?.error?.details?.[0]?.errorCode || err?.error?.status || "";
      if (code === "UNREGISTERED" || code === "NOT_FOUND" || res.status === 404) {
        staleDocs.push(c.docId);
      } else {
        console.error(`FCM send failed (${res.status}): ${JSON.stringify(err).slice(0, 300)}`);
      }
    }));

    // Prune tokens for uninstalled/expired devices.
    if (staleDocs.length > 0) {
      await sb.from("app_documents")
        .delete()
        .eq("collection", "fcm_tokens")
        .in("doc_id", staleDocs);
    }

    return jsonResponse({ ok: true, sent, pruned: staleDocs.length });
  } catch (e) {
    console.error(e);
    return errorResponse(String(e?.message || e), 500);
  }
});
