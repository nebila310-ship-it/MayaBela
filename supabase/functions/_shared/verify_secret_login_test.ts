import { assertEquals } from "jsr:@std/assert@1";
import {
  acceptedStudentFirstLoginPasswords,
  bcryptHash,
  verifySecret,
} from "./school_auth.ts";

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

Deno.test("school first-login template is accepted even if denylisted", () => {
  const passwords = acceptedStudentFirstLoginPasswords({
    studentPortal: { tempPasswordTemplate: "Welcome12!" },
  });
  assertEquals(passwords.includes("Welcome12!"), true);
});
