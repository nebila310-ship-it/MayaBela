import { assertEquals, assert } from "jsr:@std/assert@1";
import {
  publicGivenName,
  publicStudentMatchBody,
  PUBLIC_STUDENT_MATCH_FORBIDDEN_KEYS,
  PUBLIC_STUDENT_MATCH_KEYS,
} from "./public_student_match.ts";

Deno.test("public match returns given name and class only", () => {
  const body = publicStudentMatchBody({
    schoolId: "LIA001",
    studentId: "STU-1013",
    fullName: "Sami Abdulaziz Bekele",
    className: "Grade 8A",
  });
  assertEquals(body.ok, true);
  assertEquals(body.givenName, "Sami");
  assertEquals(body.fullName, "Sami");
  assertEquals(body.className, "Grade 8A");
  assertEquals(body.schoolId, "LIA001");
  assertEquals(body.studentId, "STU-1013");
  assertEquals(Object.keys(body).sort(), [...PUBLIC_STUDENT_MATCH_KEYS].sort());
  for (const key of PUBLIC_STUDENT_MATCH_FORBIDDEN_KEYS) {
    assert(!(key in body), key);
  }
});

Deno.test("public given name ignores extra names and empty tokens", () => {
  assertEquals(publicGivenName("  Abebe   Kebede  "), "Abebe");
  assertEquals(publicGivenName(""), "");
});
