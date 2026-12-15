import { assertEquals } from "jsr:@std/assert@1";
import { blockUnverifiedParentSignup } from "./parent_registration.ts";

Deno.test("a new parent account requires a verified child", () => {
  assertEquals(
    blockUnverifiedParentSignup(false, 0),
    "A student id and matching date of birth are required.",
  );
  assertEquals(blockUnverifiedParentSignup(false, 1), null);
});

Deno.test("an existing parent may sign in again without another child", () => {
  assertEquals(blockUnverifiedParentSignup(true, 0), null);
});
