import { createClient, SupabaseClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import {
  MIN_PASSWORD_LENGTH,
  passwordPolicyError,
} from "./password_policy.ts";

export {
  MIN_PASSWORD_LENGTH,
  isDeniedPassword,
  passwordPolicyError,
} from "./password_policy.ts";

export const ROLES = new Set(["admin", "teacher", "parent", "driver", "student"]);
export const BCRYPT_ROUNDS = 12;
export const LOGIN_RATE_LIMIT = 8;
export const LOGIN_RATE_WINDOW_MS = 15 * 60 * 1000;
/** Owner-console calls after a valid PIN (list/create/update/logo). */
export const PLATFORM_AUTHED_RATE_LIMIT = 120;
export const PLATFORM_AUTHED_RATE_WINDOW_MS = 15 * 60 * 1000;
/** PIN checks on owner endpoints, before verify. */
export const PLATFORM_PIN_CHECK_LIMIT = 60;
export const ACCESS_CLAIM_CAP = 30;

// ---------------------------------------------------------------------------
// RBAC catalog — mirror of lib/services/rbac/staff_permissions.dart.
// Keep the three copies (Dart / this file / rbac migration SQL) in sync.
// ---------------------------------------------------------------------------

export const ALL_PERMISSIONS: string[] = [
  // Students & registrar
  "view_students",
  "manage_students",
  "manage_parent_links",
  "create_transfers",
  "approve_transfers",
  "promote_students",
  // Academic
  "manage_classes",
  "manage_subjects",
  "assign_teachers",
  "manage_timetables",
  "view_all_grades",
  "view_all_school_data",
  "approve_grades",
  "manage_learning_materials",
  "manage_material_access",
  // Staff / HR
  "view_staff",
  "manage_staff_accounts",
  "assign_roles",
  // Procurement
  "create_purchase_requests",
  "approve_purchase_requests",
  "manage_suppliers",
  "enter_purchased_items",
  "approve_issue_requests",
  "view_inventory",
  // Store
  "receive_stock",
  "issue_stock",
  "adjust_stock",
  "create_issue_requests",
  // Finance
  "manage_fees",
  "record_payments",
  "view_finance_reports",
  // Transport
  "manage_buses",
  "manage_drivers",
  "assign_student_transport",
  "view_transport",
  // Communication
  "send_announcements",
  "message_parents",
  // Oversight & shared baseline
  "view_all_departments",
  "view_reports",
  "view_audit_log",
  "access_support",
  "view_system_health",
  // Quality Assurance
  "manage_qa_findings",
  // Settings
  "manage_school_settings",
  "manage_campuses",
  // Administration Staff digital-ops desk (not a new IT role)
  "manage_digital_ops",
];

const BASELINE: string[] = [
  "view_reports",
  "view_audit_log",
  "access_support",
  "view_system_health",
];

function withBaseline(perms: string[]): string[] {
  return [...new Set([...perms, ...BASELINE])];
}

/** Legacy / EDUABA aliases map onto the current catalog. */
export const STAFF_ROLE_ALIASES: Record<string, string> = {
  academic_admin: "section_director",
  hr_admin: "human_resource",
  finance: "accountant",
  vice_principal: "vice_president",
  finance_manager: "accountant",
  transport_head: "transport_admin",
};

const LEADERSHIP = withBaseline([
  "view_students",
  "view_staff",
  "view_inventory",
  "view_transport",
  "view_all_grades",
  "view_all_school_data",
  "view_finance_reports",
  "view_all_departments",
  "approve_transfers",
  "approve_grades",
  "approve_purchase_requests",
  "approve_issue_requests",
  "send_announcements",
  "access_support",
  "message_parents",
  "manage_staff_accounts",
]);

export const STAFF_ROLE_PERMISSIONS: Record<string, string[]> = {
  full_access: ALL_PERMISSIONS,
  school_board: withBaseline([
    "view_students",
    "view_staff",
    "view_all_grades",
    "view_all_school_data",
    "view_finance_reports",
    "view_all_departments",
    "view_reports",
    "view_audit_log",
  ]),
  general_manager: withBaseline([
    ...LEADERSHIP,
    "manage_digital_ops",
  ]),
  deputy_general_manager: withBaseline([
    ...LEADERSHIP,
    "assign_teachers",
    "manage_classes",
  ]),
  principal: withBaseline([
    "view_students",
    "view_staff",
    "view_all_grades",
    "view_all_school_data",
    "approve_grades",
    "approve_transfers",
    "manage_classes",
    "manage_subjects",
    "manage_timetables",
    "send_announcements",
    "message_parents",
    "access_support",
    "view_transport",
    "manage_digital_ops",
  ]),
  quality_assurance: withBaseline([
    "view_students",
    "view_staff",
    "view_all_grades",
    "view_all_school_data",
    "view_all_departments",
    "view_audit_log",
    "view_reports",
    "manage_qa_findings",
    "access_support",
  ]),
  vice_president: withBaseline([
    "view_students",
    "view_staff",
    "view_inventory",
    "view_transport",
    "view_all_grades",
    "view_all_school_data",
    "view_finance_reports",
    "view_all_departments",
    "approve_transfers",
    "approve_grades",
    "approve_purchase_requests",
    "approve_issue_requests",
    "send_announcements",
    "manage_learning_materials",
    "manage_material_access",
    "access_support",
    "message_parents",
    "assign_teachers",
    "manage_classes",
    "manage_students",
    "manage_parent_links",
    "manage_fees",
    "record_payments",
    "manage_staff_accounts",
    "manage_buses",
    "manage_drivers",
    "assign_student_transport",
    "manage_qa_findings",
    "manage_digital_ops",
  ]),
  department_head: withBaseline([
    "manage_classes",
    "manage_subjects",
    "assign_teachers",
    "manage_timetables",
    "view_all_grades",
    "view_all_school_data",
    "approve_grades",
    "manage_learning_materials",
    "manage_material_access",
    "view_students",
    "view_staff",
    "access_support",
    "message_parents",
    "send_announcements",
  ]),
  section_director: withBaseline([
    "manage_classes",
    "manage_subjects",
    "assign_teachers",
    "manage_timetables",
    "view_all_grades",
    "view_all_school_data",
    "approve_grades",
    "create_transfers",
    "manage_students",
    "manage_learning_materials",
    "manage_material_access",
    "view_students",
    "view_staff",
    "view_transport",
    "assign_student_transport",
    "manage_parent_links",
    "access_support",
    "message_parents",
    "send_announcements",
  ]),
  student_affairs: withBaseline([
    "view_students",
    "view_all_school_data",
    "manage_students",
    "manage_parent_links",
    "create_transfers",
    "message_parents",
    "send_announcements",
  ]),
  registrar: withBaseline([
    "view_students",
    "view_all_school_data",
    "manage_students",
    "manage_parent_links",
    "create_transfers",
    "promote_students",
    "message_parents",
    "access_support",
    "manage_digital_ops",
  ]),
  accountant: withBaseline([
    "manage_fees",
    "record_payments",
    "view_finance_reports",
    "view_students",
    "view_all_school_data",
    "approve_purchase_requests",
    "view_inventory",
    "view_transport",
    "message_parents",
    "access_support",
  ]),
  human_resource: withBaseline([
    "view_staff",
    "manage_staff_accounts",
    "view_transport",
    "manage_buses",
    "manage_drivers",
    "assign_student_transport",
    "view_students",
    "view_all_school_data",
    "access_support",
    "message_parents",
  ]),
  librarian: withBaseline([
    "manage_learning_materials",
    "manage_material_access",
  ]),
  procurement: withBaseline([
    "create_purchase_requests",
    "manage_suppliers",
    "enter_purchased_items",
    "approve_issue_requests",
    "view_inventory",
  ]),
  storekeeper: withBaseline([
    "receive_stock",
    "issue_stock",
    "adjust_stock",
    "create_issue_requests",
    "view_inventory",
  ]),
  transport_admin: withBaseline([
    "manage_buses",
    "manage_drivers",
    "assign_student_transport",
    "view_transport",
    "view_students",
    "view_all_school_data",
    "message_parents",
    "access_support",
  ]),
  staffs: withBaseline([
    "view_staff",
    "access_support",
    "manage_digital_ops",
  ]),
  assistant_principal: withBaseline([
    "view_students",
    "view_staff",
    "view_all_grades",
    "view_all_school_data",
    "manage_classes",
    "manage_timetables",
    "send_announcements",
    "message_parents",
    "access_support",
    "view_transport",
  ]),
  unit_leader: withBaseline([
    "manage_classes",
    "manage_subjects",
    "manage_timetables",
    "view_all_grades",
    "view_students",
    "view_staff",
    "message_parents",
    "send_announcements",
    "access_support",
  ]),
  kg_coordinator: withBaseline([
    "manage_classes",
    "manage_subjects",
    "view_students",
    "view_all_school_data",
    "message_parents",
    "send_announcements",
    "access_support",
  ]),
  curriculum_coordinator: withBaseline([
    "manage_classes",
    "manage_subjects",
    "manage_learning_materials",
    "view_all_grades",
    "view_students",
    "access_support",
  ]),
  exam_officer: withBaseline([
    "view_all_grades",
    "view_students",
    "view_all_school_data",
    "approve_grades",
    "access_support",
  ]),
  assistant_teacher: withBaseline([
    "view_students",
    "message_parents",
    "manage_learning_materials",
    "access_support",
  ]),
  counselor: withBaseline([
    "view_students",
    "view_all_school_data",
    "message_parents",
    "manage_parent_links",
    "access_support",
  ]),
  discipline_officer: withBaseline([
    "view_students",
    "view_all_school_data",
    "manage_students",
    "message_parents",
    "send_announcements",
    "access_support",
  ]),
  special_needs: withBaseline([
    "view_students",
    "view_all_school_data",
    "message_parents",
    "manage_parent_links",
    "access_support",
  ]),
  nurse: withBaseline([
    "view_students",
    "view_all_school_data",
    "message_parents",
    "access_support",
  ]),
  it: withBaseline([
    "manage_digital_ops",
    "view_staff",
    "access_support",
    "view_system_health",
  ]),
  laboratory: withBaseline([
    "view_inventory",
    "create_issue_requests",
    "manage_learning_materials",
    "access_support",
  ]),
  secretary: withBaseline([
    "view_students",
    "view_staff",
    "message_parents",
    "access_support",
  ]),
  receptionist: withBaseline([
    "view_students",
    "message_parents",
    "access_support",
  ]),
  cashier: withBaseline([
    "record_payments",
    "view_finance_reports",
    "view_students",
    "access_support",
  ]),
  data_clerk: withBaseline([
    "view_students",
    "view_all_school_data",
    "manage_students",
    "access_support",
  ]),
  sports_coordinator: withBaseline([
    "view_students",
    "send_announcements",
    "access_support",
  ]),
  security: withBaseline([
    "view_staff",
    "view_transport",
    "access_support",
  ]),
  driver: withBaseline([
    "view_transport",
    "view_students",
    "access_support",
  ]),
  maintenance: withBaseline([
    "view_inventory",
    "create_issue_requests",
    "access_support",
  ]),
  cafeteria: withBaseline([
    "view_inventory",
    "create_issue_requests",
    "access_support",
  ]),
  // Legacy keys (same bundles as their aliases).
  academic_admin: withBaseline([
    "manage_classes",
    "manage_subjects",
    "assign_teachers",
    "manage_timetables",
    "view_all_grades",
    "view_all_school_data",
    "approve_grades",
    "create_transfers",
    "manage_students",
    "manage_learning_materials",
    "manage_material_access",
    "view_students",
    "view_staff",
    "view_transport",
    "assign_student_transport",
    "manage_parent_links",
    "access_support",
    "message_parents",
    "send_announcements",
  ]),
  hr_admin: withBaseline([
    "view_staff",
    "manage_staff_accounts",
    "view_transport",
    "manage_buses",
    "manage_drivers",
    "assign_student_transport",
    "view_students",
    "view_all_school_data",
    "access_support",
    "message_parents",
  ]),
  finance: withBaseline([
    "manage_fees",
    "record_payments",
    "view_finance_reports",
    "view_students",
    "view_all_school_data",
    "approve_purchase_requests",
    "view_inventory",
    "view_transport",
    "message_parents",
    "access_support",
  ]),
};

/** Only the school owner (admin account) may grant these roles. */
export const OWNER_ONLY_ROLES = new Set(["full_access"]);

export function canonicalizeStaffRole(key: string): string {
  const k = String(key || "").trim().toLowerCase();
  return STAFF_ROLE_ALIASES[k] || k;
}

export function normalizeStaffRoles(raw: unknown): string[] {
  const out: string[] = [];
  for (const value of Array.isArray(raw) ? raw : []) {
    const key = canonicalizeStaffRole(String(value || ""));
    if (!key) continue;
    // Built-in catalog or school custom roles (custom_*).
    if (
      (STAFF_ROLE_PERMISSIONS[key] || key.startsWith("custom_")) &&
      !out.includes(key)
    ) {
      out.push(key);
    }
  }
  return out;
}

export function permissionsForRoles(roleKeys: string[]): string[] {
  const out = new Set<string>();
  for (const key of roleKeys) {
    for (const perm of STAFF_ROLE_PERMISSIONS[key] || []) out.add(perm);
  }
  return [...out];
}

export function permissionsFromProfile(profile: Record<string, unknown>): string[] {
  const stamped = profile.staffPermissions;
  if (Array.isArray(stamped) && stamped.length > 0) {
    return [
      ...new Set(
        stamped
          .map((p) => String(p || "").trim())
          .filter((p) => p && ALL_PERMISSIONS.includes(p)),
      ),
    ];
  }
  return permissionsForRoles(normalizeStaffRoles(profile.staffRoles));
}

export function adminClient(): SupabaseClient {
  const url = Deno.env.get("SUPABASE_URL")!;
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  return createClient(url, key, {
    auth: { autoRefreshToken: false, persistSession: false },
  });
}

export function normalizeUsername(value: unknown): string {
  return String(value || "").trim().toLowerCase();
}

export function normalizeEmail(value: unknown): string | null {
  const email = String(value || "").trim().toLowerCase();
  if (!email || !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return null;
  return email;
}

/** `user@school.et` or `MayaBela <user@school.et>`. */
export function mailboxAddress(value: unknown): string | null {
  const direct = normalizeEmail(value);
  if (direct) return direct;
  const raw = String(value || "").trim();
  const angle = /<([^>]+)>/.exec(raw);
  return angle ? normalizeEmail(angle[1]) : null;
}

/** Real inbox for password reset — not a generated `*.mayabela.local` login. */
export function isUserFacingEmail(value: unknown): boolean {
  const email = mailboxAddress(value);
  return !!email && !email.endsWith(".mayabela.local");
}

/** Ethiopian mobile login key, e.g. 0911234567. */
export function ethiopianLoginKey(value: unknown): string {
  const normalized = normalizeUsername(value);
  let digits = normalized.replace(/\D/g, "");
  if (!digits) return normalized;
  if (digits.startsWith("251") && digits.length >= 12) {
    digits = digits.slice(3);
  }
  digits = digits.replace(/^0+/, "");
  if (digits.length === 9 && (digits.startsWith("9") || digits.startsWith("7"))) {
    digits = `0${digits}`;
  }
  if (digits.length === 10 && digits.startsWith("0")) return digits;
  return normalized;
}

/** Second teacher/admin desk for a shared phone+email in one school. */
export function isDualDeskUsername(value: unknown): boolean {
  const u = normalizeUsername(value);
  return u.endsWith(".staff") || u.endsWith(".teacher");
}

/** Document / secret key that must not collapse `0911….staff` onto the phone. */
export function accountUsernameKey(username: unknown): string {
  const raw = normalizeUsername(username);
  if (isDualDeskUsername(raw)) return raw;
  return ethiopianLoginKey(username) || raw;
}

export function usernamesMatch(a: unknown, b: unknown): boolean {
  const na = normalizeUsername(a);
  const nb = normalizeUsername(b);
  if (na && nb && na === nb) return true;
  // Dual-desk usernames must not collapse onto the phone twin.
  if (isDualDeskUsername(na) || isDualDeskUsername(nb)) return false;
  const ka = ethiopianLoginKey(a);
  const kb = ethiopianLoginKey(b);
  return !!ka && ka === kb;
}

/** True when a driver_registry row belongs to this login (id, username, or phone). */
export function driverRegistryMatchesLogin(
  data: Record<string, unknown>,
  docId: string,
  identifier: string,
): boolean {
  const raw = String(identifier || "").trim();
  if (!raw) return false;
  if (usernamesMatch(data.loginUsername, raw)) return true;
  if (usernamesMatch(data.phone, raw)) return true;
  const driverId = String(data.driverId || docId || "").trim();
  return !!driverId && usernamesMatch(driverId, raw);
}

export function linkedDriverIdFromRegistry(
  data: Record<string, unknown>,
  docId: string,
): string {
  return String(data.driverId || docId || "").trim().toUpperCase();
}

/** `STU-1013`, `stu-1013`, and `1013` are the same roster id. */
export function studentIdsMatch(a: unknown, b: unknown): boolean {
  const na = String(a || "").trim().toUpperCase();
  const nb = String(b || "").trim().toUpperCase();
  if (!na || !nb) return false;
  if (na === nb) return true;
  const strip = (value: string) =>
    value.startsWith("STU-") ? value.slice(4) : value;
  const sa = strip(na);
  const sb = strip(nb);
  return !!sa && sa === sb;
}

/** Doc ids to try when the student typed `1013`, `STU-1013`, or a username. */
export function studentRegistryIdCandidates(identifier: string): string[] {
  const raw = String(identifier || "").trim();
  if (!raw) return [];
  const upper = raw.toUpperCase();
  const ids = new Set<string>([upper]);
  if (upper.startsWith("STU-")) {
    const rest = upper.slice(4).trim();
    if (rest) ids.add(rest);
  } else if (/^\d{3,}$/.test(upper)) {
    ids.add(`STU-${upper}`);
  }
  return [...ids];
}

/** YYYY-MM-DD from ISO, unix ms, or DD/MM/YYYY. */
export function calendarDateIso(raw: unknown): string | null {
  if (raw == null || raw === "") return null;
  if (typeof raw === "number" && Number.isFinite(raw)) {
    const d = new Date(raw);
    if (!Number.isNaN(d.getTime())) return d.toISOString().slice(0, 10);
    return null;
  }
  const s = String(raw).trim();
  if (/^\d{4}-\d{2}-\d{2}/.test(s)) return s.slice(0, 10);
  const slash = s.match(/^(\d{1,2})[\/\-](\d{1,2})[\/\-](\d{4})$/);
  if (slash) {
    const dd = slash[1].padStart(2, "0");
    const mm = slash[2].padStart(2, "0");
    return `${slash[3]}-${mm}-${dd}`;
  }
  const d = new Date(s);
  if (!Number.isNaN(d.getTime())) return d.toISOString().slice(0, 10);
  return null;
}

export function sameCalendarDay(a: unknown, b: unknown): boolean {
  const da = calendarDateIso(a);
  const db = calendarDateIso(b);
  return !!da && da === db;
}

/** Roster row by STU-id or digits. Does not require a student portal login. */
export async function findStudentRegistryRecord(
  sb: SupabaseClient,
  identifier: string,
  schoolId: string,
): Promise<{ id: string; data: Record<string, unknown> } | null> {
  const sid = String(schoolId || "").trim().toUpperCase();
  const raw = String(identifier || "").trim();
  if (!sid || !raw) return null;

  for (const candidate of studentRegistryIdCandidates(raw)) {
    const byId = await getDoc(sb, "student_registry", candidate, sid) ||
      await getDoc(sb, "student_registry", candidate);
    if (!byId) continue;
    const recSchool = String(byId.schoolId || "").trim().toUpperCase();
    if (recSchool && recSchool !== sid) continue;
    const rid = String(byId.studentId || candidate).trim().toUpperCase();
    return { id: rid || candidate, data: byId };
  }

  for (const candidate of studentRegistryIdCandidates(raw)) {
    const { data: idRows, error: idError } = await sb
      .from("app_documents")
      .select("doc_id, data")
      .eq("collection", "student_registry")
      .eq("school_id", sid)
      .filter("data->>studentId", "ilike", candidate)
      .limit(8);
    if (idError) throw idError;
    for (const row of idRows || []) {
      const data = { ...(row.data as Record<string, unknown>) };
      const recSchool = String(data.schoolId || "").trim().toUpperCase();
      if (recSchool && recSchool !== sid) continue;
      const id = String(data.studentId || row.doc_id || "").trim().toUpperCase();
      if (!studentIdsMatch(id, raw) && !studentIdsMatch(id, candidate)) {
        continue;
      }
      return { id: id || String(row.doc_id), data };
    }
  }
  return null;
}

export function parentLinkDocId(
  schoolId: string,
  parentUsername: string,
  studentId: string,
): string {
  const school = String(schoolId || "").trim().toUpperCase();
  const user = ethiopianLoginKey(parentUsername);
  const stu = String(studentId || "").trim().toUpperCase();
  return `PL-${school}__${user}__${stu}`.replace(/[^A-Za-z0-9._-]/g, "_");
}

export function uniqueStrings(values: unknown, cap = ACCESS_CLAIM_CAP): string[] {
  const out: string[] = [];
  const seen = new Set<string>();
  for (const raw of (values as unknown[]) || []) {
    const value = String(raw || "").trim();
    if (!value) continue;
    const key = value.toLowerCase();
    if (seen.has(key)) continue;
    seen.add(key);
    out.push(value);
    if (out.length >= cap) break;
  }
  return out;
}

/** Platform-owned rows (PIN, push secret) live under this school_id. */
export const PLATFORM_SCHOOL_ID = "__PLATFORM__";

export function resolveDocSchoolId(
  collection: string,
  docId: string,
  schoolId?: string | null,
): string | null {
  const sid = String(schoolId || "").trim().toUpperCase();
  if (sid) return sid;
  const fromDoc = String(docId || "").trim().toUpperCase();
  if (collection === "platform_secrets" || collection === "platform_audit_log") {
    return PLATFORM_SCHOOL_ID;
  }
  if (collection === "school_registry" && fromDoc) {
    return fromDoc;
  }
  return null;
}

export async function getDoc(
  sb: SupabaseClient,
  collection: string,
  docId: string,
  schoolId?: string | null,
): Promise<Record<string, unknown> | null> {
  const sid = resolveDocSchoolId(collection, docId, schoolId);
  let q = sb
    .from("app_documents")
    .select("data")
    .eq("collection", collection)
    .eq("doc_id", docId);
  if (sid) q = q.eq("school_id", sid);
  const { data, error } = await q.maybeSingle();
  if (error) throw error;
  return data?.data ? { ...(data.data as Record<string, unknown>) } : null;
}

export async function upsertDoc(
  sb: SupabaseClient,
  collection: string,
  docId: string,
  data: Record<string, unknown>,
  schoolId?: string | null,
): Promise<void> {
  const sid = resolveDocSchoolId(
    collection,
    docId,
    (typeof data.schoolId === "string" && data.schoolId.trim()) || schoolId,
  );
  if (!sid) {
    throw new Error(`school_id required to upsert ${collection}/${docId}`);
  }
  const { error } = await sb.from("app_documents").upsert(
    {
      collection,
      doc_id: docId,
      school_id: sid,
      data,
      updated_at: new Date().toISOString(),
    },
    { onConflict: "collection,school_id,doc_id" },
  );
  if (error) throw error;
}

export async function deleteDoc(
  sb: SupabaseClient,
  collection: string,
  docId: string,
  schoolId?: string | null,
): Promise<void> {
  const id = String(docId || "").trim();
  if (!id) return;
  const sid = resolveDocSchoolId(collection, docId, schoolId);
  let q = sb
    .from("app_documents")
    .delete()
    .eq("collection", collection)
    .eq("doc_id", id);
  if (sid) q = q.eq("school_id", sid);
  const { error } = await q;
  if (error) throw error;
}

/** Remove login docs + password secrets so a phone can be registered again. */
export async function deleteAccountAndSecrets(
  sb: SupabaseClient,
  username: string,
  schoolId: string,
): Promise<{ deletedAccountIds: string[]; deletedSecretIds: string[] }> {
  const key = accountUsernameKey(username);
  const sid = String(schoolId || "").trim().toUpperCase();
  const accountIds = new Set<string>([
    key,
    normalizeUsername(username),
    ...(sid ? [accountDocId(sid, key)] : []),
  ]);
  const secretIds = new Set<string>(accountIds);

  // Also catch legacy rows keyed only by phone when school-scoped id differs.
  // Dual-desk usernames must not expand onto the phone twin.
  if (!isDualDeskUsername(username)) {
    for (const id of [...accountIds]) {
      const existing = await getDoc(sb, "app_auth_accounts", id, sid);
      if (!existing) continue;
      const phone = String(existing.phone || "").trim();
      if (phone) {
        const phoneKey = ethiopianLoginKey(phone) || normalizeUsername(phone);
        accountIds.add(phoneKey);
        secretIds.add(phoneKey);
        if (sid) {
          accountIds.add(accountDocId(sid, phoneKey));
          secretIds.add(accountDocId(sid, phoneKey));
        }
      }
    }
  }

  const deletedAccountIds: string[] = [];
  const deletedSecretIds: string[] = [];
  for (const id of accountIds) {
    await deleteDoc(sb, "app_auth_accounts", id, sid);
    deletedAccountIds.push(id);
  }
  for (const id of secretIds) {
    await deleteDoc(sb, "auth_secrets", id, sid);
    deletedSecretIds.push(id);
  }
  return { deletedAccountIds, deletedSecretIds };
}

export async function queryDocs(
  sb: SupabaseClient,
  collection: string,
  filters: Array<{ column: string; op: string; value: unknown }> = [],
  limit = 50,
): Promise<Array<{ id: string; data: Record<string, unknown> }>> {
  // Prefer JSON filters via RPC-less postgrest: filter school_id when present.
  let q = sb.from("app_documents").select("doc_id, data, school_id").eq(
    "collection",
    collection,
  );
  for (const f of filters) {
    if (f.column === "schoolId" && f.op === "eq") {
      q = q.eq("school_id", String(f.value));
    }
  }
  q = q.limit(limit);
  const { data, error } = await q;
  if (error) throw error;

  let rows = (data || []).map((row) => ({
    id: row.doc_id as string,
    data: { ...(row.data as Record<string, unknown>) },
  }));

  for (const f of filters) {
    if (f.column === "schoolId") continue;
    rows = rows.filter((r) => {
      const v = r.data[f.column];
      if (f.op === "eq") return v === f.value;
      return true;
    });
  }
  return rows;
}

export function profileFromAccount(
  username: string,
  data: Record<string, unknown>,
) {
  return {
    username: (data.username as string) || username,
    roleKey: data.roleKey as string,
    email: (data.email as string) || null,
    phone: (data.phone as string) || null,
    schoolId: (data.schoolId as string) || null,
    fullName: (data.fullName as string) || null,
    linkedStudentIds: (data.linkedStudentIds as string[]) || [],
    linkedTeacherId: (data.linkedTeacherId as string) || null,
    linkedAdminId: (data.linkedAdminId as string) || null,
    linkedDriverId: (data.linkedDriverId as string) || null,
    linkedStudentId: (data.linkedStudentId as string) || null,
    assignedClass: (data.assignedClass as string) || "",
    assignedClassNames: Array.isArray(data.assignedClassNames)
      ? (data.assignedClassNames as string[])
      : [],
    classAssignments: Array.isArray(data.classAssignments)
      ? data.classAssignments
      : [],
    mustChangePassword: !!data.mustChangePassword,
    staffRoles: normalizeStaffRoles(data.staffRoles),
    staffPermissions: Array.isArray(data.staffPermissions)
      ? data.staffPermissions.map((p) => String(p || "")).filter(Boolean)
      : [],
    claimsVersion: Number(data.claimsVersion) || 0,
  };
}

export function claimsFor(profile: Record<string, unknown>) {
  const staffRoles = normalizeStaffRoles(profile.staffRoles);
  return {
    role: profile.roleKey,
    // Always uppercase so RLS school_id checks match client writes.
    schoolId: String(profile.schoolId || "").trim().toUpperCase(),
    username: normalizeUsername(profile.username),
    linkedStudentId: profile.linkedStudentId || "",
    linkedTeacherId: profile.linkedTeacherId || "",
    linkedDriverId: profile.linkedDriverId || "",
    linkedStudentIds: uniqueStrings(profile.linkedStudentIds || []),
    linkedClassNames: uniqueStrings(profile.linkedClassNames || []),
    linkedStudentNames: uniqueStrings(profile.linkedStudentNames || []),
    assignedClassNames: uniqueStrings(profile.assignedClassNames || []),
    // RBAC: combined permission set of all staff roles. The admin (school
    // owner) role is treated as all-permissions directly in SQL/UI, so its
    // claims stay small.
    staffRoles,
    permissions: permissionsFromProfile(profile),
    claimsVersion: Number(profile.claimsVersion) || 0,
  };
}

/**
 * Blocks login for schools that are inactive, suspended, or past their
 * subscription expiry. Platform-owner management happens outside RBAC, so
 * nobody (including the school admin) can sign in to a blocked school.
 */
export async function assertSchoolAccessible(
  sb: SupabaseClient,
  schoolId: string,
): Promise<Record<string, unknown> | null> {
  const school = await getDoc(sb, "school_registry", schoolId);
  if (!school) return null; // Legacy schools without a registry doc stay usable.
  const status = String(school.status || "active").toLowerCase();
  if (status !== "active") {
    throw new Error("school_blocked");
  }
  const expiresRaw = school.subscriptionExpiresAt;
  if (typeof expiresRaw === "string" && expiresRaw) {
    const expires = Date.parse(expiresRaw);
    if (!Number.isNaN(expires) && Date.now() > expires) {
      throw new Error("school_blocked");
    }
  }
  return school;
}

/** School-set first-login password (`{year}` → current year). Empty = disabled. */
export function resolvedStudentPortalTempPassword(
  school: Record<string, unknown> | null | undefined,
): string {
  const portal = school?.studentPortal && typeof school.studentPortal === "object"
    ? school.studentPortal as Record<string, unknown>
    : {};
  const template = String(portal.tempPasswordTemplate || "").trim();
  if (!template) return "";
  return template.split("{year}").join(String(new Date().getFullYear())).trim();
}

/**
 * Students may sign in with the school template only when the cloud account
 * has no stored secret yet. A unique Reset password hash must stay until
 * the student changes it — `mustChangePassword` must not reopen the template
 * as a login that overwrites that hash.
 */
export function studentMayUsePortalTempPassword(
  _account: Record<string, unknown> | null | undefined,
  hasStoredSecret: boolean,
): boolean {
  return !hasStoredSecret;
}

/** Profile upserts must not replace a live login hash unless Reset password said so. */
export function shouldReplaceLoginSecret(opts: {
  replacePassword?: boolean;
  hasExistingSecret: boolean;
}): boolean {
  if (!opts.hasExistingSecret) return true;
  return opts.replacePassword === true;
}

/** Empty client arrays must not wipe stored parent/child links. */
export function mergeLinkedIds(
  incoming: unknown,
  existing: unknown,
): string[] {
  if (Array.isArray(incoming) && incoming.length > 0) {
    return uniqueStrings(incoming);
  }
  if (Array.isArray(existing) && existing.length > 0) {
    return uniqueStrings(existing);
  }
  return [];
}

export function mergeOptionalId(
  incoming: unknown,
  existing: unknown,
): string | null {
  const next = String(incoming ?? "").trim();
  if (next) return next;
  const prev = String(existing ?? "").trim();
  return prev || null;
}

/** Login and Reset password must match the stored username or phone. */
export function accountMatchesLoginIdentifier(
  data: Record<string, unknown>,
  docId: string,
  identifier: string,
): boolean {
  if (usernamesMatch(data.username || docId, identifier)) return true;
  const phone = String(data.phone || "").trim();
  return !!phone && usernamesMatch(phone, identifier);
}

export function loginSecretUsername(
  account: Record<string, unknown>,
  docId: string,
): string {
  const stored = String(account.username || "").trim();
  if (isDualDeskUsername(stored)) return normalizeUsername(stored);
  const fromStored = accountUsernameKey(stored);
  if (fromStored) return fromStored;
  return accountUsernameKey(docId) || normalizeUsername(docId);
}

/** Reset password keeps the live profile; it only stamps mustChangePassword. */
export function passwordResetProfile(
  existing: Record<string, unknown>,
): Record<string, unknown> {
  const { password: _password, passwordHash: _hash, ...rest } = existing;
  return {
    ...rest,
    mustChangePassword: true,
    updatedAt: new Date().toISOString(),
  };
}

function accountRichness(data: Record<string, unknown>): number {
  return normalizeStaffRoles(data.staffRoles).length * 10 +
    ((Array.isArray(data.assignedClassNames)
      ? data.assignedClassNames
      : []).length) * 5 +
    ((Array.isArray(data.linkedStudentIds) ? data.linkedStudentIds : []).length) *
      5 +
    (String(data.linkedTeacherId || "").trim() ? 3 : 0) +
    (String(data.linkedStudentId || "").trim() ? 3 : 0) +
    (String(data.linkedDriverId || "").trim() ? 3 : 0) +
    (String(data.email || "").trim() ? 1 : 0) +
    (String(data.fullName || "").trim() ? 1 : 0);
}

function accountAgeStamp(data: Record<string, unknown>): string {
  return String(data.createdAt || data.updatedAt || "");
}

export function accountHasStaffDesk(data: Record<string, unknown>): boolean {
  return normalizeStaffRoles(data.staffRoles).length > 0;
}

/**
 * Teacher vs Administration Staff tiles share cloud roleKey `teacher`.
 * When both desks reuse one phone, pick by the login tile — not richness.
 */
export function pickDeskAccount(
  candidates: Array<{ id: string; data: Record<string, unknown> }>,
  preferStaff?: boolean | null,
  identifier?: unknown,
): { id: string; data: Record<string, unknown> } | null {
  if (!candidates.length) return null;
  const raw = normalizeUsername(identifier);
  if (isDualDeskUsername(raw)) {
    const exact = candidates.filter((c) =>
      normalizeUsername(c.data.username) === raw ||
      normalizeUsername(c.id).endsWith(`__${raw}`)
    );
    if (exact.length) return pickRicherAccount(exact);
  }
  if (preferStaff === true) {
    const staff = candidates.filter((c) => accountHasStaffDesk(c.data));
    if (staff.length) return pickRicherAccount(staff);
  } else if (preferStaff === false) {
    const classroom = candidates.filter((c) => !accountHasStaffDesk(c.data));
    if (classroom.length) return pickRicherAccount(classroom);
  }
  return pickRicherAccount(candidates);
}

/** A SCHOOL__phone ghost from an old Reset password must not beat the live row. */
export function pickRicherAccount(
  candidates: Array<{ id: string; data: Record<string, unknown> }>,
): { id: string; data: Record<string, unknown> } | null {
  if (!candidates.length) return null;
  return [...candidates].sort((a, b) => {
    const rich = accountRichness(b.data) - accountRichness(a.data);
    if (rich !== 0) return rich;
    const ageA = accountAgeStamp(a.data);
    const ageB = accountAgeStamp(b.data);
    if (ageA && ageB && ageA !== ageB) return ageA < ageB ? -1 : 1;
    return a.id.localeCompare(b.id);
  })[0] ?? null;
}

export function hasUsableLoginSecret(
  secrets: Array<Record<string, unknown> | null | undefined>,
  account?: Record<string, unknown> | null,
): boolean {
  for (const secret of secrets) {
    const hash = typeof secret?.passwordHash === "string"
      ? secret.passwordHash
      : "";
    if (hash.startsWith("$2") || hash.startsWith("sha256:")) return true;
  }
  const accountHash = typeof account?.passwordHash === "string"
    ? account.passwordHash
    : "";
  if (accountHash.length > 0) return true;
  const legacy = typeof account?.password === "string" ? account.password : "";
  return legacy.length > 0;
}

/** Passwords a first-login student may use (school template + current default). */
export function acceptedStudentFirstLoginPasswords(
  school: Record<string, unknown> | null | undefined,
): string[] {
  const values = [
    resolvedStudentPortalTempPassword(school),
  ];
  const out: string[] = [];
  const seen = new Set<string>();
  for (const raw of values) {
    const value = String(raw || "").trim();
    if (value.length < MIN_PASSWORD_LENGTH || seen.has(value)) continue;
    // Do not skip denylisted templates: live schools still use Welcome12!
    // as the first-login password. Policy applies on password change.
    seen.add(value);
    out.push(value);
  }
  return out;
}

function studentPortalCanLogin(
  data: Record<string, unknown> | null | undefined,
): boolean {
  if (!data) return false;
  if (data.isActive === false) return false;
  const status = String(data.portalAccountStatus || "").trim().toLowerCase();
  if (
    status === "inactive" ||
    status === "suspended" ||
    status === "graduated" ||
    status === "transferred"
  ) {
    return false;
  }
  return String(data.loginUsername || "").trim().length > 0;
}

export function parseGradeNumber(gradeLabel: unknown): number | null {
  const trimmed = String(gradeLabel ?? "").trim();
  if (!trimmed) return null;
  if (/^\d{1,2}$/.test(trimmed)) {
    const direct = Number(trimmed);
    return Number.isFinite(direct) ? direct : null;
  }
  const match = trimmed.match(/(\d{1,2})/);
  if (!match) return null;
  const parsed = Number(match[1]);
  return Number.isFinite(parsed) ? parsed : null;
}

/** Why this enrolled student may not sign in, or null when the portal grade allows it. */
export function studentPortalLoginBlock(
  school: Record<string, unknown> | null | undefined,
  student: Record<string, unknown>,
): "account_inactive" | "portal_disabled" | "portal_grade" | null {
  if (student.isActive === false) return "account_inactive";
  const status = String(student.portalAccountStatus || "").trim().toLowerCase();
  if (
    status === "inactive" ||
    status === "suspended" ||
    status === "graduated" ||
    status === "transferred"
  ) {
    return "account_inactive";
  }
  const portal = school?.studentPortal && typeof school.studentPortal === "object"
    ? school.studentPortal as Record<string, unknown>
    : {};
  if (portal.enabled === false) return "portal_disabled";
  const minimum = Number(portal.minimumGrade ?? 7);
  const grade = parseGradeNumber(student.grade);
  if (!Number.isFinite(minimum) || grade == null || grade < minimum) {
    return "portal_grade";
  }
  return null;
}

export async function findStudentRegistryForLogin(
  sb: SupabaseClient,
  identifier: string,
  schoolId: string,
  options?: { includeBlocked?: boolean },
): Promise<{ id: string; data: Record<string, unknown> } | null> {
  const sid = String(schoolId || "").trim().toUpperCase();
  const raw = String(identifier || "").trim();
  if (!sid || !raw) return null;
  const username = normalizeUsername(raw);

  for (const candidate of studentRegistryIdCandidates(raw)) {
    const byId = await getDoc(sb, "student_registry", candidate, sid);
    if (byId && (options?.includeBlocked || studentPortalCanLogin(byId))) {
      const recSchool = String(byId.schoolId || "").trim().toUpperCase();
      if (!recSchool || recSchool === sid) {
        const login = String(byId.loginUsername || "").trim();
        const rid = String(byId.studentId || candidate).trim().toUpperCase();
        if (
          usernamesMatch(login, raw) ||
          studentIdsMatch(rid, raw) ||
          studentIdsMatch(rid, candidate)
        ) {
          return { id: rid || candidate, data: byId };
        }
      }
    }
  }

  const { data: rows, error } = await sb
    .from("app_documents")
    .select("doc_id, data")
    .eq("collection", "student_registry")
    .eq("school_id", sid)
    .filter("data->>loginUsername", "ilike", username)
    .limit(8);
  if (error) throw error;
  for (const row of rows || []) {
    const data = { ...(row.data as Record<string, unknown>) };
    if (!options?.includeBlocked && !studentPortalCanLogin(data)) continue;
    const recSchool = String(data.schoolId || "").trim().toUpperCase();
    if (recSchool && recSchool !== sid) continue;
    if (!usernamesMatch(data.loginUsername, raw)) continue;
    const id = String(data.studentId || row.doc_id || "").trim().toUpperCase();
    return { id: id || String(row.doc_id), data };
  }

  for (const candidate of studentRegistryIdCandidates(raw)) {
    const { data: idRows, error: idError } = await sb
      .from("app_documents")
      .select("doc_id, data")
      .eq("collection", "student_registry")
      .eq("school_id", sid)
      .filter("data->>studentId", "ilike", candidate)
      .limit(8);
    if (idError) throw idError;
    for (const row of idRows || []) {
      const data = { ...(row.data as Record<string, unknown>) };
      if (!options?.includeBlocked && !studentPortalCanLogin(data)) continue;
      const recSchool = String(data.schoolId || "").trim().toUpperCase();
      if (recSchool && recSchool !== sid) continue;
      const id = String(data.studentId || row.doc_id || "").trim().toUpperCase();
      if (!studentIdsMatch(id, raw) && !studentIdsMatch(id, candidate)) {
        continue;
      }
      return { id: id || String(row.doc_id), data };
    }
  }
  return null;
}

export async function provisionStudentAccountFromRegistry(
  sb: SupabaseClient,
  schoolId: string,
  student: Record<string, unknown>,
  password: string,
): Promise<{ id: string; data: Record<string, unknown> }> {
  const username = normalizeUsername(student.loginUsername);
  const studentId = String(student.studentId || "").trim().toUpperCase();
  const sid = String(schoolId || "").trim().toUpperCase();
  const docId = accountDocId(sid, username);
  const profile: Record<string, unknown> = {
    username,
    roleKey: "student",
    schoolId: sid,
    email: null,
    phone: null,
    fullName: String(student.fullName || student.name || "").trim() || null,
    linkedStudentId: studentId || null,
    linkedStudentIds: studentId ? [studentId] : [],
    mustChangePassword: true,
    firstLoginCompleted: false,
    updatedAt: new Date().toISOString(),
  };
  await upsertSecret(sb, username, password, sid);
  await upsertDoc(sb, "app_auth_accounts", docId, profile, sid);
  return { id: docId, data: profile };
}

export function syntheticEmail(username: string, schoolId: string): string {
  const u = normalizeUsername(username).replace(/[^a-z0-9._+-]/g, "_");
  // Domain labels only allow letters, digits, and interior hyphens.
  const s = String(schoolId || "school")
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 63) || "school";
  return `${u}@${s}.mayabela.local`;
}

export function clientIp(req: Request): string {
  return (
    req.headers.get("cf-connecting-ip") ||
    req.headers.get("x-real-ip") ||
    req.headers.get("x-forwarded-for")?.split(",")[0]?.trim() ||
    "unknown"
  );
}

export async function assertNotRateLimited(
  sb: SupabaseClient,
  bucketKey: string,
  limit: number = LOGIN_RATE_LIMIT,
  windowMs: number = LOGIN_RATE_WINDOW_MS,
): Promise<void> {
  const { data, error } = await sb.rpc("auth_rate_limit_hit", {
    p_bucket_key: bucketKey,
    p_limit: limit,
    p_window_ms: windowMs,
  });
  if (error) throw error;
  if (data !== true) {
    throw new Error("rate_limited");
  }
}

export async function assertPlatformOwnerCallAllowed(
  sb: SupabaseClient,
  req: Request,
): Promise<void> {
  const ip = clientIp(req);
  await assertNotRateLimited(
    sb,
    `platform_pin_check_${ip}`,
    PLATFORM_PIN_CHECK_LIMIT,
    PLATFORM_AUTHED_RATE_WINDOW_MS,
  );
}

export async function assertPlatformAuthedRateLimit(
  sb: SupabaseClient,
  req: Request,
  operation: string,
): Promise<void> {
  await assertNotRateLimited(
    sb,
    `${operation}_${clientIp(req)}`,
    PLATFORM_AUTHED_RATE_LIMIT,
    PLATFORM_AUTHED_RATE_WINDOW_MS,
  );
}

async function sha256Hex(text: string): Promise<string> {
  const bytes = new TextEncoder().encode(text);
  const hash = await crypto.subtle.digest("SHA-256", bytes);
  return [...new Uint8Array(hash)]
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
}

function constantTimeStringEqual(a: string, b: string): boolean {
  let diff = a.length ^ b.length;
  const length = Math.max(a.length, b.length);
  for (let i = 0; i < length; i += 1) {
    diff |= (a.charCodeAt(i) || 0) ^ (b.charCodeAt(i) || 0);
  }
  return diff === 0;
}

/** `sha256:<salt>:<hex>` as written by PasswordHashService (`salt::password`). */
async function verifyLegacySha256(plain: string, stored: string): Promise<boolean> {
  if (!stored.startsWith("sha256:")) return false;
  const body = stored.slice("sha256:".length);
  const parts = body.split(":");
  if (parts.length !== 2 || !parts[0] || !parts[1]) return false;
  const digest = await sha256Hex(`${parts[0]}::${plain}`);
  return constantTimeStringEqual(digest, parts[1]);
}

function passwordHashRank(data: Record<string, unknown> | null | undefined): number {
  const hash = typeof data?.passwordHash === "string" ? data.passwordHash : "";
  if (hash.startsWith("$2")) return 2;
  if (hash.startsWith("sha256:")) return 1;
  return 0;
}

/**
 * Pick the secret row login should verify.
 * An empty shell written at the school-scoped id must not hide a legacy
 * row that still has the hash. A real bcrypt hash wins over an older
 * sha256 hash so a changed password cannot be bypassed.
 */
export function chooseLoginSecrets(
  rows: Array<{ schoolId?: string | null; data: Record<string, unknown> }>,
  schoolId: string,
): Record<string, unknown>[] {
  const sid = String(schoolId || "").trim().toUpperCase();
  const kept: Record<string, unknown>[] = [];
  for (const row of rows) {
    const data = row?.data;
    if (!data || typeof data !== "object") continue;
    const columnSchool = String(row.schoolId || "").trim().toUpperCase();
    const dataSchool = String(data.schoolId || "").trim().toUpperCase();
    const effective = columnSchool || dataSchool;
    if (sid && effective && effective !== sid) continue;
    kept.push(data);
  }
  if (!kept.length) return [];
  kept.sort((a, b) => passwordHashRank(b) - passwordHashRank(a));
  const bestRank = passwordHashRank(kept[0]);
  const pool = bestRank > 0
    ? kept.filter((data) => passwordHashRank(data) === bestRank)
    : kept;
  return pool.map((data) => {
    const merged: Record<string, unknown> = { ...data };
    for (const row of kept) {
      if (!merged.authUserId && row.authUserId) merged.authUserId = row.authUserId;
      if (!merged.sessionPassword && row.sessionPassword) {
        merged.sessionPassword = row.sessionPassword;
      }
    }
    return merged;
  });
}

export async function verifySecret(
  plain: string,
  secretData: Record<string, unknown> | null,
  legacyPassword: unknown,
): Promise<boolean> {
  // Denylist applies when setting a new password, not when signing in.
  // Plaintext passwords on the account document stay rejected.
  const hash = secretData && typeof secretData.passwordHash === "string"
    ? secretData.passwordHash
    : "";
  if (hash.startsWith("$2")) {
    return await bcryptCompare(plain, hash);
  }
  if (hash.startsWith("sha256:")) {
    return await verifyLegacySha256(plain, hash);
  }
  if (typeof legacyPassword === "string" && legacyPassword.startsWith("sha256:")) {
    return await verifyLegacySha256(plain, legacyPassword);
  }
  return false;
}

// bcryptjs is CommonJS; accept either the ESM default export or module namespace.
import * as bcryptModule from "https://esm.sh/bcryptjs@2.4.3";

// deno-lint-ignore no-explicit-any
const bcrypt: any = (bcryptModule as any).default ?? bcryptModule;

export async function bcryptHash(plain: string): Promise<string> {
  return bcrypt.hashSync(plain, BCRYPT_ROUNDS);
}

export async function bcryptCompare(plain: string, hash: string): Promise<boolean> {
  return bcrypt.compareSync(plain, hash);
}

export async function upsertSecret(
  sb: SupabaseClient,
  username: string,
  plainPassword: string,
  schoolId?: string | null,
): Promise<void> {
  const policy = passwordPolicyError(plainPassword, username);
  if (policy) throw new Error(policy);
  const passwordHash = await bcryptHash(plainPassword);
  const sid = String(schoolId || "").trim().toUpperCase();
  const key = accountUsernameKey(username);
  const docId = sid ? accountDocId(sid, key) : key;
  const existing = await loadSecret(sb, key, sid, docId);
  await upsertDoc(sb, "auth_secrets", docId, {
    ...(existing || {}),
    passwordHash,
    username: key,
    schoolId: sid || null,
    updatedAt: new Date().toISOString(),
  }, sid || null);
}

export async function loadLoginSecrets(
  sb: SupabaseClient,
  username: string,
  schoolId?: string | null,
  accountDocIdHint?: string | null,
): Promise<Record<string, unknown>[]> {
  const key = normalizeUsername(username);
  const phoneKey = ethiopianLoginKey(username);
  const keys = isDualDeskUsername(username)
    ? [key]
    : [...new Set([key, phoneKey].filter((k) => !!k))];
  const sid = String(schoolId || "").trim().toUpperCase();
  const ids = new Set<string>();
  if (accountDocIdHint) ids.add(String(accountDocIdHint).trim());
  for (const lookup of keys) {
    ids.add(lookup);
    if (sid) ids.add(accountDocId(sid, lookup));
  }
  const docIds = [...ids].filter((id) => id.length > 0);
  if (!docIds.length) return [];

  const { data, error } = await sb
    .from("app_documents")
    .select("doc_id, school_id, data")
    .eq("collection", "auth_secrets")
    .in("doc_id", docIds);
  if (error) throw error;

  const allowed = new Set(keys);
  const rows = (data || []).flatMap((row) => {
    const secret = { ...(row.data as Record<string, unknown>) };
    const storedName = normalizeUsername(secret.username);
    if (storedName) {
      const storedKey = ethiopianLoginKey(secret.username) || storedName;
      if (!allowed.has(storedName) && !allowed.has(storedKey)) return [];
    }
    return [{
      schoolId: (row.school_id as string) || null,
      data: secret,
    }];
  });
  return chooseLoginSecrets(rows, sid);
}

export async function loadSecret(
  sb: SupabaseClient,
  username: string,
  schoolId?: string | null,
  accountDocIdHint?: string | null,
): Promise<Record<string, unknown> | null> {
  const secrets = await loadLoginSecrets(sb, username, schoolId, accountDocIdHint);
  return secrets[0] ?? null;
}

function generateSessionPassword(): string {
  const bytes = new Uint8Array(24);
  crypto.getRandomValues(bytes);
  return "Sx1!" + btoa(String.fromCharCode(...bytes)).replace(/[+/=]/g, "x");
}

function claimsEqual(
  prev: Record<string, unknown> | null | undefined,
  next: Record<string, unknown>,
): boolean {
  if (!prev) return false;
  const keys = [
    "role",
    "schoolId",
    "username",
    "linkedStudentId",
    "linkedTeacherId",
    "linkedDriverId",
    "claimsVersion",
  ];
  for (const key of keys) {
    if (String(prev[key] ?? "") !== String(next[key] ?? "")) return false;
  }
  const listKeys = [
    "linkedStudentIds",
    "linkedClassNames",
    "linkedStudentNames",
    "assignedClassNames",
    "staffRoles",
    "permissions",
  ];
  for (const key of listKeys) {
    const a = uniqueStrings(prev[key] || []).slice().sort().join("\n");
    const b = uniqueStrings(next[key] || []).slice().sort().join("\n");
    if (a !== b) return false;
  }
  return true;
}

async function persistAuthBinding(
  sb: SupabaseClient,
  username: string,
  schoolId: string,
  binding: { authUserId: string; sessionPassword: string },
  existing?: Record<string, unknown> | null,
): Promise<void> {
  const sid = String(schoolId || "").trim().toUpperCase();
  const key = normalizeUsername(username);
  const docId = sid ? accountDocId(sid, key) : key;
  const current = existing || await loadSecret(sb, key, sid, docId);
  if (
    current &&
    current.authUserId === binding.authUserId &&
    current.sessionPassword === binding.sessionPassword
  ) {
    return;
  }
  await upsertDoc(sb, "auth_secrets", docId, {
    ...(current || {}),
    username: key,
    schoolId: sid || null,
    authUserId: binding.authUserId,
    sessionPassword: binding.sessionPassword,
    updatedAt: new Date().toISOString(),
  }, sid || null);
}

/**
 * Ensures a GoTrue user exists and returns a password that can be used with
 * signInWithPassword. The school password is never used for Auth.
 *
 * Warm path (typical login): reuse stored authUserId + sessionPassword and
 * skip Auth admin writes when claims are unchanged.
 */
export async function ensureAuthUser(
  sb: SupabaseClient,
  username: string,
  _password: string,
  profile: Record<string, unknown>,
  options: {
    secret?: Record<string, unknown> | null;
    forceRotate?: boolean;
    /** Skip Auth admin I/O when a session binding already exists (login hot path). */
    reuseSession?: boolean;
  } = {},
): Promise<{
  email: string;
  claims: Record<string, unknown>;
  sessionPassword: string;
  authUserId: string;
}> {
  const claims = claimsFor(profile);
  const schoolId = String(profile.schoolId || "").trim().toUpperCase();
  let email = syntheticEmail(username, schoolId);
  const secret = options.secret === undefined
    ? await loadSecret(sb, username, schoolId)
    : options.secret;
  let authUserId = String(secret?.authUserId || "").trim();
  let sessionPassword = String(secret?.sessionPassword || "");

  if (authUserId) {
    try {
      const { data } = await sb.auth.admin.getUserById(authUserId);
      const live = String(data.user?.email || "").trim();
      if (live) email = live;
    } catch {
      /* keep synthetic login email */
    }
  }

  if (
    authUserId &&
    sessionPassword &&
    !options.forceRotate &&
    options.reuseSession
  ) {
    return { email, claims, sessionPassword, authUserId };
  }

  if (!authUserId) {
    const found = await findAuthUserByEmail(sb, email);
    if (found) authUserId = found.id;
  }
  if (!authUserId) {
    const extra = String(profile.email || "").trim().toLowerCase();
    if (extra && extra !== email) {
      const byReal = await findAuthUserByEmail(sb, extra);
      if (byReal) authUserId = byReal.id;
    }
  }

  if (!sessionPassword || options.forceRotate) {
    sessionPassword = generateSessionPassword();
  }

  const userMeta = {
    fullName: profile.fullName,
    username,
  };

  if (authUserId) {
    const shouldSetPassword = options.forceRotate || !secret?.sessionPassword;
    if (!shouldSetPassword) {
      const { data } = await sb.auth.admin.getUserById(authUserId);
      if (!claimsEqual(data.user?.app_metadata as Record<string, unknown>, claims)) {
        const { error } = await sb.auth.admin.updateUserById(authUserId, {
          app_metadata: claims,
          user_metadata: userMeta,
          email_confirm: true,
        });
        if (error) throw error;
      }
      await persistAuthBinding(
        sb,
        username,
        schoolId,
        { authUserId, sessionPassword },
        secret,
      );
      return { email, claims, sessionPassword, authUserId };
    }
    const { error } = await sb.auth.admin.updateUserById(authUserId, {
      password: sessionPassword,
      app_metadata: claims,
      user_metadata: userMeta,
      email_confirm: true,
    });
    if (error) throw error;
  } else {
    const { data, error } = await sb.auth.admin.createUser({
      email,
      password: sessionPassword,
      email_confirm: true,
      app_metadata: claims,
      user_metadata: userMeta,
    });
    if (error) {
      const already = /already (been )?registered|email_exists|already exists/i
        .test(error.message || "");
      const raced = await findAuthUserByEmail(sb, email);
      if (!raced) {
        if (already) {
          throw new Error(
            "This admin email is already on the account. Try logging in with the password you just saved.",
          );
        }
        throw error;
      }
      authUserId = raced.id;
      const { error: updErr } = await sb.auth.admin.updateUserById(authUserId, {
        password: sessionPassword,
        app_metadata: claims,
        user_metadata: userMeta,
        email_confirm: true,
      });
      if (updErr) throw updErr;
    } else if (!data.user) {
      throw new Error("Failed to create auth user.");
    } else {
      authUserId = data.user.id;
    }
  }

  await persistAuthBinding(
    sb,
    username,
    schoolId,
    { authUserId, sessionPassword },
    secret,
  );
  return { email, claims, sessionPassword, authUserId };
}

export async function findAuthUserByEmail(
  sb: SupabaseClient,
  email: string,
): Promise<{ id: string } | null> {
  const target = email.trim().toLowerCase();
  if (!target) return null;

  try {
    const { data, error } = await sb.rpc("auth_user_id_for_email", {
      p_email: target,
    });
    if (!error && data) return { id: String(data) };
  } catch {
    /* RPC may not be applied yet — fall through to Admin API. */
  }

  const url = (Deno.env.get("SUPABASE_URL") || "").replace(/\/$/, "");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";
  if (url && key) {
    const res = await fetch(
      `${url}/auth/v1/admin/users?email=${encodeURIComponent(target)}&page=1&per_page=50`,
      { headers: { Authorization: `Bearer ${key}`, apikey: key } },
    );
    if (res.ok) {
      const body = await res.json();
      const users = Array.isArray(body?.users)
        ? body.users
        : Array.isArray(body)
        ? body
        : [];
      const hit = users.find((u: { email?: string; id?: string }) =>
        (u.email || "").toLowerCase() === target
      );
      if (hit?.id) return { id: String(hit.id) };
    }
  }

  for (let page = 1; page <= 25; page++) {
    const { data, error } = await sb.auth.admin.listUsers({
      page,
      perPage: 200,
    });
    if (error) break;
    const users = data?.users || [];
    const hit = users.find((u) => (u.email || "").toLowerCase() === target);
    if (hit?.id) return { id: hit.id };
    if (users.length < 200) break;
  }
  return null;
}

export function normalizeClassNameKey(name: string): string {
  return String(name || "")
    .trim()
    .toUpperCase()
    .replace(/\s+/g, "")
    .replace(/^GRADE/, "");
}

export function classNamesEquivalent(a: string, b: string): boolean {
  const left = normalizeClassNameKey(a);
  const right = normalizeClassNameKey(b);
  return left.length > 0 && left === right;
}

export function expandClassNameAliases(name: string): string[] {
  const raw = String(name || "").trim();
  if (!raw) return [];
  const aliases = [raw, raw.replace(/\s+/g, " ")];
  const compact = raw.replace(/\s+/g, " ");
  const numbered = compact.match(/^(?:Grade\s*)?(\d+)\s*([A-Za-z]{1,3})$/i);
  if (numbered) {
    const n = numbered[1];
    const s = numbered[2];
    aliases.push(`${n}${s}`, `Grade ${n}${s}`, `Grade ${n} ${s}`);
  }
  return uniqueStrings(aliases, 8);
}

export function classNamesFromTeacherData(data: Record<string, unknown> | null): string[] {
  const homeroom: string[] = [];
  const rest: string[] = [];
  const add = (raw: unknown, isHomeroom = false) => {
    const name = String(raw || "").trim();
    if (!name) return;
    (isHomeroom ? homeroom : rest).push(name);
  };
  if (!data) return [];
  if (typeof data.assignedClass === "string") {
    for (const part of data.assignedClass.split(",")) add(part);
  }
  if (Array.isArray(data.assignedClassNames)) {
    for (const name of data.assignedClassNames) add(name);
  }
  if (Array.isArray(data.classAssignments)) {
    for (const row of data.classAssignments as Array<Record<string, unknown>>) {
      add(
        row?.className,
        String(row?.role || "") === "homeroomTeacher",
      );
    }
  }
  // Homeroom first, then Grade/compact aliases, so SQL exact-match JWT checks
  // and the 30-claim cap cannot drop the class the teacher edits.
  const ordered = [...homeroom, ...rest];
  const expanded: string[] = [];
  for (const name of ordered) expanded.push(...expandClassNameAliases(name));
  return uniqueStrings(expanded);
}

export async function findTeacherRegistryRecord(
  sb: SupabaseClient,
  opts: {
    teacherId?: string;
    username?: string;
    phone?: string;
    schoolId: string;
  },
): Promise<Record<string, unknown> | null> {
  const sid = String(opts.schoolId || "").trim().toUpperCase();
  const teacherId = String(opts.teacherId || "").trim().toUpperCase();
  if (teacherId && sid) {
    const tea = await getDoc(sb, "teacher_registry", teacherId, sid);
    if (tea) {
      const recSchool = String(tea.schoolId || "").trim().toUpperCase();
      if (!recSchool || recSchool === sid) return tea;
    }
  }
  const username = normalizeUsername(opts.username);
  const phoneKey = ethiopianLoginKey(opts.phone);
  if (!sid || (!username && !phoneKey)) return null;
  if (username) {
    const { data: rows, error } = await sb
      .from("app_documents")
      .select("data")
      .eq("collection", "teacher_registry")
      .eq("school_id", sid)
      .filter("data->>loginUsername", "ilike", username)
      .limit(8);
    if (error) throw error;
    for (const row of rows || []) {
      const data = (row.data || {}) as Record<string, unknown>;
      if (usernamesMatch(data.loginUsername, username)) return data;
    }
  }
  const { data: all, error: scanErr } = await sb
    .from("app_documents")
    .select("data")
    .eq("collection", "teacher_registry")
    .eq("school_id", sid)
    .limit(500);
  if (scanErr) throw scanErr;
  for (const row of all || []) {
    const data = (row.data || {}) as Record<string, unknown>;
    if (username && (
      usernamesMatch(data.loginUsername, username) ||
      usernamesMatch(data.username, username)
    )) {
      return data;
    }
    if (phoneKey && ethiopianLoginKey(data.phone) === phoneKey) return data;
  }
  return null;
}

export function classTimetableDocId(className: string): string {
  const aliases = expandClassNameAliases(className);
  let pick = String(className || "").trim();
  const gradeCompact = /^Grade\s+\d+[A-Za-z]/i;
  for (const alias of aliases) {
    if (gradeCompact.test(alias) && !gradeCompact.test(pick)) pick = alias;
  }
  if (!pick && aliases.length) pick = aliases[0];
  return pick.replace(/[^a-zA-Z0-9_-]/g, "_");
}

export async function teacherMayPublishClassTimetable(
  sb: SupabaseClient,
  meta: Record<string, unknown>,
  className: string,
  schoolId: string,
): Promise<boolean> {
  const role = String(meta.role || meta.roleKey || "").trim().toLowerCase();
  if (role === "admin") return true;
  const staffRoles = Array.isArray(meta.staffRoles)
    ? (meta.staffRoles as unknown[]).map((r) => String(r))
    : [];
  const permissions = Array.isArray(meta.permissions)
    ? (meta.permissions as unknown[]).map((p) => String(p))
    : [];
  if (
    staffRoles.includes("full_access") ||
    staffRoles.includes("principal") ||
    staffRoles.includes("vice_president") ||
    staffRoles.includes("vice_principal") ||
    permissions.includes("manage_timetables")
  ) {
    return true;
  }
  if (role !== "teacher") return false;
  const jwtClasses = Array.isArray(meta.assignedClassNames)
    ? (meta.assignedClassNames as unknown[]).map((n) => String(n))
    : [];
  if (jwtClasses.some((name) => classNamesEquivalent(name, className))) {
    return true;
  }
  const tea = await findTeacherRegistryRecord(sb, {
    teacherId: String(meta.linkedTeacherId || ""),
    username: String(meta.username || ""),
    phone: String(meta.phone || ""),
    schoolId,
  });
  return classNamesFromTeacherData(tea).some((name) =>
    classNamesEquivalent(name, className),
  );
}

export async function enrichAccessProfile(
  sb: SupabaseClient,
  profile: Record<string, unknown>,
): Promise<Record<string, unknown>> {
  const enriched: Record<string, unknown> = {
    ...profile,
    linkedStudentIds: uniqueStrings(profile.linkedStudentIds || []),
    linkedClassNames: uniqueStrings(profile.linkedClassNames || []),
    linkedStudentNames: uniqueStrings(profile.linkedStudentNames || []),
    assignedClassNames: uniqueStrings(profile.assignedClassNames || []),
  };

  const username = normalizeUsername(enriched.username);
  const schoolId = String(enriched.schoolId || "").trim();
  const roleKey = enriched.roleKey;

  if (roleKey === "parent" && username) {
    const ids = new Set(
      ((enriched.linkedStudentIds as string[]) || []).map((id) =>
        String(id).trim().toUpperCase()
      ),
    );
    const hasClassNames =
      ((enriched.linkedClassNames as string[]) || []).length > 0;
    // Always scan approved parent_link_requests. Login used to take the first
    // 200 school-wide rows, so this parent's approval could be missing on a
    // new phone even after staff approved it.
    if (schoolId) {
      const { data: linkRows, error: linkError } = await sb
        .from("app_documents")
        .select("data")
        .eq("collection", "parent_link_requests")
        .eq("school_id", schoolId)
        .eq("data->>status", "approved")
        .limit(500);
      if (linkError) throw linkError;
      for (const row of linkRows || []) {
        const data = (row.data || {}) as Record<string, unknown>;
        if (!usernamesMatch(data.parentUsername, username)) continue;
        const studentId = String(data.studentId || "").trim().toUpperCase();
        if (studentId) ids.add(studentId);
      }
    }
    const expanded = new Set<string>();
    for (const id of ids) {
      for (const candidate of studentRegistryIdCandidates(id)) {
        expanded.add(candidate);
      }
    }
    enriched.linkedStudentIds = uniqueStrings([...expanded]);

    if (!hasClassNames || !((enriched.linkedStudentNames as string[]) || []).length) {
      const classNames = new Set<string>(
        (enriched.linkedClassNames as string[]) || [],
      );
      const studentNames = new Set<string>(
        (enriched.linkedStudentNames as string[]) || [],
      );
      const seen = new Set<string>();
      for (const studentId of ids) {
        const found = await findStudentRegistryRecord(sb, studentId, schoolId);
        const stu = found?.data;
        const resolved = String(found?.id || studentId).trim().toUpperCase();
        if (seen.has(resolved)) continue;
        seen.add(resolved);
        if (!stu) continue;
        if (schoolId && stu.schoolId && String(stu.schoolId).trim().toUpperCase() !== schoolId) {
          continue;
        }
        if (stu.className) classNames.add(String(stu.className).trim());
        const fullName = String(stu.fullName || stu.name || "").trim();
        if (fullName) studentNames.add(fullName);
      }
      enriched.linkedClassNames = uniqueStrings([...classNames]);
      enriched.linkedStudentNames = uniqueStrings([...studentNames]);
    }
  }

  if (roleKey === "teacher") {
    const names = new Set<string>(
      ((enriched.assignedClassNames as string[]) || []).map((n) => String(n).trim()),
    );
    for (const name of classNamesFromTeacherData(profile)) {
      if (name) names.add(name);
    }
    const tea = await findTeacherRegistryRecord(sb, {
      teacherId: String(enriched.linkedTeacherId || ""),
      username,
      phone: String(enriched.phone || ""),
      schoolId,
    });
    if (tea) {
      for (const name of classNamesFromTeacherData(tea)) {
        if (name) names.add(name);
      }
      const registryId = String(tea.teacherId || "").trim().toUpperCase();
      if (registryId && !String(enriched.linkedTeacherId || "").trim()) {
        enriched.linkedTeacherId = registryId;
      }
    }
    enriched.assignedClassNames = uniqueStrings([
      ...classNamesFromTeacherData({
        classAssignments: tea?.classAssignments,
        assignedClassNames: [...names],
      }),
    ]);
  }

  if (roleKey === "student" && enriched.linkedStudentId) {
    enriched.linkedStudentIds = uniqueStrings([enriched.linkedStudentId]);
  }

  if (roleKey === "driver" && schoolId) {
    let resolved = String(enriched.linkedDriverId || "").trim().toUpperCase();
    if (resolved) {
      const byId = await getDoc(sb, "driver_registry", resolved, schoolId);
      resolved = byId
        ? linkedDriverIdFromRegistry(byId, resolved)
        : "";
    }
    if (!resolved) {
      const rows = await queryDocs(
        sb,
        "driver_registry",
        [{ column: "schoolId", op: "eq", value: schoolId }],
        500,
      );
      const identifiers = uniqueStrings([
        enriched.username,
        enriched.phone,
        username,
      ]);
      for (const doc of rows) {
        const hit = identifiers.some((id) =>
          driverRegistryMatchesLogin(doc.data, doc.id, id),
        );
        if (!hit) continue;
        resolved = linkedDriverIdFromRegistry(doc.data, doc.id);
        break;
      }
    }
    if (resolved) enriched.linkedDriverId = resolved;
  }

  return enriched;
}

export async function findAccountDoc(
  sb: SupabaseClient,
  identifier: string,
  roleKey: string,
  schoolId?: string | null,
  opts?: { preferStaff?: boolean | null },
): Promise<{ id: string; data: Record<string, unknown> } | null> {
  const rawKey = normalizeUsername(identifier);
  const phoneKey = ethiopianLoginKey(identifier);
  const emailKey = normalizeEmail(identifier);
  const keys = isDualDeskUsername(identifier)
    ? [rawKey]
    : [...new Set([phoneKey, rawKey].filter((k) => !!k))];
  const sid = String(schoolId || "").trim().toUpperCase();
  const preferStaff = opts?.preferStaff ?? null;
  const pick = (
    list: Array<{ id: string; data: Record<string, unknown> }>,
  ) => pickDeskAccount(list, preferStaff, identifier);

  const roleOk = (data: Record<string, unknown>) =>
    !roleKey || data.roleKey === roleKey;

  // Prefer school-scoped account ids: SCHOOLID__username
  if (sid) {
    const candidates: Array<{ id: string; data: Record<string, unknown> }> = [];
    const seen = new Set<string>();
    const add = (
      hit: { id: string; data: Record<string, unknown> } | null,
    ) => {
      if (!hit || seen.has(hit.id) || !roleOk(hit.data)) return;
      seen.add(hit.id);
      candidates.push(hit);
    };

    for (const lookupKey of keys) {
      const compositeId = accountDocId(sid, lookupKey);
      const composite = await getDoc(sb, "app_auth_accounts", compositeId, sid);
      if (composite) add({ id: compositeId, data: composite });
    }

    for (const hit of [...candidates]) {
      add(
        await findAccountByLinkedField(
          sb,
          sid,
          roleKey,
          "linkedTeacherId",
          hit.data.linkedTeacherId,
        ),
      );
      add(
        await findAccountByLinkedField(
          sb,
          sid,
          roleKey,
          "linkedStudentId",
          hit.data.linkedStudentId,
        ),
      );
      add(
        await findAccountByLinkedField(
          sb,
          sid,
          roleKey,
          "linkedDriverId",
          hit.data.linkedDriverId,
        ),
      );
    }

    if (roleKey === "student") {
      for (const id of studentRegistryIdCandidates(identifier)) {
        const { data: linkedRows, error: linkedError } = await sb
          .from("app_documents")
          .select("doc_id, data")
          .eq("collection", "app_auth_accounts")
          .eq("school_id", sid)
          .filter("data->>linkedStudentId", "ilike", id)
          .limit(8);
        if (linkedError) throw linkedError;
        for (const row of linkedRows || []) {
          const data = { ...(row.data as Record<string, unknown>) };
          if (!roleOk(data)) continue;
          if (
            studentIdsMatch(data.linkedStudentId, identifier) ||
            studentIdsMatch(data.linkedStudentId, id)
          ) {
            return { id: String(row.doc_id), data };
          }
        }
      }
    }

    const inSchool = await queryDocs(
      sb,
      "app_auth_accounts",
      [{ column: "schoolId", op: "eq", value: sid }],
      500,
    );
    for (const doc of inSchool) {
      if (
        accountMatchesLoginIdentifier(doc.data, doc.id, identifier) &&
        roleOk(doc.data)
      ) {
        add({ id: doc.id, data: doc.data });
        continue;
      }
      if (
        emailKey &&
        normalizeEmail(doc.data.email) === emailKey &&
        roleOk(doc.data)
      ) {
        add({ id: doc.id, data: doc.data });
        continue;
      }
      if (
        roleKey === "student" &&
        studentIdsMatch(doc.data.linkedStudentId, identifier)
      ) {
        add({ id: doc.id, data: doc.data });
      }
    }

    // Legacy global phone doc — only if it belongs to this school.
    for (const lookupKey of keys) {
      const legacy = await getDoc(sb, "app_auth_accounts", lookupKey, sid);
      if (
        legacy &&
        roleOk(legacy) &&
        String(legacy.schoolId || "").trim().toUpperCase() === sid
      ) {
        add({ id: lookupKey, data: legacy });
      }
    }
    if (candidates.length) return pick(candidates);
    return null;
  }

  for (const lookupKey of keys) {
    const direct = await getDoc(sb, "app_auth_accounts", lookupKey);
    if (direct && roleOk(direct)) {
      return { id: lookupKey, data: direct };
    }
  }

  const snap = await queryDocs(sb, "app_auth_accounts", [], 500);
  for (const doc of snap) {
    const data = doc.data;
    if (accountMatchesLoginIdentifier(data, doc.id, identifier) && roleOk(data)) {
      return { id: doc.id, data };
    }
    if (emailKey && normalizeEmail(data.email) === emailKey && roleOk(data)) {
      return { id: doc.id, data };
    }
  }

  if (roleKey === "student") {
    for (const doc of snap) {
      if (studentIdsMatch(doc.data.linkedStudentId, identifier)) {
        return { id: doc.id, data: doc.data };
      }
    }
  }

  return null;
}

export async function findAccountByLinkedField(
  sb: SupabaseClient,
  schoolId: string,
  roleKey: string,
  field: "linkedTeacherId" | "linkedStudentId" | "linkedDriverId",
  value: unknown,
): Promise<{ id: string; data: Record<string, unknown> } | null> {
  const sid = String(schoolId || "").trim().toUpperCase();
  const target = String(value || "").trim();
  if (!sid || !target) return null;
  const roleOk = (data: Record<string, unknown>) =>
    !roleKey || data.roleKey === roleKey;
  const idsMatch = (stored: unknown) =>
    field === "linkedStudentId"
      ? studentIdsMatch(stored, target)
      : String(stored || "").trim().toUpperCase() === target.toUpperCase();

  const { data: rows, error } = await sb
    .from("app_documents")
    .select("doc_id, data")
    .eq("collection", "app_auth_accounts")
    .eq("school_id", sid)
    .filter(`data->>${field}`, "ilike", target)
    .limit(8);
  if (error) throw error;
  const matches: Array<{ id: string; data: Record<string, unknown> }> = [];
  const seen = new Set<string>();
  const add = (id: string, data: Record<string, unknown>) => {
    if (!id || seen.has(id) || !roleOk(data) || !idsMatch(data[field])) return;
    seen.add(id);
    matches.push({ id, data });
  };
  for (const row of rows || []) {
    add(String(row.doc_id), { ...(row.data as Record<string, unknown>) });
  }
  if (matches.length) return pickRicherAccount(matches);

  const inSchool = await queryDocs(
    sb,
    "app_auth_accounts",
    [{ column: "schoolId", op: "eq", value: sid }],
    500,
  );
  for (const doc of inSchool) {
    add(doc.id, doc.data);
  }
  return pickRicherAccount(matches);
}

/** Prefer the live account even when Reset password used a phone, not the stored username. */
export async function resolveExistingAccount(
  sb: SupabaseClient,
  opts: {
    username: string;
    roleKey: string;
    schoolId: string;
    phone?: unknown;
    email?: unknown;
    linkedTeacherId?: unknown;
    linkedStudentId?: unknown;
    linkedDriverId?: unknown;
    preferStaff?: boolean | null;
  },
): Promise<{ id: string; data: Record<string, unknown> } | null> {
  const candidates: Array<{ id: string; data: Record<string, unknown> }> = [];
  const seenIds = new Set<string>();
  const add = (
    hit: { id: string; data: Record<string, unknown> } | null,
  ) => {
    if (!hit || seenIds.has(hit.id)) return;
    seenIds.add(hit.id);
    candidates.push(hit);
  };
  const tried = new Set<string>();
  const tryFind = async (identifier: unknown) => {
    const key = String(identifier || "").trim();
    if (!key) return;
    const seen = key.toLowerCase();
    if (tried.has(seen)) return;
    tried.add(seen);
    add(
      await findAccountDoc(sb, key, opts.roleKey, opts.schoolId, {
        preferStaff: opts.preferStaff,
      }),
    );
  };

  add(
    await findAccountByLinkedField(
      sb,
      opts.schoolId,
      opts.roleKey,
      "linkedTeacherId",
      opts.linkedTeacherId,
    ),
  );
  add(
    await findAccountByLinkedField(
      sb,
      opts.schoolId,
      opts.roleKey,
      "linkedStudentId",
      opts.linkedStudentId,
    ),
  );
  add(
    await findAccountByLinkedField(
      sb,
      opts.schoolId,
      opts.roleKey,
      "linkedDriverId",
      opts.linkedDriverId,
    ),
  );
  await tryFind(opts.username);
  await tryFind(opts.phone);
  if (opts.email) {
    const mailbox = String(opts.email || "").trim();
    if (mailbox && opts.roleKey !== "student") {
      add(
        await findAccountByEmail(
          sb,
          opts.schoolId,
          mailbox,
          opts.roleKey,
          { preferStaff: opts.preferStaff },
        ),
      );
    }
  }

  const wantTeacher = String(opts.linkedTeacherId || "").trim().toUpperCase();
  if (wantTeacher) {
    const exact = candidates.filter((c) =>
      String(c.data.linkedTeacherId || "").trim().toUpperCase() === wantTeacher
    );
    if (exact.length) {
      return pickDeskAccount(exact, opts.preferStaff, opts.username);
    }
    // New complementary desk: do not merge into another person's account.
    return null;
  }
  return pickDeskAccount(candidates, opts.preferStaff, opts.username);
}

function isStudentRole(role: unknown): boolean {
  return String(role || "").trim().toLowerCase() === "student";
}

/**
 * Find a non-student account by mailbox at a school.
 * `roleKey` is a preference only — Reset Password from the Teacher tab
 * must still find the school admin mailbox.
 */
export async function findAccountByEmail(
  sb: SupabaseClient,
  schoolId: string,
  email: string,
  roleKey?: string | null,
  opts?: { preferStaff?: boolean | null },
): Promise<{ id: string; data: Record<string, unknown> } | null> {
  const target = normalizeEmail(email);
  const sid = String(schoolId || "").trim().toUpperCase();
  if (!target || !sid) return null;

  const matches: Array<{ id: string; data: Record<string, unknown> }> = [];

  const { data: exactRows } = await sb
    .from("app_documents")
    .select("doc_id, data, school_id")
    .eq("collection", "app_auth_accounts")
    .eq("school_id", sid)
    .filter("data->>email", "eq", target)
    .limit(20);
  for (const row of exactRows || []) {
    const data = { ...(row.data as Record<string, unknown>) };
    if (isStudentRole(data.roleKey)) continue;
    if (mailboxAddress(data.email) !== target) continue;
    matches.push({ id: row.doc_id as string, data });
  }

  if (matches.length === 0) {
    const inSchool = await queryDocs(
      sb,
      "app_auth_accounts",
      [{ column: "schoolId", op: "eq", value: sid }],
      2000,
    );
    for (const doc of inSchool) {
      if (isStudentRole(doc.data.roleKey)) continue;
      if (mailboxAddress(doc.data.email) !== target) continue;
      matches.push(doc);
    }
  }

  const wanted = String(roleKey || "").trim();
  const roleMatches = wanted
    ? matches.filter((m) => m.data.roleKey === wanted)
    : matches;
  const desk = pickDeskAccount(
    roleMatches.length ? roleMatches : matches,
    opts?.preferStaff,
  );
  if (desk) return desk;
  if (matches[0]) return matches[0];

  const school = await getDoc(sb, "school_registry", sid, sid);
  if (mailboxAddress(school?.adminEmail) !== target) return null;

  const inSchool = await queryDocs(
    sb,
    "app_auth_accounts",
    [{ column: "schoolId", op: "eq", value: sid }],
    200,
  );
  const admin = inSchool.find((doc) => doc.data.roleKey === "admin") ||
    inSchool.find((doc) => !isStudentRole(doc.data.roleKey));
  return admin || null;
}

/** School-scoped account document id (avoids cross-school phone collisions). */
export function accountDocId(schoolId: string, username: string): string {
  const sid = String(schoolId || "").trim().toUpperCase();
  const key = accountUsernameKey(username);
  return `${sid}__${key}`;
}
