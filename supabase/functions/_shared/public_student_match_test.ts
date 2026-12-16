import { assertEquals, assert } from "jsr:@std/assert@1";
import {
  publicStudentMatchBody,
  PUBLIC_STUDENT_MATCH_FORBIDDEN_KEYS,
  PUBLIC_STUDENT_MATCH_KEYS,
} from "./public_student_match.ts";

Deno.test("public match is a boolean and returns no profile", () => {
  const body = publicStudentMatchBody();
  assertEquals(body.ok, true);
  assertEquals(Object.keys(body).sort(), [...PUBLIC_STUDENT_MATCH_KEYS].sort());
  for (const key of PUBLIC_STUDENT_MATCH_FORBIDDEN_KEYS) {
    assert(!(key in body), key);
  }
});
