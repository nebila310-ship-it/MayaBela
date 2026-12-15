import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import { corsHeaders, errorResponse, jsonResponse, serve } from "../_shared/cors.ts";
import {
  sendPlainEmail,
  isMailReady,
  loadMailSecrets,
} from "../_shared/mailer.ts";
import {
  COMPANY,
  DEFAULT_INBOX_WEBAPP_URL,
  PRODUCT,
  SUPPORT_EMAIL,
  SUPPORT_WHATSAPP,
  fetchWithTimeout,
  formSubmitDelivered,
  isInboxWebAppUrl,
  parseInboxWebAppResult,
  type InboxChannelResult,
} from "../_shared/product_support_delivery.ts";
import {
  bindSupportSchool,
  type RegisteredSchool,
  type SupportCaller,
} from "../_shared/product_support_auth.ts";
import {
  adminClient,
  assertNotRateLimited,
  clientIp,
  getDoc,
  upsertDoc,
  PLATFORM_SCHOOL_ID,
} from "../_shared/school_auth.ts";

const REQUEST_TYPES = new Set([
  "Difficulty using the system",
  "Comment / suggestion",
  "Login / access problem",
  "Billing / licence",
  "Feature request",
  "Other",
]);

type SupportSecrets = {
  callmebotApiKey: string;
  whatsappToken: string;
  whatsappPhoneId: string;
  greenApiInstance: string;
  greenApiToken: string;
  textmebotApiKey: string;
  whatsappWebhookUrl: string;
  inboxWebAppUrl: string;
};

type Ticket = {
  ticketId: string;
  submittedAt: string;
  fullName: string;
  role: string;
  phone: string;
  email: string;
  schoolName: string;
  schoolId: string;
  city: string;
  campus: string;
  requestType: string;
  module: string;
  urgency: string;
  summary: string;
  details: string;
  schoolVerified: boolean;
  submittedBy: string;
};

function clip(value: unknown, max: number): string {
  return String(value ?? "").trim().slice(0, max);
}

function pick(a: string, b: string): string {
  return a.trim() ? a.trim() : b.trim();
}

function emptySecrets(): SupportSecrets {
  return {
    callmebotApiKey: "",
    whatsappToken: "",
    whatsappPhoneId: "",
    greenApiInstance: "",
    greenApiToken: "",
    textmebotApiKey: "",
    whatsappWebhookUrl: "",
    inboxWebAppUrl: "",
  };
}

function secretsFromEnv(): SupportSecrets {
  return {
    callmebotApiKey: clip(
      Deno.env.get("CALLMEBOT_APIKEY") || Deno.env.get("CALL_ME_BOT_APIKEY"),
      120,
    ),
    whatsappToken: clip(
      Deno.env.get("WHATSAPP_TOKEN") || Deno.env.get("WHATSAPP_CLOUD_TOKEN"),
      400,
    ),
    whatsappPhoneId: clip(
      Deno.env.get("WHATSAPP_PHONE_ID") ||
        Deno.env.get("WHATSAPP_CLOUD_PHONE_ID"),
      80,
    ),
    greenApiInstance: clip(Deno.env.get("GREEN_API_INSTANCE"), 80),
    greenApiToken: clip(Deno.env.get("GREEN_API_TOKEN"), 120),
    textmebotApiKey: clip(Deno.env.get("TEXTMEBOT_APIKEY"), 120),
    whatsappWebhookUrl: clip(
      Deno.env.get("WHATSAPP_WEBHOOK_URL") ||
        Deno.env.get("PRODUCT_SUPPORT_WHATSAPP_WEBHOOK"),
      400,
    ),
    inboxWebAppUrl: clip(
      Deno.env.get("SUPPORT_INBOX_WEBAPP_URL") ||
        Deno.env.get("PRODUCT_SUPPORT_SHEET_URL") ||
        DEFAULT_INBOX_WEBAPP_URL,
      400,
    ),
  };
}

function secretsFromDoc(doc: Record<string, unknown> | null): SupportSecrets {
  if (!doc) return emptySecrets();
  return {
    callmebotApiKey: clip(
      doc.callmebotApiKey || doc.callMeBotApiKey || doc.callmebot_apikey,
      120,
    ),
    whatsappToken: clip(doc.whatsappToken || doc.whatsappCloudToken, 400),
    whatsappPhoneId: clip(
      doc.whatsappPhoneId || doc.whatsappCloudPhoneId,
      80,
    ),
    greenApiInstance: clip(doc.greenApiInstance, 80),
    greenApiToken: clip(doc.greenApiToken, 120),
    textmebotApiKey: clip(doc.textmebotApiKey, 120),
    whatsappWebhookUrl: clip(
      doc.whatsappWebhookUrl || doc.whatsappWebhook,
      400,
    ),
    inboxWebAppUrl: clip(
      doc.inboxWebAppUrl || doc.sheetWebAppUrl || doc.supportInboxUrl,
      400,
    ),
  };
}

