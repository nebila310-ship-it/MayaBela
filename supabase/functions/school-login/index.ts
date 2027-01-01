import { corsHeaders, errorResponse, jsonResponse, serve } from "../_shared/cors.ts";
import {
  ROLES,
  accountDocId,
  adminClient,
  assertNotRateLimited,
  assertSchoolAccessible,
  ensureAuthUser,
  enrichAccessProfile,
  ethiopianLoginKey,
  findAccountDoc,
  loadLoginSecrets,
  loginSecretUsername,
  loadSecret,
  normalizeUsername,
  permissionsForRoles,
  permissionsFromProfile,
  profileFromAccount,
  upsertSecret,
  verifySecret,
  passwordPolicyError,
  normalizeStaffRoles,
  acceptedStudentFirstLoginPasswords,
  findStudentRegistryForLogin,
  getDoc,
  provisionStudentAccountFromRegistry,
  studentMayUsePortalTempPassword,
  studentPortalLoginBlock,
} from "../_shared/school_auth.ts";
import { totpMatches } from "../_shared/totp.ts";

function schoolForClient(
  school: Record<string, unknown> | null,
  schoolId: string,
): Record<string, unknown> {
  const copy: Record<string, unknown> = school
    ? { ...school, id: schoolId }
    : { id: schoolId, name: schoolId, status: "active" };
  for (const key of [
    "password",
    "passwordHash",
    "pin",
    "ownerPin",
    "adminInitialPassword",
    "adminFullName",
    "adminEmail",
    "adminContactPhone",
    "officePhone",
    "address",
    "notes",
    "subscriptionExpiresAt",
    "contractedSeats",
    "ratePerStudentMonthEtb",
    "minimumMonthlyEtb",
  ]) {
    delete copy[key];
  }
  const portal = copy.studentPortal;
  if (portal && typeof portal === "object") {
    const next = { ...(portal as Record<string, unknown>) };
    delete next.tempPasswordTemplate;
    copy.studentPortal = next;
  }
  return copy;
}

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }
  try {
    const body = await req.json();
    const usernameInput = body?.username;
    const password = body?.password;
    const roleKey = body?.roleKey;
    const schoolIdInput = String(body?.schoolId || "").trim().toUpperCase();
    const loginDesk = String(body?.loginDesk || "").trim().toLowerCase();
    const preferStaff = loginDesk === "staff"
      ? true
      : loginDesk === "teacher"
      ? false
      : null;

    if (!usernameInput || !password || !roleKey) {
      return errorResponse(
        "username, password, and roleKey are required.",
        400,
        "invalid",
      );
    }
    if (!ROLES.has(roleKey)) {
      return errorResponse("Invalid role.", 400, "invalid");
    }
    // Staff/admin/parent/driver must pick the school — otherwise a shared phone
    // can open another school's teacher dashboard. Students must also scope to
    // a school to prevent cross-tenant username collisions.
    if (!schoolIdInput) {
      return errorResponse("School ID is required.", 400, "school_mismatch");
    }

    const sb = adminClient();
    await assertNotRateLimited(
      sb,
      `login_${normalizeUsername(usernameInput)}_${roleKey}_${schoolIdInput || "none"}`,
    );

    let found = await findAccountDoc(
      sb,
      usernameInput,
      roleKey,
      schoolIdInput || null,
      { preferStaff },
    );

    const schoolDoc = await assertSchoolAccessible(sb, schoolIdInput);
    let schoolForAuth = schoolDoc;
    if (schoolForAuth) {
      const portalSecret = await getDoc(
        sb,
        "school_portal_secrets",
        schoolIdInput,
        schoolIdInput,
      );
      const template = String(portalSecret?.tempPasswordTemplate || "").trim();
      if (template) {
        const portal = schoolForAuth.studentPortal &&
            typeof schoolForAuth.studentPortal === "object"
          ? schoolForAuth.studentPortal as Record<string, unknown>
          : {};
        schoolForAuth = {
          ...schoolForAuth,
          studentPortal: { ...portal, tempPasswordTemplate: template },
        };
      }
    }
    const firstLoginPasswords = acceptedStudentFirstLoginPasswords(schoolForAuth);

    // Enrolling a student writes student_registry, but the login account is a
    // separate staff-account upsert. If that upsert was denied, provision it
    // here from the roster when the school-set password is used.
    if (!found && roleKey === "student") {
      const roster = await findStudentRegistryForLogin(
        sb,
        usernameInput,
        schoolIdInput,
      );
      if (
        roster &&
        firstLoginPasswords.includes(String(password))
      ) {
        found = await provisionStudentAccountFromRegistry(
          sb,
          schoolIdInput,
          roster.data,
          String(password),
        );
      }
    }
    if (!found) {
      return errorResponse("Invalid credentials.", 401, "invalid");
    }

    const storedUsername = String(found.data.username || "").trim();
    const username = loginSecretUsername(found.data, found.id) ||
      ethiopianLoginKey(storedUsername) ||
      normalizeUsername(storedUsername || found.id);
    const profile = profileFromAccount(username, found.data);
    const profileSchoolId = String(profile.schoolId || "").trim().toUpperCase();

    if (!profileSchoolId) {
      return errorResponse("Account is missing schoolId.", 400, "invalid");
    }
    if (schoolIdInput && schoolIdInput !== profileSchoolId) {
      return errorResponse(
        "School ID does not match this account.",
        403,
        "school_mismatch",
      );
    }
    if (profile.roleKey !== roleKey) {
      return errorResponse("Role mismatch.", 403, "invalid");
    }

    const loginSecrets = await loadLoginSecrets(
      sb,
      username,
      profileSchoolId,
      found.id,
    );
    let secret: Record<string, unknown> | null = loginSecrets[0] ?? null;
    let ok = false;
    for (const candidate of loginSecrets) {
      if (await verifySecret(password, candidate, found.data.password)) {
        ok = true;
        secret = candidate;
        break;
      }
    }
    if (!ok && loginSecrets.length === 0) {
      ok = await verifySecret(password, null, found.data.password);
    }
    const hasStoredSecret = !!(secret?.passwordHash || found.data.password);
    if (
      !ok &&
      roleKey === "student" &&
      firstLoginPasswords.includes(String(password)) &&
      studentMayUsePortalTempPassword(found.data, hasStoredSecret)
    ) {
      // No stored hash yet — provision the school template. Never replace a
      // unique Reset password hash with the template.
      ok = true;
      if (!passwordPolicyError(String(password), username)) {
        await upsertSecret(sb, username, password, profileSchoolId);
      }
    }
    if (!ok) {
      return errorResponse("Invalid credentials.", 401, "invalid");
    }

    if (roleKey === "student") {
      const roster = await findStudentRegistryForLogin(
        sb,
        usernameInput,
        schoolIdInput,
        { includeBlocked: true },
      );
      if (roster) {
        const block = studentPortalLoginBlock(schoolDoc, roster.data);
        if (block === "portal_disabled") {
          return errorResponse(
            "Student portal is disabled for this school.",
            403,
            block,
          );
        }
        if (block === "portal_grade") {
          return errorResponse(
            "Student login is not open for this grade.",
            403,
            block,
          );
        }
        if (block === "account_inactive") {
          return errorResponse(
            "This student account is not active.",
            403,
            block,
          );
        }
      }
    }

    const verifiedHash = typeof secret?.passwordHash === "string"
      ? secret.passwordHash
      : "";
    // Upgrade a legacy sha256 secret (or a hash that lived only on the
    // account document) to bcrypt after the password has been proven.
    if (!verifiedHash.startsWith("$2") && !passwordPolicyError(String(password), username)) {
      await upsertSecret(sb, username, password, profileSchoolId);
      secret = await loadSecret(sb, username, profileSchoolId, found.id);
    }

    const staffRoles = normalizeStaffRoles(found.data.staffRoles);
    const scopedDocId = accountDocId(profileSchoolId, username);
    const needsAccountRewrite = found.id !== scopedDocId ||
      found.data.password != null ||
      found.data.passwordHash != null ||
      String(found.data.schoolId || "").trim().toUpperCase() !== profileSchoolId ||
      normalizeUsername(found.data.username) !== username;

    const cleaned = { ...found.data };
    delete cleaned.password;
    delete cleaned.passwordHash;
    cleaned.username = username;
    cleaned.schoolId = profileSchoolId;
    cleaned.staffRoles = staffRoles;
    cleaned.staffPermissions = permissionsForRoles(staffRoles);
    cleaned.updatedAt = new Date().toISOString();

    if (needsAccountRewrite) {
      await sb.from("app_documents").upsert({
        collection: "app_auth_accounts",
        doc_id: scopedDocId,
        school_id: profileSchoolId,
        data: cleaned,
        updated_at: new Date().toISOString(),
      }, { onConflict: "collection,school_id,doc_id" });
    }

    const accessProfile = await enrichAccessProfile(sb, {
      ...(profile as Record<string, unknown>),
      schoolId: profileSchoolId,
      staffRoles,
    });

    const bindSecret = secret?.passwordHash
      ? secret
      : await loadSecret(sb, username, profileSchoolId, found.id);

    async function mintSession(forceRotate: boolean) {
      const { email, sessionPassword } = await ensureAuthUser(
        sb,
        username,
        password,
        accessProfile,
        { secret: bindSecret, forceRotate, reuseSession: !forceRotate },
      );
      return await sb.auth.signInWithPassword({ email, password: sessionPassword });
    }

    const { data: mfaRows } = await sb
      .from("mfa_secret_store")
      .select("secret, doc_id")
      .eq("school_id", profileSchoolId);
    const { data: enrollmentRows } = await sb
      .from("app_documents")
      .select("doc_id, data")
      .eq("collection", "mfa_enrollments")
      .eq("school_id", profileSchoolId);
    const enrollment = (enrollmentRows ?? []).find((row) => {
      const data = (row.data ?? {}) as Record<string, unknown>;
      return String(data.username || "").trim().toLowerCase() ===
          username.toLowerCase() && data.enabled === true;
    });
    if (enrollment) {
      const stored = (mfaRows ?? []).find((row) => row.doc_id === enrollment.doc_id);
      const code = String(body?.totp || body?.mfaCode || "").replace(/\s/g, "");
      if (!(await totpMatches(String(stored?.secret || ""), code))) {
        return errorResponse(
          "Authenticator code required.",
          401,
          "mfa_required",
        );
      }
    }

    let sessionResult = await mintSession(false);
    if (sessionResult.error || !sessionResult.data.session) {
      sessionResult = await mintSession(true);
    }
    if (sessionResult.error || !sessionResult.data.session) {
      return errorResponse(
        sessionResult.error?.message || "Failed to create session.",
        500,
        "invalid",
      );
    }

    const school = schoolForClient(schoolDoc, profileSchoolId);

    return jsonResponse({
      access_token: sessionResult.data.session.access_token,
      refresh_token: sessionResult.data.session.refresh_token,
      profile: {
        ...profileFromAccount(username, cleaned),
        schoolId: profileSchoolId,
        staffRoles,
        staffPermissions: permissionsFromProfile({
          ...cleaned,
          staffRoles,
          staffPermissions: cleaned.staffPermissions,
        }),
        linkedStudentIds: accessProfile.linkedStudentIds,
        linkedClassNames: accessProfile.linkedClassNames,
        linkedStudentNames: accessProfile.linkedStudentNames,
        assignedClassNames: accessProfile.assignedClassNames,
        linkedDriverId: accessProfile.linkedDriverId,
      },
      school,
    });
  } catch (e) {
    const msg = String((e as { message?: string })?.message || e);
    if (msg.includes("rate_limited")) {
      return errorResponse(
        "Too many attempts. Try again later.",
        429,
        "rate_limited",
      );
    }
    if (msg.includes("school_blocked")) {
      return errorResponse(
        "This school is currently inactive. Contact EduAba support.",
        403,
        "school_blocked",
      );
    }
    console.error(e);
    return errorResponse(msg, 500, "invalid");
  }
});
