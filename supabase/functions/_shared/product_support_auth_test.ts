import { assertEquals } from "jsr:@std/assert@1";
import {
  bindSupportSchool,
  LOGIN_ACCESS_REQUEST,
  type RegisteredSchool,
  type SupportCaller,
} from "./product_support_auth.ts";

const fenote: RegisteredSchool = {
  id: "TB-001",
  name: "Fenote Raey Academy",
  city: "Addis Ababa",
  campuses: ["Main Campus", "Bole Campus"],
};

const owner: SupportCaller = {
  userId: "user-1",
  username: "owner",
  role: "admin",
  schoolId: "TB-001",
};

Deno.test("a public ticket cannot claim a school id", () => {
  const bound = bindSupportSchool({
    requestType: LOGIN_ACCESS_REQUEST,
    claimedSchoolId: "TB-001",
    claimedSchoolName: "Fenote Raey Academy",
    claimedCity: "Addis Ababa",
    claimedCampus: "Main",
    caller: null,
    school: fenote,
  });
  assertEquals("error" in bound, false);
  if ("error" in bound) return;
  assertEquals(bound.schoolId, "");
  assertEquals(bound.schoolVerified, false);
  assertEquals(bound.schoolName, "Fenote Raey Academy");
  assertEquals(bound.submittedBy, "");
});

Deno.test("a public ticket that is not a login problem is refused", () => {
  const bound = bindSupportSchool({
    requestType: "Billing / licence",
    claimedSchoolId: "TB-001",
    claimedSchoolName: "Fenote Raey Academy",
    claimedCity: "Addis Ababa",
    claimedCampus: "",
    caller: null,
    school: null,
  });
  assertEquals(bound, {
    error: "Sign in to send this request.",
    status: 401,
  });
});

Deno.test("a signed-in ticket uses the registry school, not the form", () => {
  const bound = bindSupportSchool({
    requestType: "Billing / licence",
    claimedSchoolId: "OTHER-SCHOOL",
    claimedSchoolName: "Spoofed Academy",
    claimedCity: "Nowhere",
    claimedCampus: "Bole Campus",
    caller: owner,
    school: fenote,
  });
  assertEquals("error" in bound, false);
  if ("error" in bound) return;
  assertEquals(bound.schoolId, "TB-001");
  assertEquals(bound.schoolName, "Fenote Raey Academy");
  assertEquals(bound.city, "Addis Ababa");
  assertEquals(bound.campus, "Bole Campus");
  assertEquals(bound.schoolVerified, true);
  assertEquals(bound.submittedBy, "owner");
});

Deno.test("a campus that is not on the school is dropped", () => {
  const bound = bindSupportSchool({
    requestType: "Other",
    claimedSchoolId: "TB-001",
    claimedSchoolName: "Fenote Raey Academy",
    claimedCity: "Addis Ababa",
    claimedCampus: "Secret Campus",
    caller: owner,
    school: fenote,
  });
  assertEquals("error" in bound, false);
  if ("error" in bound) return;
  assertEquals(bound.campus, "");
});

Deno.test("a signed-in account with no registry row is refused", () => {
  const bound = bindSupportSchool({
    requestType: "Other",
    claimedSchoolId: "TB-001",
    claimedSchoolName: "Fenote Raey Academy",
    claimedCity: "Addis Ababa",
    claimedCampus: "",
    caller: owner,
    school: null,
  });
  assertEquals(bound, {
    error: "This account is not linked to a registered school.",
    status: 403,
  });
});
