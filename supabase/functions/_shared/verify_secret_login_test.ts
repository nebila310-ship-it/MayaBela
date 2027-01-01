import { assertEquals } from "jsr:@std/assert@1";
import {
  acceptedStudentFirstLoginPasswords,
  accountDocId,
  bcryptHash,
  chooseLoginSecrets,
  hasUsableLoginSecret,
  isDualDeskUsername,
  pickDeskAccount,
  shouldReplaceLoginSecret,
  studentMayUsePortalTempPassword,
  usernamesMatch,
  verifySecret,
} from "./school_auth.ts";

async function legacySha256(plain: string, salt: string): Promise<string> {
  const digest = await crypto.subtle.digest(
    "SHA-256",
    new TextEncoder().encode(`${salt}::${plain}`),
  );
  const hex = [...new Uint8Array(digest)]
    .map((b) => b.toString(16).padStart(2, "0"))
    .join("");
  return `sha256:${salt}:${hex}`;
}

Deno.test("existing Welcome12! hashes still verify for login", async () => {
  const hash = await bcryptHash("Welcome12!");
  assertEquals(
    await verifySecret("Welcome12!", { passwordHash: hash }, null),
    true,
  );
  assertEquals(
    await verifySecret("WrongPass1!", { passwordHash: hash }, null),
    false,
  );
});

Deno.test("legacy sha256 secrets still verify and plaintext does not", async () => {
  const hash = await legacySha256("LegacyPass1!", "saltvalue");
  assertEquals(
    await verifySecret("LegacyPass1!", { passwordHash: hash }, null),
    true,
  );
  assertEquals(
    await verifySecret("LegacyPass1!", null, hash),
    true,
  );
  assertEquals(
    await verifySecret("OtherPass1!", { passwordHash: hash }, null),
    false,
  );
  assertEquals(
    await verifySecret("LegacyPass1!", null, "LegacyPass1!"),
    false,
  );
});

Deno.test("an empty secret shell does not hide a legacy hash", () => {
  const chosen = chooseLoginSecrets([
    {
      schoolId: "MAL838",
      data: { username: "0911000001", authUserId: "shell-user" },
    },
    {
      schoolId: "MAL838",
      data: {
        username: "0911000001",
        passwordHash: "sha256:salt:abc",
      },
    },
    {
      schoolId: "OTHER",
      data: { username: "0911000001", passwordHash: "$2b$other" },
    },
  ], "MAL838");
  assertEquals(chosen.length, 1);
  assertEquals(chosen[0]?.passwordHash, "sha256:salt:abc");
  assertEquals(chosen[0]?.authUserId, "shell-user");
});

Deno.test("a bcrypt secret wins over an older sha256 secret", () => {
  const chosen = chooseLoginSecrets([
    {
      schoolId: "MAL838",
      data: { passwordHash: "sha256:salt:abc", authUserId: "old" },
    },
    {
      schoolId: "MAL838",
      data: { passwordHash: "$2b$current", authUserId: "new" },
    },
  ], "MAL838");
  assertEquals(chosen.length, 1);
  assertEquals(chosen[0]?.passwordHash, "$2b$current");
  assertEquals(chosen[0]?.authUserId, "new");
});

Deno.test("school first-login template is accepted even if denylisted", () => {
  const passwords = acceptedStudentFirstLoginPasswords({
    studentPortal: { tempPasswordTemplate: "Welcome12!" },
  });
  assertEquals(passwords.includes("Welcome12!"), true);
});

Deno.test("reset password does not reopen the school template", () => {
  assertEquals(studentMayUsePortalTempPassword(null, false), true);
  assertEquals(
    studentMayUsePortalTempPassword({ mustChangePassword: true }, true),
    false,
  );
  assertEquals(
    studentMayUsePortalTempPassword({ firstLoginCompleted: false }, true),
    false,
  );
});

Deno.test("profile upsert keeps an existing secret unless Reset password", () => {
  assertEquals(
    shouldReplaceLoginSecret({ hasExistingSecret: false }),
    true,
  );
  assertEquals(
    shouldReplaceLoginSecret({ hasExistingSecret: true }),
    false,
  );
  assertEquals(
    shouldReplaceLoginSecret({
      hasExistingSecret: true,
      replacePassword: true,
    }),
    true,
  );
  assertEquals(
    hasUsableLoginSecret([{ passwordHash: "$2b$issued" }]),
    true,
  );
  assertEquals(hasUsableLoginSecret([{}], { fullName: "A" }), false);
});

Deno.test("dual-desk usernames keep a distinct school document id", () => {
  assertEquals(isDualDeskUsername("0911888123.staff"), true);
  assertEquals(isDualDeskUsername("0911888123"), false);
  assertEquals(
    accountDocId("DUAL-S1", "0911888123"),
    "DUAL-S1__0911888123",
  );
  assertEquals(
    accountDocId("DUAL-S1", "0911888123.staff"),
    "DUAL-S1__0911888123.staff",
  );
  assertEquals(usernamesMatch("0911888123", "0911888123.staff"), false);
  assertEquals(usernamesMatch("0911888123.staff", "0911888123.staff"), true);
});

Deno.test("login tile picks the complementary teacher vs staff desk", () => {
  const classroom = {
    id: "DUAL-S1__0911888123",
    data: {
      username: "0911888123",
      roleKey: "teacher",
      staffRoles: [],
      linkedTeacherId: "TCH-0001",
    },
  };
  const staff = {
    id: "DUAL-S1__0911888123.staff",
    data: {
      username: "0911888123.staff",
      roleKey: "teacher",
      staffRoles: ["human_resource"],
      linkedTeacherId: "HR-0001",
    },
  };
  const both = [classroom, staff];
  assertEquals(
    pickDeskAccount(both, false, "0911888123")?.data.linkedTeacherId,
    "TCH-0001",
  );
  assertEquals(
    pickDeskAccount(both, true, "0911888123")?.data.linkedTeacherId,
    "HR-0001",
  );
  assertEquals(
    pickDeskAccount(both, false, "0911888123.staff")?.data.linkedTeacherId,
    "HR-0001",
  );
});
