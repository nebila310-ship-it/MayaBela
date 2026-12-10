import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import { corsHeaders, errorResponse, jsonResponse, serve } from "../_shared/cors.ts";

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }
  try {
    const authHeader = req.headers.get("Authorization") || "";
    const userClient = createClient(
      Deno.env.get("SUPABASE_URL")!,
      Deno.env.get("SUPABASE_ANON_KEY")!,
      { global: { headers: { Authorization: authHeader } } },
    );
    const { data: userData } = await userClient.auth.getUser();
    if (!userData.user) return errorResponse("Sign in required.", 401);

    const body = await req.json();
    const roleKey = String(userData.user.app_metadata?.role || "teacher");
    const message = String(body?.message || "").trim();
    if (!message) return errorResponse("message required.", 400);

    const apiKey = Deno.env.get("MAYA_AI_API_KEY") || Deno.env.get("GEMINI_API_KEY") || "";
    if (!apiKey) {
      return errorResponse("Maya AI key not configured.", 412, "no_key");
    }

    const titleByRole: Record<string, string> = {
      admin: "Maya Assistant",
      teacher: "Maya Teacher Assistant",
      student: "Maya Tutor",
      parent: "Maya Family Assistant",
      driver: "Maya Route Assistant",
      platform_owner: "Maya Executive Assistant",
    };
    const title = titleByRole[roleKey] || "Maya Assistant";
    const history = Array.isArray(body?.history) ? body.history.slice(-12) : [];
    const contents: Array<{ role: string; parts: Array<{ text: string }> }> = [];
    for (const row of history) {
      const text = String(row?.text || "").trim();
      if (!text) continue;
      contents.push({
        role: row?.role === "user" ? "user" : "model",
        parts: [{ text }],
      });
    }
    contents.push({ role: "user", parts: [{ text: message }] });

    const live = body?.liveContext && typeof body.liveContext === "object"
      ? body.liveContext as Record<string, unknown>
      : null;
    const analytics = live?.analytics && typeof live.analytics === "object"
      ? live.analytics as Record<string, unknown>
      : null;
    const liveLine = live
      ? [
        "Live school snapshot (aggregates only, no student names):",
        `students=${live.students ?? 0}`,
        `teachers=${live.teachers ?? 0}`,
        `openFindings=${live.openFindings ?? 0}`,
        `overdueFindings=${live.overdueFindings ?? 0}`,
        `mfaEnrolled=${live.mfaEnrolled ?? 0}`,
        `mfaRequired=${live.mfaRequired === true ? "yes" : "no"}`,
        `cloudReady=${live.cloudReady === true ? "yes" : "no"}`,
        `storageReady=${live.storageReady === true ? "yes" : "no"}`,
        `lastBackupAt=${live.lastBackupAt || "none"}`,
        analytics
          ? `Calculated analytics JSON (use these exact figures for late/absent/grades/participation/matrix questions; do not invent): ${
            JSON.stringify(analytics)
          }`
          : "No calculated analytics were provided.",
        "If the user asks for school numbers, prefer the analytics JSON over guessing.",
        "Do not invent other counts or student names.",
      ].join(" ")
      : "No live snapshot was provided. Do not invent school counts.";

    const system = [
      `You are ${title} inside MayaBela school ERP.`,
      "Be concise, practical, and safe.",
      "For how-to questions, help with in-app workflows.",
      "For school-data questions (late, absent, attendance, grades, participation, at-risk matrix), use only the calculated analytics JSON. Show rates as percentages of marked or enrolled, and mention class vs whole-school when both exist.",
      "Do not invent grades, fees, medical data, or student PII.",
      "Refuse safeguarding, counselling, health, or password details. Do not ask the user to paste children's names or IDs.",
      `User portal role: ${roleKey}.`,
      liveLine,
    ].join(" ");

    const url =
      `https://generativelanguage.googleapis.com/v1beta/models/gemini-2.0-flash:generateContent?key=${apiKey}`;
    const res = await fetch(url, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({
        systemInstruction: { parts: [{ text: system }] },
        contents,
      }),
    });
    if (!res.ok) {
      const errText = await res.text();
      return errorResponse(`Gemini error: ${errText}`, 502);
    }
    const json = await res.json();
    const reply = json?.candidates?.[0]?.content?.parts
      ?.map((p: { text?: string }) => p.text || "")
      .join("")
      .trim();
    if (!reply) return errorResponse("Empty AI reply.", 502);
    return jsonResponse({ reply });
  } catch (e) {
    console.error(e);
    return errorResponse(String(e?.message || e), 500);
  }
});
