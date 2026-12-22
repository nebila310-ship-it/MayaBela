/**
 * Cloudflare Pages worker for the MayaBela / MajoBridge portal.
 *
 * 1. Test 33 — drop Cloudflare Pages' default wildcard CORS header
 *    on static HTML/JS. The login page is first-party; it is not a public
 *    CORS resource. Same-origin session API may echo the request Origin.
 * 2. Test 22 — keep the Supabase refresh token in an HttpOnly `__Host-`
 *    cookie instead of `localStorage`. The Flutter web client reads a
 *    short-lived session JSON from `/api/session` into memory only.
 */

const SUPABASE_URL = "https://hwkiihonthueadbhcvfi.supabase.co";
const SUPABASE_ANON_KEY =
  "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Imh3a2lpaG9udGh1ZWFkYmhjdmZpIiwicm9sZSI6ImFub24iLCJpYXQiOjE3ODUxNjI4MzcsImV4cCI6MjEwMDczODgzN30.eD6RjusSvYm-3vm4QDiiRtEAihmFvznf5ZkeumJDGdY";

const COOKIE_NAME = "__Host-mb-rt";
const MAX_TOKEN_LEN = 2048;
const UNSAFE_TOKEN_RE = /[\s,;"]/;

function requestOrigin(request) {
  try {
    return new URL(request.url).origin;
  } catch {
    return "";
  }
}

function headerOrigin(request) {
  return (request.headers.get("Origin") || "").trim();
}

function isSameOrigin(request) {
  const origin = headerOrigin(request);
  if (!origin) return true;
  return origin === requestOrigin(request);
}

function jsonHeaders(request, extra) {
  const headers = {
    "Content-Type": "application/json",
    "X-Content-Type-Options": "nosniff",
    "Cache-Control": "private, no-store",
    Vary: "Origin",
    ...(extra || {}),
  };
  const origin = headerOrigin(request);
  if (origin && origin === requestOrigin(request)) {
    headers["Access-Control-Allow-Origin"] = origin;
    headers["Access-Control-Allow-Credentials"] = "true";
    headers["Access-Control-Allow-Methods"] = "GET, POST, DELETE, OPTIONS";
    headers["Access-Control-Allow-Headers"] = "content-type, accept";
  }
  return headers;
}

function jsonResponse(request, body, status, extraHeaders) {
  return new Response(JSON.stringify(body), {
    status,
    headers: jsonHeaders(request, extraHeaders),
  });
}

function readCookie(request, name) {
  const raw = request.headers.get("Cookie") || "";
  for (const part of raw.split(";")) {
    const trimmed = part.trim();
    const eq = trimmed.indexOf("=");
    if (eq < 0) continue;
    if (trimmed.slice(0, eq) !== name) continue;
    try {
      return decodeURIComponent(trimmed.slice(eq + 1));
    } catch {
      return "";
    }
  }
  return "";
}

function isSafeRefreshToken(token) {
  return (
    typeof token === "string" &&
    token.length >= 8 &&
    token.length <= MAX_TOKEN_LEN &&
    !UNSAFE_TOKEN_RE.test(token)
  );
}

function cookieHeader(token) {
  return `${COOKIE_NAME}=${encodeURIComponent(token)}; Path=/; Secure; HttpOnly; SameSite=Strict; Max-Age=604800`;
}

function clearCookieHeader() {
  return `${COOKIE_NAME}=; Path=/; Secure; HttpOnly; SameSite=Strict; Max-Age=0`;
}

function stripWildcardCors(response) {
  const headers = new Headers(response.headers);
  headers.delete("Access-Control-Allow-Origin");
  headers.delete("Access-Control-Allow-Credentials");
  return new Response(response.body, {
    status: response.status,
    statusText: response.statusText,
    headers,
  });
}

function apexToWwwRedirect(request) {
  let url;
  try {
    url = new URL(request.url);
  } catch {
    return null;
  }
  // Host-only `__Host-` cookies do not follow www ↔ apex. Keep school
  // subdomains (fnote-raey.majobridge.com) and Pages previews untouched.
  if (url.hostname.toLowerCase() !== "majobridge.com") return null;
  url.hostname = "www.majobridge.com";
  const status =
    request.method === "GET" || request.method === "HEAD" ? 301 : 308;
  return Response.redirect(url.toString(), status);
}

async function refreshSupabaseSession(refreshToken) {
  const controller = new AbortController();
  // East Africa → us-east-2 Auth often exceeds 4s. Stay under Pages' 30s.
  const timer = setTimeout(() => controller.abort(), 10000);
  try {
    const res = await fetch(
      `${SUPABASE_URL}/auth/v1/token?grant_type=refresh_token`,
      {
        method: "POST",
        headers: {
          apikey: SUPABASE_ANON_KEY,
          Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ refresh_token: refreshToken }),
        signal: controller.signal,
      },
    );
    const data = await res.json().catch(() => ({}));
    return { ok: res.ok, status: res.status, data };
  } catch {
    return { ok: false, status: 504, data: {} };
  } finally {
    clearTimeout(timer);
  }
}

async function handleSession(request) {
  if (request.method === "OPTIONS") {
    if (!isSameOrigin(request)) {
      return jsonResponse(request, { error: "Forbidden" }, 403);
    }
    return new Response(null, { status: 204, headers: jsonHeaders(request) });
  }

  if (!isSameOrigin(request)) {
    return jsonResponse(request, { error: "Forbidden" }, 403);
  }

  if (request.method === "POST") {
    let body = {};
    try {
      body = await request.json();
    } catch {
      return jsonResponse(request, { error: "Invalid body" }, 400);
    }
    const token = `${body.refresh_token || ""}`.trim();
    if (!isSafeRefreshToken(token)) {
      return jsonResponse(request, { error: "Invalid token" }, 400);
    }
    return new Response(null, {
      status: 204,
      headers: jsonHeaders(request, { "Set-Cookie": cookieHeader(token) }),
    });
  }

  if (request.method === "DELETE") {
    return new Response(null, {
      status: 204,
      headers: jsonHeaders(request, { "Set-Cookie": clearCookieHeader() }),
    });
  }

  if (request.method !== "GET") {
    return jsonResponse(request, { error: "Method not allowed" }, 405);
  }

  const stored = readCookie(request, COOKIE_NAME);
  if (!isSafeRefreshToken(stored)) {
    return jsonResponse(request, { error: "No session" }, 404);
  }

  const refreshed = await refreshSupabaseSession(stored);
  if (!refreshed.ok || !refreshed.data || !refreshed.data.access_token) {
    return jsonResponse(request, { error: "No session" }, 401, {
      "Set-Cookie": clearCookieHeader(),
    });
  }

  const extra = {};
  const rotated = `${refreshed.data.refresh_token || ""}`.trim();
  extra["Set-Cookie"] = cookieHeader(
    isSafeRefreshToken(rotated) ? rotated : stored,
  );
  return jsonResponse(request, refreshed.data, 200, extra);
}

export default {
  async fetch(request, env) {
    try {
      const canonical = apexToWwwRedirect(request);
      if (canonical) return canonical;
      const url = new URL(request.url);
      if (url.pathname === "/api/session") {
        return await handleSession(request);
      }
      const asset = await env.ASSETS.fetch(request);
      return stripWildcardCors(asset);
    } catch {
      return new Response("Request failed.", {
        status: 500,
        headers: { "Content-Type": "text/plain", "X-Content-Type-Options": "nosniff" },
      });
    }
  },
};
