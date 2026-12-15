import { corsHeaders, errorResponse, jsonResponse, serve } from "../_shared/cors.ts";
import {
  passwordPolicyError,
  accountDocId,
  adminClient,
  assertNotRateLimited,
  ensureAuthUser,
  ethiopianLoginKey,
  findStudentRegistryRecord,
  getDoc,
  isUserFacingEmail,
  normalizeEmail,
  loadSecret,
  normalizeUsername,
  parentLinkDocId,
  profileFromAccount,
  upsertSecret,
  sameCalendarDay,
  studentIdsMatch,
  usernamesMatch,
  verifySecret,
} from "../_shared/school_auth.ts";
import { blockUnverifiedParentSignup } from "../_shared/parent_registration.ts";

serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders() });
  }
  try {
    const body = await req.json();
    const username = ethiopianLoginKey(body?.username || body?.phone) ||
      normalizeUsername(body?.username || body?.phone);
    const password = body?.password;
    const schoolId = String(body?.schoolId || "").trim().toUpperCase();
    const phone = body?.phone || null;
    const fullName = body?.fullName || null;
    const email = normalizeEmail(body?.email);
    const children = Array.isArray(body?.children) ? body.children : [];

    if (!username || !schoolId) {
      return errorResponse("username/phone and schoolId are required.", 400);
    }
    if (!isUserFacingEmail(email)) {
      return errorResponse(
        "A valid email is required for password reset.",
        400,
        "invalid_email",
      );
    }
    if (typeof password !== "string") {
      return errorResponse(
        "Password is required.",
        400,
      );
    }
    const policy = passwordPolicyError(password, username);
    if (policy) return errorResponse(policy, 400, "password_too_short");

    const sb = adminClient();
    await assertNotRateLimited(sb, `register_${username}_${schoolId}`);

    const school = await getDoc(sb, "school_registry", schoolId);
    if (!school) return errorResponse("School not found.", 404, "not_found");

    const existingComposite = await getDoc(
      sb,
      "app_auth_accounts",
      accountDocId(schoolId, username),
    );
    const legacy = await getDoc(sb, "app_auth_accounts", username, schoolId);
    const legacySameSchool = legacy &&
        String(legacy.schoolId || "").trim().toUpperCase() === schoolId
      ? legacy
      : null;
    const existingAccount = existingComposite || legacySameSchool || null;

    if (existingAccount) {
      const secret = await loadSecret(
        sb,
        username,
        schoolId,
        accountDocId(schoolId, username),
      );
      const passwordOk = await verifySecret(
        password,
        secret,
        existingAccount.password,
      );
      if (!passwordOk) {
        return errorResponse("Account already exists.", 409, "exists");
      }
    }

    // Never trust client-supplied student links at registration time.
    // Links are granted only after an approved parent_link_request / staff action.
    const existingLinked = Array.isArray(existingAccount?.linkedStudentIds)
      ? (existingAccount!.linkedStudentIds as unknown[]).map((id) =>
        String(id || "").trim().toUpperCase()
      ).filter((id) => !!id)
      : [];
    const profile = {
      username,
      roleKey: "parent",
      schoolId,
      email: email ?? existingAccount?.email ?? null,
      phone: phone ?? existingAccount?.phone ?? null,
      fullName: fullName ?? existingAccount?.fullName ?? null,
      linkedStudentIds: [] as string[],
      mustChangePassword: false,
      updatedAt: new Date().toISOString(),
    };

    const { data: linkRows, error: linkError } = await sb
      .from("app_documents")
      .select("doc_id, data")
      .eq("collection", "parent_link_requests")
      .eq("school_id", schoolId)
      .limit(500);
    if (linkError) throw linkError;

    let verifiedChildren = 0;
    for (const child of children) {
      const studentId = String(child?.studentId || "").trim().toUpperCase();
      if (!studentId) continue;
      const found = await findStudentRegistryRecord(sb, studentId, schoolId);
      const student = found?.data;
      if (!student || student.isActive === false) continue;
      if (String(student.schoolId || "").trim().toUpperCase() !== schoolId) {
        continue;
      }
      if (!sameCalendarDay(student.dateOfBirth, child?.dateOfBirth)) continue;
      verifiedChildren += 1;
    }
    const signupBlock = blockUnverifiedParentSignup(
      !!existingAccount,
      verifiedChildren,
    );
    if (signupBlock) {
      return errorResponse(signupBlock, 403, "student_mismatch");
    }
    if (!existingAccount) {
      await upsertSecret(sb, username, password, schoolId);
    }

    const reopenedStudentIds: string[] = [];

    // Service-role pending requests so staff can approve from any device.
    // A previous approved row for this parent+student used to skip the write,
    // so the teacher dashboard stayed empty while the parent kept waiting.
    for (const child of children) {
      const studentId = String(child?.studentId || "").trim().toUpperCase();
      if (!studentId) continue;
      const found = await findStudentRegistryRecord(sb, studentId, schoolId);
      const student = found?.data;
      if (!student || student.isActive === false) continue;
      if (String(student.schoolId || "").trim().toUpperCase() !== schoolId) {
        continue;
      }
      if (!sameCalendarDay(student.dateOfBirth, child?.dateOfBirth)) {
        continue;
      }
      const resolvedId = String(found?.id || student.studentId || studentId)
        .trim()
        .toUpperCase();
      const relationship = String(child?.relationship || "guardian");
      const docId = parentLinkDocId(schoolId, username, resolvedId);
      const matching = (linkRows || []).filter((row) => {
        const data = (row.data || {}) as Record<string, unknown>;
        const rowStudent = String(data.studentId || "").trim().toUpperCase();
        if (!studentIdsMatch(rowStudent, resolvedId)) return false;
        return usernamesMatch(data.parentUsername, username);
      });
      const alreadyPending = matching.some((row) =>
        String((row.data as Record<string, unknown>)?.status || "") === "pending"
      );
      const hadApproved = matching.some((row) =>
        String((row.data as Record<string, unknown>)?.status || "") === "approved"
      );
      if (hadApproved) reopenedStudentIds.push(resolvedId);
      if (alreadyPending && !hadApproved) continue;

      const pendingData = {
        id: docId,
        parentUsername: username,
        parentFullName: String(fullName || existingAccount?.fullName || "Parent"),
        studentId: resolvedId,
        schoolId,
        relationship,
        requestedAt: new Date().toISOString(),
        status: "pending",
        hasMedicalCondition: !!child?.hasMedicalCondition,
        medicalConditionDetails: child?.medicalConditionDetails || null,
        otherMedicalInfo: child?.otherMedicalInfo || null,
        className: String(student.className || "").trim() || null,
      };
      await sb.from("app_documents").upsert({
        collection: "parent_link_requests",
        doc_id: docId,
        school_id: schoolId,
        data: pendingData,
        updated_at: new Date().toISOString(),
      }, { onConflict: "collection,school_id,doc_id" });

      for (const row of matching) {
        const oldId = String(row.doc_id || "");
        if (!oldId || oldId === docId) continue;
        await sb.from("app_documents").upsert({
          collection: "parent_link_requests",
          doc_id: oldId,
          school_id: schoolId,
          data: {
            ...(row.data as Record<string, unknown> || {}),
            ...pendingData,
            id: oldId,
          },
          updated_at: new Date().toISOString(),
        }, { onConflict: "collection,school_id,doc_id" });
      }
    }

    if (existingAccount) {
      profile.linkedStudentIds = existingLinked.filter(
        (id) => !reopenedStudentIds.includes(id),
      );
    }

    await sb.from("app_documents").upsert({
      collection: "app_auth_accounts",
      doc_id: accountDocId(schoolId, username),
      school_id: schoolId,
      data: profile,
      updated_at: new Date().toISOString(),
    }, { onConflict: "collection,school_id,doc_id" });
    await ensureAuthUser(sb, username, password, profile);

    return jsonResponse({
      ok: true,
      profile: profileFromAccount(username, profile),
    });
  } catch (e) {
    const msg = String(e?.message || e);
    if (msg.includes("rate_limited")) {
      return errorResponse("Too many attempts. Try again later.", 429);
    }
    console.error(e);
    return errorResponse(msg, 500);
  }
});
