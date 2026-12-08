import { corsHeaders, errorResponse, jsonResponse, serve } from "../_shared/cors.ts";
import {
  passwordPolicyError,
  accountDocId,
  adminClient,
  ensureAuthUser,
  enrichAccessProfile,
  getDoc,
  normalizeEmail,
  normalizeUsername,
  queryDocs,
  upsertDoc,
  upsertSecret,
} from "../_shared/school_auth.ts";
import { authorizePlatformOwner } from "../_shared/platform_pin.ts";

/**
 * Platform-owner school profile update.
 * Service role + plaintext owner PIN (owner console has no school JWT).
 */
serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }
  try {
    const body = await req.json();
    const sb = adminClient();
    await authorizePlatformOwner(sb, req, body?.ownerPin);

    const schoolRaw = body?.school;
    if (!schoolRaw || typeof schoolRaw !== "object") {
      return errorResponse("school payload is required.", 400, "invalid");
    }
    const patch = { ...(schoolRaw as Record<string, unknown>) };
    const schoolId = String(patch.id || body?.schoolId || "")
      .trim()
      .toUpperCase();
    if (!schoolId || schoolId.length < 3) {
      return errorResponse("Invalid school id.", 400, "invalid");
    }

    const existing = await getDoc(sb, "school_registry", schoolId);
    if (!existing) {
      return errorResponse(
        `School ${schoolId} is not in cloud yet. Recreate it from Onboard school.`,
        404,
        "not_found",
      );
    }

    const now = new Date().toISOString();
    const merged: Record<string, unknown> = {
      ...existing,
      ...patch,
      id: schoolId,
      updatedAt: now,
    };
    const existingSettings =
      existing.settings &&
        typeof existing.settings === "object" &&
        !Array.isArray(existing.settings)
        ? existing.settings as Record<string, unknown>
        : {};
    const patchSettings =
      patch.settings &&
        typeof patch.settings === "object" &&
        !Array.isArray(patch.settings)
        ? patch.settings as Record<string, unknown>
        : null;
    if (patchSettings) {
      const settings = { ...existingSettings, ...patchSettings };
      if (
        Object.prototype.hasOwnProperty.call(patchSettings, "enabledModules") &&
        (patchSettings.enabledModules === null ||
          patchSettings.enabledModules === undefined)
      ) {
        delete settings.enabledModules;
      }
      merged.settings = settings;
    }
    const name = String(merged.name || "").trim();
    if (!name) {
      return errorResponse("School name is required.", 400, "invalid");
    }
    merged.name = name;

    const emailFromBody = Object.prototype.hasOwnProperty.call(
      body || {},
      "adminEmail",
    );
    if (emailFromBody) {
      const emailRaw = body?.adminEmail == null
        ? ""
        : String(body.adminEmail).trim();
      if (emailRaw && !normalizeEmail(emailRaw)) {
        return errorResponse(
          "Enter a valid admin email, or leave it blank.",
          400,
          "invalid_email",
        );
      }
      merged.adminEmail = emailRaw ? normalizeEmail(emailRaw) : null;
    } else if (
      (merged.adminEmail == null || merged.adminEmail === "") &&
      existing.adminEmail
    ) {
      // Generic profile saves omit the mailbox. Keep the stored one.
      merged.adminEmail = existing.adminEmail;
    } else if (
      typeof merged.adminEmail === "string" &&
      merged.adminEmail.trim() === ""
    ) {
      merged.adminEmail = null;
    }

    await upsertDoc(sb, "school_registry", schoolId, merged, schoolId);

    // Optional admin password reset and/or email add/change from owner console.
    const password = body?.adminPassword ?? body?.password;
    const shouldResetPassword = password != null && password !== "";
    if (shouldResetPassword && typeof password !== "string") {
      return errorResponse("Password is required.", 400, "password_too_short");
    }

    if (shouldResetPassword || emailFromBody) {
      let username = normalizeUsername(
        body?.adminUsername || merged.adminContactPhone || "",
      );
      if (!username) {
        const admins = await queryDocs(sb, "app_auth_accounts", [
          { column: "schoolId", op: "eq", value: schoolId },
        ], 50);
        const admin = admins.find((a) => a.data.roleKey === "admin");
        username = normalizeUsername(admin?.data.username || admin?.id || "");
      }
      if (!username) {
        return errorResponse(
          shouldResetPassword
            ? "No admin account found to update password."
            : "No admin account found to update email.",
          400,
          "no_admin",
        );
      }

      const docId = accountDocId(schoolId, username);
      const account = (await getDoc(sb, "app_auth_accounts", docId, schoolId)) ||
        (await getDoc(sb, "app_auth_accounts", username, schoolId)) ||
        {};
      const nextEmail = emailFromBody
        ? (merged.adminEmail || null)
        : (account.email || merged.adminEmail || null);
      const profile = {
        ...account,
        username,
        roleKey: "admin",
        schoolId,
        email: nextEmail,
        phone: account.phone || merged.adminContactPhone || null,
        fullName: account.fullName || merged.adminFullName || null,
        updatedAt: now,
      };
      if (shouldResetPassword) {
        const policy = passwordPolicyError(password as string, username);
        if (policy) {
          return errorResponse(policy, 400, "password_too_short");
        }
        await upsertSecret(sb, username, password as string, schoolId);
      }
      await upsertDoc(sb, "app_auth_accounts", docId, profile, schoolId);
      if (shouldResetPassword) {
        const accessProfile = await enrichAccessProfile(sb, profile);
        try {
          await ensureAuthUser(sb, username, password as string, accessProfile, {
            forceRotate: true,
          });
        } catch (authErr) {
          const msg = String((authErr as Error)?.message || authErr);
          if (!/already (been )?registered|email_exists/i.test(msg)) {
            throw authErr;
          }
          // School password is already stored. Login can use it even if Auth
          // already has this email.
        }
      }

      // Never persist plaintext admin passwords on school_registry.
      delete merged.adminInitialPassword;
      delete merged.password;
      delete merged.passwordHash;
      await upsertDoc(sb, "school_registry", schoolId, merged, schoolId);
    }

    // Scrub secrets from response.
    const safe = { ...merged };
    delete safe.adminInitialPassword;
    delete safe.password;
    delete safe.passwordHash;
    return jsonResponse({ ok: true, schoolId, school: safe });
  } catch (e) {
    const msg = String((e as Error)?.message || e);
    if (msg.includes("rate_limited")) {
      return errorResponse(
        "Too many attempts. Try again later.",
        429,
        "rate_limited",
      );
    }
    if (msg.includes("owner_pin")) {
      return errorResponse("Owner PIN required.", 401, "unauthorized");
    }
    console.error(e);
    return errorResponse(msg, 500, "invalid");
  }
});