function mergeSecrets(
  primary: SupportSecrets,
  fallback: SupportSecrets,
): SupportSecrets {
  return {
    callmebotApiKey: pick(primary.callmebotApiKey, fallback.callmebotApiKey),
    whatsappToken: pick(primary.whatsappToken, fallback.whatsappToken),
    whatsappPhoneId: pick(primary.whatsappPhoneId, fallback.whatsappPhoneId),
    greenApiInstance: pick(primary.greenApiInstance, fallback.greenApiInstance),
    greenApiToken: pick(primary.greenApiToken, fallback.greenApiToken),
    textmebotApiKey: pick(primary.textmebotApiKey, fallback.textmebotApiKey),
    whatsappWebhookUrl: pick(
      primary.whatsappWebhookUrl,
      fallback.whatsappWebhookUrl,
    ),
    inboxWebAppUrl: pick(primary.inboxWebAppUrl, fallback.inboxWebAppUrl),
  };
}

function newTicketId(at: Date): string {
  const p = (n: number) => String(n).padStart(2, "0");
  return (
    "MBOS-" +
    at.getUTCFullYear() +
    p(at.getUTCMonth() + 1) +
    p(at.getUTCDate()) +
    "-" +
    p(at.getUTCHours()) +
    p(at.getUTCMinutes()) +
    p(at.getUTCSeconds())
  );
}

function parseTicket(body: Record<string, unknown>): Ticket | string {
  if (clip(body.company_website || body.website, 200)) {
    return "honeypot";
  }
  const fullName = clip(body.full_name || body.fullName, 120);
  const role = clip(body.role, 80) || "Other";
  const phone = clip(body.phone, 40);
  const email = clip(body.email, 120);
  const schoolName = clip(body.school_name || body.schoolName, 160);
  const schoolId = clip(body.school_id || body.schoolId, 40);
  const city = clip(body.city, 80);
  const campus = clip(body.campus, 80);
  const requestType = clip(body.request_type || body.requestType, 80);
  const module = clip(body.module, 80) || "Other";
  const urgency = clip(body.urgency, 40) || "Normal";
  const summary = clip(body.summary, 160);
  const details = clip(body.details, 8000);
  if (!fullName) return "Full name is required.";
  if (!phone) return "Phone is required.";
  if (!schoolName) return "School name is required.";
  if (!city) return "City is required.";
  if (!requestType || !REQUEST_TYPES.has(requestType)) {
    return "Request type is required.";
  }
  if (!summary) return "Short title is required.";
  if (!details) return "Details are required.";
  if (email && !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) {
    return "Email is invalid.";
  }
  const at = new Date();
  const incomingId = clip(body.ticket_id || body.ticketId, 32);
  const ticketId = /^MBOS-\d{8}-\d{6}$/.test(incomingId)
    ? incomingId
    : newTicketId(at);
  return {
    ticketId,
    submittedAt: at.toISOString(),
    fullName,
    role,
    phone,
    email,
    schoolName,
    schoolId,
    city,
    campus,
    requestType,
    module,
    urgency,
    summary,
    details,
    schoolVerified: false,
    submittedBy: "",
  };
}

function schoolFromDoc(
  schoolId: string,
  doc: Record<string, unknown> | null,
): RegisteredSchool | null {
  if (!doc) return null;
  const campuses = Array.isArray(doc.campuses)
    ? doc.campuses.map((item) => String(item ?? "").trim()).filter(Boolean)
    : [];
  return {
    id: schoolId,
    name: String(doc.name ?? "").trim(),
    city: String(doc.city ?? "").trim(),
    campuses,
  };
}

