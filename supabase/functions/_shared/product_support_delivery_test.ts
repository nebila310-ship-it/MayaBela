import { assertEquals } from "jsr:@std/assert@1";
import {
  DEFAULT_INBOX_WEBAPP_URL,
  formSubmitDelivered,
  isHtmlOrChallengeBody,
  isInboxWebAppUrl,
  parseInboxWebAppResult,
} from "./product_support_delivery.ts";

Deno.test("FormSubmit HTML or Cloudflare challenge is not Gmail delivery", () => {
  assertEquals(isHtmlOrChallengeBody("<!DOCTYPE html><html>Just a moment...</html>"), true);
  assertEquals(
    formSubmitDelivered(
      200,
      "text/html",
      "<!DOCTYPE html><html lang='en'><title>Just a moment...</title></html>",
    ),
    false,
  );
  assertEquals(
    formSubmitDelivered(403, "text/html", "<html>challenge</html>"),
    false,
  );
});

Deno.test("FormSubmit activation JSON is not Gmail delivery", () => {
  assertEquals(
    formSubmitDelivered(
      200,
      "application/json",
      '{"success":"false","message":"Make sure to activate your form"}',
    ),
    false,
  );
});

Deno.test("FormSubmit JSON success is Gmail delivery", () => {
  assertEquals(
    formSubmitDelivered(
      200,
      "application/json",
      '{"success":"true","message":"Email sent"}',
    ),
    true,
  );
});

Deno.test("Apps Script inbox URL must be a Google macros exec endpoint", () => {
  assertEquals(
    isInboxWebAppUrl(
      "https://script.google.com/macros/s/AKfycbxExample/exec",
    ),
    true,
  );
  assertEquals(isInboxWebAppUrl(DEFAULT_INBOX_WEBAPP_URL), true);
  assertEquals(isInboxWebAppUrl("https://formsubmit.co/ajax/x@y.z"), false);
  assertEquals(isInboxWebAppUrl("http://script.google.com/macros/s/x/exec"), false);
  assertEquals(isInboxWebAppUrl(""), false);
});

Deno.test("Apps Script JSON reports email, WhatsApp, and sheet separately", () => {
  assertEquals(
    parseInboxWebAppResult(
      200,
      '{"ok":true,"email":true,"whatsapp":false,"sheet":true}',
    ),
    { email: true, whatsapp: false, sheet: true },
  );
  assertEquals(
    parseInboxWebAppResult(200, "<html>login</html>"),
    { email: false, whatsapp: false, sheet: false },
  );
});
