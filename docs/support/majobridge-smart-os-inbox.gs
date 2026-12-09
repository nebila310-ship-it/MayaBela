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
  "Company"
];

function setupInbox() {
  inboxSheet();
}

function doGet() {
  return ContentService
    .createTextOutput(PRODUCT + " support inbox is live.")
    .setMimeType(ContentService.MimeType.TEXT);
}

function doPost(e) {
  var result = { ok: false, email: false, whatsapp: false, sheet: false };
  try {
    var raw = "{}";
    if (e && e.postData && e.postData.contents) {
      raw = e.postData.contents;
    }
    var ticket = normalizeTicket(JSON.parse(raw));
    result.sheet = appendRow(ticket);
    result.email = sendGmail(ticket);
    result.whatsapp = sendWhatsApp(ticket);
    result.ok = result.email || result.sheet;
  } catch (err) {
    result.error = String(err);
  }
  return ContentService
    .createTextOutput(JSON.stringify(result))
    .setMimeType(ContentService.MimeType.JSON);
}

function pickField(data, a, b) {
  var v = data[a] != null ? data[a] : data[b];
  return String(v == null ? "" : v).trim();
}

function normalizeTicket(data) {
  data = data || {};
  var details = pickField(data, "details", "Details");
  var text = pickField(data, "message", "text");
  var ticket = {};
  ticket.ticketId = pickField(data, "ticketId", "ticket_id");
  ticket.submittedAt = pickField(data, "submittedAt", "submitted_at");
  ticket.fullName = pickField(data, "fullName", "full_name");
  ticket.role = pickField(data, "role", "Role");
  ticket.phone = pickField(data, "phone", "Phone");
  ticket.email = pickField(data, "email", "Email");
  ticket.schoolName = pickField(data, "schoolName", "school_name");
  ticket.schoolId = pickField(data, "schoolId", "school_id");
  ticket.city = pickField(data, "city", "City");
  ticket.campus = pickField(data, "campus", "Campus");
  ticket.requestType = pickField(data, "requestType", "request_type");
  ticket.module = pickField(data, "module", "Module");
  ticket.urgency = pickField(data, "urgency", "Urgency");
  ticket.summary = pickField(data, "summary", "Summary");
  ticket.details = details;
  ticket.product = pickField(data, "product", "Product") || PRODUCT;
  ticket.company = pickField(data, "company", "Company") || COMPANY;
  ticket.message = text || buildMessage(ticket);
  return ticket;
}

function dash(value) {
  return value ? value : "-";
}

function buildMessage(ticket) {
  return [
    PRODUCT + " support ticket",
    COMPANY,
    "",
    "Ticket: " + ticket.ticketId,
    "Submitted: " + ticket.submittedAt,
    "",
    "WHO FILLED THIS FORM",
    "Name: " + ticket.fullName,
    "Role: " + ticket.role,
    "Phone: " + ticket.phone,
    "Email: " + dash(ticket.email),
    "",
    "SCHOOL",
    "School name: " + ticket.schoolName,
    "School ID: " + dash(ticket.schoolId),
    "City / region: " + ticket.city,
    "Campus: " + dash(ticket.campus),
    "",
    "REQUEST",
    "Type: " + ticket.requestType,
    "Module: " + ticket.module,
    "Urgency: " + ticket.urgency,
    "Title: " + ticket.summary,
    "",
    "Details:",
    ticket.details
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
    ticket.company
  ]);
  return true;
}

function sendGmail(ticket) {
  var subject = "[" + PRODUCT + "] " +
    (ticket.requestType || "Support") + " - " +
    (ticket.schoolName || "School") + " - " +
    (ticket.fullName || "User");
  MailApp.sendEmail(
    SUPPORT_EMAIL,
    subject,
    ticket.message
  );
  return true;
}

function sendWhatsApp(ticket) {
  var props = PropertiesService.getScriptProperties();
  var key = String(props.getProperty("CALLMEBOT_APIKEY") || "").trim();
  if (!key) {
    return false;
  }
  var url = "https://api.callmebot.com/whatsapp.php?phone=+" +
    SUPPORT_WHATSAPP +
    "&apikey=" + encodeURIComponent(key) +
    "&text=" + encodeURIComponent(ticket.message);
  var res = UrlFetchApp.fetch(url, { muteHttpExceptions: true });
  var code = res.getResponseCode();
  var body = String(res.getContentText() || "").toLowerCase();
  if (code < 200 || code >= 300) {
    return false;
  }
  return body.indexOf("queued") >= 0 ||
    body.indexOf("success") >= 0 ||
    body.indexOf("sent") >= 0 ||
    body.indexOf("ok") >= 0;
}