async function readSupportCaller(req: Request): Promise<SupportCaller | null> {
  const header = req.headers.get("Authorization") || "";
  const jwt = header.replace(/^Bearer\s+/i, "").trim();
  const anon = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  if (!jwt || (anon && jwt === anon)) return null;
  const url = Deno.env.get("SUPABASE_URL") ?? "";
  if (!url || !anon) return null;
  const authClient = createClient(url, anon, {
    global: { headers: { Authorization: `Bearer ${jwt}` } },
  });
  const { data, error } = await authClient.auth.getUser(jwt);
  if (error || !data.user) return null;
  const meta = (data.user.app_metadata || {}) as Record<string, unknown>;
  return {
    userId: data.user.id,
    username: String(meta.username || meta.userName || data.user.email || "")
      .trim(),
    role: String(meta.role || "").trim(),
    schoolId: String(meta.schoolId || meta.school_id || "").trim().toUpperCase(),
  };
}

function ticketSubject(ticket: Ticket): string {
  return `[${PRODUCT}] ${ticket.requestType} — ${ticket.schoolName} — ${ticket.fullName}`;
}

function ticketBody(ticket: Ticket): string {
  return [
    `${PRODUCT} support ticket`,
    COMPANY,
    "",
    `Ticket: ${ticket.ticketId}`,
    `Submitted: ${ticket.submittedAt}`,
    "",
    "WHO FILLED THIS FORM",
    `Name: ${ticket.fullName}`,
    `Role: ${ticket.role}`,
    `Phone: ${ticket.phone}`,
    `Email: ${ticket.email || "—"}`,
    "",
    "SCHOOL",
    ticket.schoolVerified
      ? "School identity: verified from the signed-in account"
      : "School identity: not verified — sender is not signed in",
    `Signed in as: ${ticket.submittedBy || "—"}`,
    `School name: ${ticket.schoolName}`,
    `School ID: ${ticket.schoolVerified ? ticket.schoolId || "—" : "not verified"}`,
    `City / region: ${ticket.city}`,
    `Campus: ${ticket.campus || "—"}`,
    "",
    "REQUEST",
    `Type: ${ticket.requestType}`,
    `Module: ${ticket.module}`,
    `Urgency: ${ticket.urgency}`,
    `Title: ${ticket.summary}`,
    "",
    "Details:",
    ticket.details,
  ].join("\n");
}

function looksSuccessful(status: number, body: string): boolean {
  if (status < 200 || status >= 300) return false;
  const lower = body.toLowerCase();
  if (
    lower.includes("error") &&
    (lower.includes("invalid") ||
      lower.includes("unauthorized") ||
      lower.includes("apikey") ||
      lower.includes("forbidden"))
  ) {
    return false;
  }
  return true;
}

function inboxPayload(ticket: Ticket, text: string): Record<string, string> {
  return {
    ticketId: ticket.ticketId,
    ticket_id: ticket.ticketId,
    submittedAt: ticket.submittedAt,
    submitted_at: ticket.submittedAt,
    fullName: ticket.fullName,
    full_name: ticket.fullName,
    role: ticket.role,
    phone: ticket.phone,
    email: ticket.email,
    schoolName: ticket.schoolName,
    school_name: ticket.schoolName,
    schoolId: ticket.schoolId,
    school_id: ticket.schoolId,
    schoolVerified: ticket.schoolVerified ? "true" : "false",
    school_verified: ticket.schoolVerified ? "true" : "false",
    submittedBy: ticket.submittedBy,
    submitted_by: ticket.submittedBy,
    city: ticket.city,
    campus: ticket.campus,
    requestType: ticket.requestType,
    request_type: ticket.requestType,
    module: ticket.module,
    urgency: ticket.urgency,
    summary: ticket.summary,
    details: ticket.details,
    product: PRODUCT,
    company: COMPANY,
    message: text,
  };
}

async function sendViaInboxWebApp(
  url: string,
  ticket: Ticket,
  text: string,
): Promise<InboxChannelResult> {
  const empty = { email: false, whatsapp: false, sheet: false };
  if (!isInboxWebAppUrl(url)) return empty;
  try {
    const res = await fetchWithTimeout(
      url,
      {
        method: "POST",
        headers: {
          "Content-Type": "text/plain;charset=utf-8",
          Accept: "application/json",
        },
        body: JSON.stringify(inboxPayload(ticket, text)),
        redirect: "follow",
      },
      15000,
    );
    const body = await res.text();
    const parsed = parseInboxWebAppResult(res.status, body);
    if (!parsed.email && !parsed.sheet) {
      console.error("inbox webapp failed", res.status, body.slice(0, 400));
    }
    return parsed;
  } catch (e) {
    console.error("inbox webapp error", e);
    return empty;
  }
}

