import { createClient } from "https://esm.sh/@supabase/supabase-js@2.49.1";
import { corsHeaders, errorResponse, jsonResponse, serve } from "../_shared/cors.ts";
import {
  ALL_PERMISSIONS,
  passwordPolicyError,
  OWNER_ONLY_ROLES,
  ROLES,
  accountDocId,
  adminClient,
  ensureAuthUser,
  enrichAccessProfile,
  getDoc,
  hasUsableLoginSecret,
  isUserFacingEmail,
  loadLoginSecrets,
  loginSecretUsername,
  mergeLinkedIds,
  mergeOptionalId,
  normalizeStaffRoles,
  normalizeEmail,
  normalizeUsername,
  passwordResetProfile,
  permissionsForRoles,
  profileFromAccount,
  resolveExistingAccount,
  shouldReplaceLoginSecret,
  upsertSecret,
} from "../_shared/school_auth.ts";
import { preserveTeacherClassAssignments } from "../_shared/registry_write_policy.ts";

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }
  try {
    const body = await req.json();
    const username = normalizeUsername(body?.username);
    const roleKey = body?.roleKey;
    const schoolId = String(body?.schoolId || "").trim().toUpperCase();
    const password = body?.password;

    if (!username || !roleKey || !schoolId) {
      return errorResponse(
        "username, roleKey, and schoolId are required.",
        400,
        "invalid",
      );
    }
    if (!ROLES.has(roleKey)) {
      return errorResponse("Invalid role.", 400, "invalid");
    }

    const authHeader = req.headers.get("Authorization") || "";
    const jwt = authHeader.replace(/^Bearer\s+/i, "").trim();
    const anon = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const authClient = createClient(
      Deno.env.get("SUPABASE_URL")!,
      anon || Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
      {
        global: {
          headers: jwt ? { Authorization: `Bearer ${jwt}` } : {},
        },
      },
    );

    const { data: userData } = jwt
      ? await authClient.auth.getUser(jwt)
      : await authClient.auth.getUser();
    const caller = userData.user;
    const meta = (caller?.app_metadata || {}) as Record<string, unknown>;
    const callerRole = String(meta.role || "").trim();
    const callerSchool = String(meta.schoolId || "").trim().toUpperCase();
    const callerPerms = Array.isArray(meta.permissions)
      ? (meta.permissions as unknown[]).map((p) => String(p))
      : [];
    const callerUsername = normalizeUsername(meta.username);
    const isAdminCaller =
      !!caller && callerRole === "admin" && callerSchool === schoolId;
    const canManageStaff =
      isAdminCaller ||
      (!!caller &&
        callerSchool === schoolId &&
        callerPerms.includes("manage_staff_accounts"));
    const canAssignRoles =
      isAdminCaller ||
      (!!caller &&
        callerSchool === schoolId &&
        callerPerms.includes("assign_roles"));
    const canWriteStudentLogin =
      roleKey === "student" &&
      !!caller &&
      callerSchool === schoolId &&
      (isAdminCaller || callerPerms.includes("manage_students"));

    const sb = adminClient();
    if (!canManageStaff && !canWriteStudentLogin) {
      // Initial school/admin creation must use the PIN-authorized
      // platform-create-school endpoint. This endpoint never grants bootstrap
      // admin access based only on an unclaimed school ID.
      return errorResponse("Admin authentication required.", 403, "denied");
    }

    const found = await resolveExistingAccount(sb, {
      username,
      roleKey,
      schoolId,
      phone: body.phone,
      email: body.email,
      linkedTeacherId: body.linkedTeacherId,
      linkedStudentId: body.linkedStudentId,
      linkedDriverId: body.linkedDriverId,
    });
    const existing = found?.data ?? null;
    const docId = found?.id || accountDocId(schoolId, username);
    const secretUser = existing
      ? loginSecretUsername(existing, docId)
      : username;

    // Reset password must rotate the live secret only. Rewriting the profile
    // from a thin client payload wipes staffRoles / linked students, and a
    // missed lookup used to mint a second empty account whose password worked.
    if (body.replacePassword === true) {
      if (!password || typeof password !== "string") {
        return errorResponse("Password is required.", 400, "invalid");
      }
      const resetPolicy = passwordPolicyError(password, secretUser);
      if (resetPolicy) {
        return errorResponse(resetPolicy, 400, "password_too_short");
      }
      if (!found) {
        return errorResponse(
          "No login account found for this person. The new password was not saved.",
          404,
          "not_found",
        );
      }
      await upsertSecret(sb, secretUser, password, schoolId);
      const resetProfile = passwordResetProfile(existing || {});
      const { error: resetErr } = await sb.from("app_documents").upsert({
        collection: "app_auth_accounts",
        doc_id: docId,
        school_id: schoolId,
        data: resetProfile,
        updated_at: new Date().toISOString(),
      }, { onConflict: "collection,school_id,doc_id" });
      if (resetErr) {
        return errorResponse(
          `Account save failed: ${resetErr.message}`,
          500,
          "invalid",
        );
      }
      const accessProfile = await enrichAccessProfile(sb, resetProfile);
      try {
        await ensureAuthUser(sb, secretUser, password, accessProfile);
      } catch (authErr) {
        return errorResponse(
          `Auth user failed: ${String((authErr as Error)?.message || authErr)}`,
          500,
          "invalid",
        );
      }
      return jsonResponse({
        ok: true,
        teacherSynced: false,
        passwordOnly: true,
        profile: profileFromAccount(secretUser, resetProfile),
      });
    }

    if (password) {
      const policy = typeof password === "string"
        ? passwordPolicyError(password, secretUser)
        : "Password is required.";
      if (policy) {
        return errorResponse(policy, 400, "password_too_short");
      }
      const secrets = await loadLoginSecrets(sb, secretUser, schoolId, docId);
      if (
        shouldReplaceLoginSecret({
          replacePassword: body.replacePassword === true,
          hasExistingSecret: hasUsableLoginSecret(secrets, existing),
        })
      ) {
        await upsertSecret(sb, secretUser, password, schoolId);
      }
    }

    let staffRoles = normalizeStaffRoles(existing?.staffRoles);
    let staffPermissions: string[] = Array.isArray(existing?.staffPermissions)
      ? (existing!.staffPermissions as unknown[]).map((p) => String(p))
      : permissionsForRoles(staffRoles);
    const oldClaimsVersion = Number(existing?.claimsVersion) || 0;
    let rolesChanged = false;

    if (Object.prototype.hasOwnProperty.call(body, "staffRoles")) {
      // manage_staff_accounts may assign normal staff roles; full_access stays
      // owner-only. assign_roles is the broader grant used by custom RBAC.
      const canSetRoles = canAssignRoles || canManageStaff;
      if (!canSetRoles) {
        return errorResponse(
          "Not allowed to change staff roles.",
          403,
          "denied",
        );
      }
      if (callerUsername && callerUsername === username && !isAdminCaller) {
        return errorResponse(
          "Cannot change your own staff roles.",
          403,
          "denied",
        );
      }
      const nextRoles = Array.isArray(body.staffRoles)
        ? normalizeStaffRoles(body.staffRoles)
        : [];
      for (const role of nextRoles) {
        if (OWNER_ONLY_ROLES.has(role) && !isAdminCaller) {
          return errorResponse(
            "Only the school owner may grant Full Access.",
            403,
            "denied",
          );
        }
      }
      const prev = [...staffRoles].sort().join(",");
      const next = [...nextRoles].sort().join(",");
      rolesChanged = prev !== next;
      staffRoles = nextRoles;
      if (Array.isArray(body.staffPermissions)) {
        staffPermissions = [
          ...new Set(
            (body.staffPermissions as unknown[])
              .map((p) => String(p || "").trim())
              .filter((p) => p && ALL_PERMISSIONS.includes(p)),
          ),
        ];
      } else {
        staffPermissions = permissionsForRoles(staffRoles);
      }
    } else if (
      (canAssignRoles || canManageStaff) &&
      Array.isArray(body.staffPermissions)
    ) {
      staffPermissions = [
        ...new Set(
          (body.staffPermissions as unknown[])
            .map((p) => String(p || "").trim())
            .filter((p) => p && ALL_PERMISSIONS.includes(p)),
        ),
      ];
    }

    const claimsVersion = rolesChanged ? oldClaimsVersion + 1 : oldClaimsVersion;

    let email: string | null = existing?.email ? String(existing.email) : null;
    if (roleKey !== "student") {
      const incoming = Object.prototype.hasOwnProperty.call(body, "email")
        ? normalizeEmail(body.email)
        : undefined;
      if (!existing) {
        if (!isUserFacingEmail(incoming)) {
          return errorResponse(
            "A valid email is required for password reset.",
            400,
            "invalid_email",
          );
        }
        email = incoming ?? null;
      } else if (incoming) {
        if (!isUserFacingEmail(incoming)) {
          return errorResponse(
            "A valid email is required for password reset.",
            400,
            "invalid_email",
          );
        }
        email = incoming;
      } else if (
        Object.prototype.hasOwnProperty.call(body, "email") &&
        body.email != null &&
        String(body.email).trim() !== ""
      ) {
        return errorResponse(
          "A valid email is required for password reset.",
          400,
          "invalid_email",
        );
      }
    } else if (Object.prototype.hasOwnProperty.call(body, "email")) {
      email = normalizeEmail(body.email);
    }

    const profile: Record<string, unknown> = {
      ...(existing || {}),
      username: existing
        ? (String(existing.username || "").trim() || username)
        : username,
      roleKey,
      schoolId,
      email,
      phone: mergeOptionalId(body.phone, existing?.phone),
      fullName: mergeOptionalId(body.fullName, existing?.fullName),
      linkedStudentIds: mergeLinkedIds(
        body.linkedStudentIds,
        existing?.linkedStudentIds,
      ),
      linkedTeacherId: mergeOptionalId(
        body.linkedTeacherId,
        existing?.linkedTeacherId,
      ),
      linkedAdminId: mergeOptionalId(body.linkedAdminId, existing?.linkedAdminId),
      linkedDriverId: mergeOptionalId(
        body.linkedDriverId,
        existing?.linkedDriverId,
      ),
      linkedStudentId: mergeOptionalId(
        body.linkedStudentId,
        existing?.linkedStudentId,
      ),
      mustChangePassword: !!body.mustChangePassword,
      staffRoles,
      staffPermissions,
      claimsVersion,
      updatedAt: new Date().toISOString(),
    };
    delete profile.password;
    delete profile.passwordHash;

    const { error: upsertErr } = await sb.from("app_documents").upsert({
      collection: "app_auth_accounts",
      doc_id: docId,
      school_id: schoolId,
      data: profile,
      updated_at: new Date().toISOString(),
    }, { onConflict: "collection,school_id,doc_id" });
    if (upsertErr) {
      return errorResponse(
        `Account save failed: ${upsertErr.message}`,
        500,
        "invalid",
      );
    }

    let teacherSynced = false;
    const rawTeacher = body?.teacherRecord;
    if (canManageStaff && rawTeacher && typeof rawTeacher === "object") {
      const teacher = { ...(rawTeacher as Record<string, unknown>) };
      delete teacher.initialPassword;
      delete teacher._docId;
      if (!(canAssignRoles || canManageStaff)) {
        delete teacher.staffRoles;
      } else {
        teacher.staffRoles = staffRoles;
      }
      const teacherId = String(teacher.teacherId || "").trim().toUpperCase();
      if (teacherId) {
        teacher.teacherId = teacherId;
        teacher.schoolId = schoolId;
        teacher.updatedAt = new Date().toISOString();
        const priorTeacher = await getDoc(
          sb,
          "teacher_registry",
          teacherId,
          schoolId,
        );
        const mergedTeacher = preserveTeacherClassAssignments(
          teacher,
          priorTeacher,
        );
        const { error: teacherErr } = await sb.from("app_documents").upsert({
          collection: "teacher_registry",
          doc_id: teacherId,
          school_id: schoolId,
          data: mergedTeacher,
          updated_at: new Date().toISOString(),
        }, { onConflict: "collection,school_id,doc_id" });
        if (teacherErr) {
          return errorResponse(
            `Staff directory save failed: ${teacherErr.message}`,
            500,
            "teacher_sync_failed",
          );
        }
        teacherSynced = true;
      }
    }

    const accessProfile = await enrichAccessProfile(sb, profile);
    if (password) {
      try {
        await ensureAuthUser(sb, secretUser, password, accessProfile);
      } catch (authErr) {
        return errorResponse(
          `Auth user failed: ${String((authErr as Error)?.message || authErr)}`,
          500,
          "invalid",
        );
      }
    } else if (rolesChanged && existing) {
      try {
        await ensureAuthUser(sb, secretUser, "refresh", accessProfile);
      } catch (_) {
        // Non-fatal: next login / refresh-claims will restamp metadata.
      }
    }

    return jsonResponse({
      ok: true,
      teacherSynced,
      profile: profileFromAccount(secretUser, profile),
    });
  } catch (e) {
    console.error(e);
    return errorResponse(String((e as Error)?.message || e), 500, "invalid");
  }
});
