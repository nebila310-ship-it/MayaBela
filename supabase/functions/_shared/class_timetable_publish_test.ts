import { assert, assertEquals } from "jsr:@std/assert@1";
import {
  classNamesEquivalent,
  classTimetableDocId,
  expandClassNameAliases,
} from "./school_auth.ts";

Deno.test("compact 5A and Grade 5A are the same class", () => {
  assert(classNamesEquivalent("5A", "Grade 5A"));
  assert(classNamesEquivalent("Grade 5 A", "5A"));
  assert(!classNamesEquivalent("5A", "5B"));
});

Deno.test("JWT aliases include Grade and compact spellings", () => {
  const aliases = expandClassNameAliases("5A");
  assert(aliases.includes("5A"));
  assert(aliases.includes("Grade 5A"));
});

Deno.test("class timetable doc ids collapse Grade and compact names", () => {
  assertEquals(classTimetableDocId("5A"), classTimetableDocId("Grade 5A"));
  assertEquals(classTimetableDocId("Grade 5A"), "Grade_5A");
});
