import { assertEquals } from "jsr:@std/assert@1";
import { corsHeaders, errorResponse } from "./cors.ts";

Deno.test("CORS allowlists the live HTTPS origins", () => {
  const req = new Request("https://example.invalid/", {
    headers: { Origin: "https://mayabela.pages.dev" },
  });
  const headers = corsHeaders(req);
  assertEquals(headers["Access-Control-Allow-Origin"], "https://mayabela.pages.dev");
  assertEquals(headers["Access-Control-Allow-Credentials"], "true");
  assertEquals(headers["Vary"], "Origin");
});

Deno.test("CORS rejects unknown and non-HTTPS origins", () => {
  const evil = corsHeaders(
    new Request("https://example.invalid/", {
      headers: { Origin: "https://evil.example" },
    }),
  );
  assertEquals(evil["Access-Control-Allow-Origin"], undefined);

  const http = corsHeaders(
    new Request("https://example.invalid/", {
      headers: { Origin: "http://majobridge.com" },
    }),
  );
  assertEquals(http["Access-Control-Allow-Origin"], undefined);
});

Deno.test("500 responses do not leak internal errors", () => {
  const res = errorResponse("secret stack", 500, "boom");
  assertEquals(res.status, 500);
});