async function sendViaFormSubmit(ticket: Ticket, text: string): Promise<boolean> {
  try {
    const res = await fetchWithTimeout(
      `https://formsubmit.co/ajax/${SUPPORT_EMAIL}`,
      {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          Accept: "application/json",
          "User-Agent": "MajoBridge-Smart-OS-Support/1.0",
        },
        body: JSON.stringify({
          _subject: ticketSubject(ticket),
          _template: "box",
          _captcha: "false",
          _replyto: ticket.email || SUPPORT_EMAIL,
          ticket_id: ticket.ticketId,
          full_name: ticket.fullName,
          role: ticket.role,
          phone: ticket.phone,
          email: ticket.email,
          school_name: ticket.schoolName,
          school_id: ticket.schoolId,
          city: ticket.city,
          campus: ticket.campus,
          request_type: ticket.requestType,
          module: ticket.module,
          urgency: ticket.urgency,
          summary: ticket.summary,
          details: ticket.details,
          product: PRODUCT,
          company: COMPANY,
          message: text,
        }),
      },
      8000,
    );
    const body = await res.text();
    const type = res.headers.get("content-type") || "";
    if (!formSubmitDelivered(res.status, type, body)) {
      console.error("formsubmit failed", res.status, body.slice(0, 400));
      return false;
    }
    return true;
  } catch (e) {
    console.error("formsubmit error", e);
    return false;
  }
}

async function sendEmailFallback(ticket: Ticket, text: string): Promise<boolean> {
  const results = await Promise.allSettled([
    sendViaFormSubmit(ticket, text),
    (async () => {
      const sb = adminClient();
      const mail = await loadMailSecrets(sb);
      if (!isMailReady(mail)) return false;
      await sendPlainEmail(
        {
          to: SUPPORT_EMAIL,
          subject: ticketSubject(ticket),
          text,
        },
        mail,
      );
      return true;
    })(),
  ]);
  return results.some((r) => r.status === "fulfilled" && r.value === true);
}

