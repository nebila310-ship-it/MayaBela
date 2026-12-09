/**
 * MajoBridge Smart OS support inbox
 *
 * This Google Apps Script sends each ticket to:
 *   - Gmail  majobridgetech@gmail.com  (MailApp — arrives in this Google account)
 *   - Sheet  "MajoBridge Smart OS Support Inbox"
 *   - WhatsApp +251911646444 when CALLMEBOT_APIKEY is set in Script properties
 *
 * One-time setup (signed in as majobridgetech@gmail.com):
 * 1. https://script.google.com → New project → paste this file → Save.
 * 2. Run setupInbox once → click Allow (Gmail + Sheets + Drive).
 * 3. Deploy → New deployment → Type: Web app
 *      Execute as: Me
 *      Who has access: Anyone
 *    Copy the Web app URL (ends with /exec).
 * 4. Optional WhatsApp: File → Project settings → Script properties
 *      CALLMEBOT_APIKEY = (the key CallMeBot gave for +251911646444)
 * 5. Add GitHub Actions secret SUPPORT_INBOX_WEBAPP_URL = that /exec URL
 *    (or set the same name as a Supabase Edge secret), then redeploy
 *    product-support-ticket.
 */

var SUPPORT_EMAIL = "majobridgetech@gmail.com";
var SUPPORT_WHATSAPP = "251911646444";
var SHEET_NAME = "MajoBridge Smart OS Support Inbox";
var PRODUCT = "MajoBridge Smart OS";
var COMPANY = "Majo Bridge Technologies";

var HEADERS = [
  "Ticket ID",
  "Submitted at",
  "Full name",
  "Role",
  "Phone",
  "Email",
  "School name",
  "School ID",
  "City",
  "Campus",
  "Request type",
  "Module",
  "Urgency",
  "Summary",
  "Details",
  "Product",
  "Company",
];

function setupInbox() {
  inboxSheet();
}

function doGet() {
  return ContentService.createTextOutput(
    PRODUCT + " support inbox is live.",
  ).setMimeType(ContentService.MimeType.TEXT);
}

function doPost(e) {
  var result = { ok: false, email: false, whatsapp: false, sheet: false };
  try {
    var raw = e && e.postData && e.postData.contents ? e.postData.contents : "{}";
    var data = JSON.parse(raw);
    var ticket = normalizeTicket(data);
    result.sheet = appendRow(ticket);
    result.email = sendGmail(ticket);
    result.whatsapp = sendWhatsApp(ticket);
    result.ok = result.email || result.sheet;
  } catch (err) {
    result.error = String(err);
  }
  return ContentService.createTextOutput(JSON.stringify(result)).setMimeType(
    ContentService.MimeType.JSON,
  );
}

function normalizeTicket(data) {
  data = data || {};
  function pick(a, b) {
    var v = data[a] != null ? data[a] : data[b];
    return String(v == null ? "" : v).trim();
  }
  var details = pick("details", "Details");
  var text = pick("message", "text");
  return {
    ticketId: pick("ticketId", "ticket_id"),
    submittedAt: pick("submittedAt", "submitted_at"),
    fullName: pick("fullName", "full_name"),
    role: pick("role", "Role"),
    phone: pick("phone", "Phone"),
    email: pick("email", "Email"),
    schoolName: pick("schoolName", "school_name"),
    schoolId: pick("schoolId", "school_id"),
    city: pick("city", "City"),
    campus: pick("campus", "Campus"),
    requestType: pick("requestType", "request_type"),
    module: pick("module", "Module"),
    urgency: pick("urgency", "Urgency"),
    summary: pick("summary", "Summary"),
    details: details,
    product: pick("product", "Product") || PRODUCT,
    company: pick("company", "Company") || COMPANY,
    message: text || buildMessage(pick, details),
  };
}

function buildMessage(pick, details) {
  return [
    PRODUCT + " support ticket",
    COMPANY,
    "",
    "Ticket: " + pick("ticketId", "ticket_id"),
    "Submitted: " + pick("submittedAt", "submitted_at"),
    "",
    "WHO FILLED THIS FORM",
    "Name: " + pick("fullName", "full_name"),
    "Role: " + pick("role", "Role"),
    "Phone: " + pick("phone", "Phone"),
    "Email: " + (pick("email", "Email") || "—"),
    "",
    "SCHOOL",
    "School name: " + pick("schoolName", "school_name"),
    "School ID: " + (pick("schoolId", "school_id") || "—"),
    "City / region: " + pick("city", "City"),
    "Campus: " + (pick("campus", "Campus") || "—"),
    "",
    "REQUEST",
    "Type: " + pick("requestType", "request_type"),
    "Module: " + pick("module", "Module"),
    "Urgency: " + pick("urgency", "Urgency"),
    "Title: " + pick("summary", "Summary"),
    "",
    "Details:",
    details,
  ].join("\n");
}

function inboxSheet() {
  var files = DriveApp.getFilesByName(SHEET_NAME);
  var ss;
  if (files.hasNext()) {
    ss = SpreadsheetApp.open(files.next());
  } else {
    ss = SpreadsheetApp.create(SHEET_NAME);
  }
  var sh = ss.getSheets()[0];
  if (sh.getLastRow() === 0) {
    sh.appendRow(HEADERS);
  }
  return sh;
}

function appendRow(ticket) {
  var sh = inboxSheet();
  sh.appendRow([
    ticket.ticketId,
    ticket.submittedAt,
    ticket.fullName,
    ticket.role,
    ticket.phone,
    ticket.email,
    ticket.schoolName,
    ticket.schoolId,
    ticket.city,
    ticket.campus,
    ticket.requestType,
    ticket.module,
    ticket.urgency,
    ticket.summary,
    String(ticket.details).replace(/[\t\r\n]+/g, " "),
    ticket.product,
    ticket.company,
  ]);
  return true;
}

function sendGmail(ticket) {
  var subject =
    "[" + PRODUCT + "] " +
    (ticket.requestType || "Support") +
    " — " +
    (ticket.schoolName || "School") +
    " — " +
    (ticket.fullName || "User");
  MailApp.sendEmail({
    to: SUPPORT_EMAIL,
    subject: subject,
    body: ticket.message,
    name: COMPANY,
    replyTo: ticket.email || SUPPORT_EMAIL,
  });
  return true;
}

function sendWhatsApp(ticket) {
  var props = PropertiesService.getScriptProperties();
  var key = String(props.getProperty("CALLMEBOT_APIKEY") || "").trim();
  if (!key) return false;
  var url =
    "https://api.callmebot.com/whatsapp.php?phone=+" +
    SUPPORT_WHATSAPP +
    "&apikey=" +
    encodeURIComponent(key) +
    "&text=" +
    encodeURIComponent(ticket.message);
  var res = UrlFetchApp.fetch(url, { muteHttpExceptions: true });
  var code = res.getResponseCode();
  var body = String(res.getContentText() || "").toLowerCase();
  if (code < 200 || code >= 300) return false;
  return /queued|success|sent|ok/.test(body);
}
