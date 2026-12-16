import { AsyncLocalStorage } from "node:async_hooks";

const requestContext = new AsyncLocalStorage<Request>();

/** Browser origins allowed to call Edge Functions. Native apps send no Origin. */
export const ALLOWED_WEB_ORIGINS = [
  "https://mayabela.pages.dev",
  "https://www.mayabela.pages.dev",
  "https://majobridge.com",
  "https://www.majobridge.com",
];

function originAllowed(origin: string): boolean {
  if (!origin) return false;
  if (ALLOWED_WEB_ORIGINS.includes(origin)) return true;
  try {
    const url = new URL(origin);
    const host = url.hostname.toLowerCase();
    if (url.protocol !== "https:") return false;
    if (host === "majobridge.com" || host.endsWith(".majobridge.com")) {
      return true;
    }
    if (host === "mayabela.pages.dev" || host.endsWith(".mayabela.pages.dev")) {
      return true;
    }
    return false;
  } catch {
    return false;
  }
}

export function corsHeaders(req?: Request): Record<string, string> {
  const request = req ?? requestContext.getStore();
  const origin = (request?.headers.get("Origin") || "").trim();
  const headers: Record<string, string> = {
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Access-Control-Allow-Headers":
      "authorization, x-client-info, apikey, content-type, x-supabase-api-version, prefer, accept, x-region",
    Vary: "Origin",
    "X-Content-Type-Options": "nosniff",
    "Cache-Control": "no-store",
    Pragma: "no-cache",
  };
  if (originAllowed(origin)) {
    headers["Access-Control-Allow-Origin"] = origin;
    headers["Access-Control-Allow-Credentials"] = "true";
  }
  return headers;
}

export function jsonResponse(
  body: unknown,
  status = 200,
  req?: Request,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders(req), "Content-Type": "application/json" },
  });
}

export function errorResponse(
  message: string,
  status = 400,
  code?: string,
  req?: Request,
): Response {
  const safeMessage = status >= 500 ? "Request failed." : message;
  const safeCode = status >= 500 ? "failed" : (code ?? "error");
  return jsonResponse({ error: safeMessage, code: safeCode }, status, req);
}

/** Bind CORS to the current request so json/error helpers cannot emit `*`. */
export function serve(
  handler: (req: Request) => Response | Promise<Response>,
): void {
  Deno.serve((req) =>
    requestContext.run(req, () => Promise.resolve(handler(req))),
  );
}