async function sendWhatsApp(
  ticket: Ticket,
  text: string,
  secrets: SupportSecrets,
): Promise<boolean> {
  const attempts: Array<() => Promise<boolean>> = [];

  if (secrets.callmebotApiKey) {
    attempts.push(async () => {
      const url = new URL("https://api.callmebot.com/whatsapp.php");
      url.searchParams.set("phone", `+${SUPPORT_WHATSAPP}`);
      url.searchParams.set("apikey", secrets.callmebotApiKey);
      url.searchParams.set("text", text);
      const res = await fetch(url.toString(), {
        headers: { "User-Agent": "MajoBridge-Smart-OS-Support/1.0" },
      });
      const body = await res.text();
      const ok = looksSuccessful(res.status, body) &&
        /queued|success|sent|ok/i.test(body);
      if (!ok) console.error("callmebot failed", res.status, body.slice(0, 400));
      return ok;
    });
  }

  if (secrets.whatsappToken && secrets.whatsappPhoneId) {
    attempts.push(async () => {
      const res = await fetch(
        `https://graph.facebook.com/v21.0/${secrets.whatsappPhoneId}/messages`,
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${secrets.whatsappToken}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            messaging_product: "whatsapp",
            to: SUPPORT_WHATSAPP,
            type: "text",
            text: { body: text.slice(0, 4096), preview_url: false },
          }),
        },
      );
      const body = await res.text();
      const ok = looksSuccessful(res.status, body);
      if (!ok) {
        console.error("whatsapp cloud failed", res.status, body.slice(0, 400));
      }
      return ok;
    });
  }

  if (secrets.greenApiInstance && secrets.greenApiToken) {
    attempts.push(async () => {
      const res = await fetch(
        `https://api.green-api.com/waInstance${secrets.greenApiInstance}/sendMessage/${secrets.greenApiToken}`,
        {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({
            chatId: `${SUPPORT_WHATSAPP}@c.us`,
            message: text,
          }),
        },
      );
      const body = await res.text();
      const ok = looksSuccessful(res.status, body);
      if (!ok) console.error("green-api failed", res.status, body.slice(0, 400));
      return ok;
    });
  }

  if (secrets.textmebotApiKey) {
    attempts.push(async () => {
      const url = new URL("https://api.textmebot.com/send.php");
      url.searchParams.set("recipient", `+${SUPPORT_WHATSAPP}`);
      url.searchParams.set("apikey", secrets.textmebotApiKey);
      url.searchParams.set("text", text);
      const res = await fetch(url.toString(), {
        headers: { "User-Agent": "MajoBridge-Smart-OS-Support/1.0" },
      });
      const body = await res.text();
      const ok = looksSuccessful(res.status, body);
      if (!ok) console.error("textmebot failed", res.status, body.slice(0, 400));
      return ok;
    });
  }

  if (
    secrets.whatsappWebhookUrl &&
    /^https:\/\//i.test(secrets.whatsappWebhookUrl)
  ) {
    attempts.push(async () => {
      const res = await fetch(secrets.whatsappWebhookUrl, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({
          channel: "whatsapp",
          to: `+${SUPPORT_WHATSAPP}`,
          ticket_id: ticket.ticketId,
          subject: ticketSubject(ticket),
          text,
        }),
      });
      const body = await res.text();
      const ok = looksSuccessful(res.status, body);
      if (!ok) {
        console.error("whatsapp webhook failed", res.status, body.slice(0, 400));
      }
      return ok;
    });
  }

  if (attempts.length === 0) {
    console.error("whatsapp_not_configured");
    return false;
  }

  const results = await Promise.allSettled(attempts.map((fn) => fn()));
  return results.some((r) => r.status === "fulfilled" && r.value === true);
}

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }
  if (req.method !== "POST") {
    return errorResponse("Method not allowed.", 405, "method");
  }
  try {
    const raw = await req.json().catch(() => ({}));
    const parsed = parseTicket(
      raw && typeof raw === "object" ? raw as Record<string, unknown> : {},
    );
    if (parsed === "honeypot") {
      return jsonResponse({
        ok: true,
        ticket_id: newTicketId(new Date()),
        email: true,
        whatsapp: true,
      });
    }
    if (typeof parsed === "string") {
      return errorResponse(parsed, 400, "invalid");
    }
    const ticket = parsed;
    const sb = adminClient();
    const ip = clientIp(req);
    await assertNotRateLimited(sb, `product_support_${ip}`, 12, 15 * 60 * 1000);

    const caller = await readSupportCaller(req);
    const schoolDoc = caller?.schoolId
      ? await getDoc(sb, "school_registry", caller.schoolId, caller.schoolId)
      : null;
    const bound = bindSupportSchool({
      requestType: ticket.requestType,
      claimedSchoolId: ticket.schoolId,
      claimedSchoolName: ticket.schoolName,
      claimedCity: ticket.city,
      claimedCampus: ticket.campus,
      caller,
      school: schoolFromDoc(caller?.schoolId || "", schoolDoc),
    });
    if ("error" in bound) {
      return errorResponse(bound.error, bound.status, "denied");
    }
    ticket.schoolId = bound.schoolId;
    ticket.schoolName = bound.schoolName;
    ticket.city = bound.city;
    ticket.campus = bound.campus;
    ticket.schoolVerified = bound.schoolVerified;
    ticket.submittedBy = bound.submittedBy;

    const text = ticketBody(ticket);
    const envSecrets = secretsFromEnv();
    const doc = await getDoc(
      sb,
      "platform_secrets",
      "product_support",
      PLATFORM_SCHOOL_ID,
    );
    const secrets = mergeSecrets(envSecrets, secretsFromDoc(doc));

    const inbox = await sendViaInboxWebApp(
      secrets.inboxWebAppUrl,
      ticket,
      text,
    );
    const [emailFallback, whatsappFallback] = await Promise.all([
      inbox.email ? Promise.resolve(true) : sendEmailFallback(ticket, text),
      inbox.whatsapp ? Promise.resolve(true) : sendWhatsApp(ticket, text, secrets),
    ]);
    const email = inbox.email || emailFallback;
    const whatsapp = inbox.whatsapp || whatsappFallback;

    try {
      await upsertDoc(
        sb,
        "product_support_tickets",
        ticket.ticketId,
        {
          ...ticket,
          emailDelivered: email,
          whatsappDelivered: whatsapp,
          sheetDelivered: inbox.sheet,
          product: PRODUCT,
          company: COMPANY,
        },
        PLATFORM_SCHOOL_ID,
      );
    } catch (persistErr) {
      console.error("support ticket persist failed", persistErr);
    }

    if (email) {
      return jsonResponse({
        ok: true,
        ticket_id: ticket.ticketId,
        email: true,
        whatsapp,
        sheet: inbox.sheet,
      });
    }
    return jsonResponse(
      {
        ok: false,
        ticket_id: ticket.ticketId,
        email,
        whatsapp,
        sheet: inbox.sheet,
      },
      502,
    );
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
    return errorResponse("Could not submit the form.", 500, "invalid");
  }
});
