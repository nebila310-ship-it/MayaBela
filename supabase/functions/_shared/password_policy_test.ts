import { assertEquals } from "jsr:@std/assert@1";
import {
  MIN_PASSWORD_LENGTH,
  isDeniedPassword,
  passwordPolicyError,
} from "./password_policy.ts";

Deno.test("password policy requires length, complexity, and denylist", () => {
  assertEquals(MIN_PASSWORD_LENGTH, 10);
  assertEquals(isDeniedPassword("Welcome12!"), true);
  assertEquals(isDeniedPassword("EduAba@2026"), true);
  assertEquals(isDeniedPassword("1234567890"), true);
  assertEquals(passwordPolicyError("short"), "Password must be at least 10 characters.");
  assertEquals(
    passwordPolicyError("NoSymbolHere1x"),
    "Password must include upper, lower, number, and symbol.",
  );
  assertEquals(
    passwordPolicyError("AdminPhone#2026", "adminphone"),
    "Password must not contain the username.",
  );
  assertEquals(passwordPolicyError("SchoolAdmin#2026!"), null);
});
