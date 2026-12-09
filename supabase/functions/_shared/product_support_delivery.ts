/** Delivery checks for MajoBridge Smart OS support tickets. */

export const SUPPORT_EMAIL = "majobridgetech@gmail.com";
export const SUPPORT_WHATSAPP = "251911646444";
export const PRODUCT = "MajoBridge Smart OS";
export const COMPANY = "Majo Bridge Technologies";
export const DEFAULT_INBOX_WEBAPP_URL =
  "https://script.google.com/macros/s/AKfycbwjAvAtsCzteBTnXoYLe3GlFXSFAL_9z1EuZ-eQM0TvaIm1T77PKFxPmE3-Diicpds/exec";

export type InboxChannelResult = {
  email: boolean;
  whatsapp: boolean;
  sheet: boolean;
};

export function isHtmlOrChallengeBody(body: string): boolean {
  const lower = body.toLowerCase();
  return (
    lower.includes("<html") ||
    lower.includes("<!doctype") ||
    lower.includes("just a moment") ||
    lower.includes("cf-mitigated") ||
    lower.includes("checking your browser")
  );
}

export function isInboxWebAppUrl(url: string): boolean {
  const trimmed = url.trim();
  if (!trimmed) return false;
  try {
    const parsed = new URL(trimmed);
    if (parsed.protocol !== "https:") return false;
    const host = parsed.hostname.toLowerCase();
    if (host !== "script.google.com") return false;
    return parsed.pathname.includes("/macros/s/") &&
      parsed.pathname.endsWith("/exec");
  } catch {
    return false;
  }
}

export function formSubmitDelivered(
  status: number,
  contentType: string,
  body: string,
): boolean {
  if (status < 200 || status >= 300) return false;
  if (isHtmlOrChallengeBody(body)) return false;
  const type = contentType.toLowerCase();
  if (!type.includes("json") && !body.trim().startsWith("{")) return false;
  const lower = body.toLowerCase();
  if (
    lower.includes("activate") ||
    lower.includes("confirm your email") ||
    lower.includes("not activated")
  ) {
    return false;
  }
  try {
    const parsed = JSON.parse(body) as Record<string, unknown>;
    const success = parsed.success;
    return success === true || success === "true";
  } catch {
    return false;
  }
}

export function parseInboxWebAppResult(
  status: number,
  body: string,
): InboxChannelResult {
  const empty = { email: false, whatsapp: false, sheet: false };
  if (status < 200 || status >= 300) return empty;
  if (isHtmlOrChallengeBody(body)) return empty;
  try {
    const parsed = JSON.parse(body) as Record<string, unknown>;
    const ok = parsed.ok === true || parsed.ok === "true";
    if (!ok) return empty;
    return {
      email: parsed.email === true || parsed.email === "true",
      whatsapp: parsed.whatsapp === true || parsed.whatsapp === "true",
      sheet: parsed.sheet === true || parsed.sheet === "true",
    };
  } catch {
    return empty;
  }
}

export async function fetchWithTimeout(
  url: string,
  init: RequestInit,
  ms: number,
): Promise<Response> {
  const controller = new AbortController();
  const timer = setTimeout(() => controller.abort(), ms);
  try {
    return await fetch(url, { ...init, signal: controller.signal });
  } finally {
    clearTimeout(timer);
  }
}
