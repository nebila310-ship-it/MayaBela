import { assertEquals } from "jsr:@std/assert@1";
import {
  accountMatchesLoginIdentifier,
  driverRegistryMatchesLogin,
  linkedDriverIdFromRegistry,
  loginSecretUsername,
  mergeLinkedIds,
  mergeOptionalId,
  passwordResetProfile,
  pickRicherAccount,
} from "./school_auth.ts";

Deno.test("empty linkedStudentIds from Reset password do not wipe children", () => {
  assertEquals(
    mergeLinkedIds([], ["STU-1", "STU-2"]),
    ["STU-1", "STU-2"],
  );
  assertEquals(mergeLinkedIds(undefined, ["STU-1"]), ["STU-1"]);
  assertEquals(mergeLinkedIds(["STU-9"], ["STU-1"]), ["STU-9"]);
});

Deno.test("missing linked teacher/driver ids keep the stored id", () => {
  assertEquals(mergeOptionalId("", "TCH-1001"), "TCH-1001");
  assertEquals(mergeOptionalId(null, "DRV-2"), "DRV-2");
  assertEquals(mergeOptionalId("TCH-9", "TCH-1001"), "TCH-9");
});

Deno.test("login matches the stored phone even when username differs", () => {
  const account = {
    username: "abebe.teacher",
    phone: "0911234567",
    roleKey: "teacher",
  };
  assertEquals(
    accountMatchesLoginIdentifier(account, "MAL838__abebe.teacher", "0911234567"),
    true,
  );
  assertEquals(
    accountMatchesLoginIdentifier(account, "MAL838__abebe.teacher", "+251911234567"),
    true,
  );
  assertEquals(
    accountMatchesLoginIdentifier(account, "MAL838__abebe.teacher", "abebe.teacher"),
    true,
  );
  assertEquals(
    accountMatchesLoginIdentifier(account, "MAL838__abebe.teacher", "0911999999"),
    false,
  );
});

Deno.test("password reset writes the secret under the stored username", () => {
  assertEquals(
    loginSecretUsername(
      { username: "abebe.teacher", phone: "0911234567" },
      "MAL838__0911234567",
    ),
    "abebe.teacher",
  );
  assertEquals(
    loginSecretUsername({ username: "0911234567" }, "MAL838__0911234567"),
    "0911234567",
  );
});

Deno.test("password reset keeps staff roles and class claims", () => {
  const next = passwordResetProfile({
    username: "0911234567",
    roleKey: "teacher",
    staffRoles: ["hr"],
    staffPermissions: ["manage_staff_accounts"],
    assignedClassNames: ["4A", "5B"],
    linkedTeacherId: "TCH-1",
    linkedStudentIds: ["STU-9"],
    password: "legacy-plain",
    mustChangePassword: false,
  });
  assertEquals(next.staffRoles, ["hr"]);
  assertEquals(next.assignedClassNames, ["4A", "5B"]);
  assertEquals(next.linkedStudentIds, ["STU-9"]);
  assertEquals(next.linkedTeacherId, "TCH-1");
  assertEquals(next.mustChangePassword, true);
  assertEquals(next.password, undefined);
});

Deno.test("a thin phone duplicate loses to the live staff account", () => {
  const ghost = {
    id: "MAL838__0911234567",
    data: {
      username: "0911234567",
      roleKey: "teacher",
      linkedTeacherId: "TCH-1",
      staffRoles: [],
      createdAt: "2026-12-21T00:00:00.000Z",
    },
  };
  const live = {
    id: "MAL838__abebe.teacher",
    data: {
      username: "abebe.teacher",
      phone: "0911234567",
      roleKey: "teacher",
      linkedTeacherId: "TCH-1",
      staffRoles: ["hr"],
      assignedClassNames: ["4A"],
      createdAt: "2026-01-01T00:00:00.000Z",
    },
  };
  const picked = pickRicherAccount([ghost, live]);
  assertEquals(picked?.id, "MAL838__abebe.teacher");
  const classroom = pickRicherAccount([
    ghost,
    {
      id: "MAL838__abebe.teacher",
      data: {
        username: "abebe.teacher",
        phone: "0911234567",
        linkedTeacherId: "TCH-1",
        staffRoles: [],
        createdAt: "2026-01-01T00:00:00.000Z",
      },
    },
  ]);
  assertEquals(classroom?.id, "MAL838__abebe.teacher");
});

Deno.test("driver registry matches login by username, phone, or id", () => {
  const row = {
    driverId: "DRV-1",
    loginUsername: "abebe.driver",
    phone: "0911999888",
  };
  assertEquals(driverRegistryMatchesLogin(row, "DRV-1", "abebe.driver"), true);
  assertEquals(driverRegistryMatchesLogin(row, "DRV-1", "0911999888"), true);
  assertEquals(driverRegistryMatchesLogin(row, "DRV-1", "+251911999888"), true);
  assertEquals(driverRegistryMatchesLogin(row, "DRV-1", "DRV-1"), true);
  assertEquals(driverRegistryMatchesLogin(row, "DRV-1", "0911000000"), false);
  assertEquals(linkedDriverIdFromRegistry(row, "OTHER"), "DRV-1");
  assertEquals(linkedDriverIdFromRegistry({}, "drv-9"), "DRV-9");
});
