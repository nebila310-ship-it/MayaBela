import { assertEquals } from "jsr:@std/assert@1";
import {
  classNamesOverlap,
  filterPushCandidates,
  mergeTeacherOntoCandidate,
  parsePushCandidate,
  parsePushNotice,
  staffIdMatches,
  studentIdsMatch,
  type PushCandidate,
} from "./push_audience.ts";

function token(partial: Partial<PushCandidate> & { username: string }): PushCandidate {
  return {
    docId: partial.username,
    token: `tok-${partial.username}`,
    roleKey: "teacher",
    schoolId: "SCH1",
    staffRoles: [],
    assignedClassNames: [],
    linkedClassNames: [],
    linkedStudentIds: [],
    linkedTeacherId: "",
    linkedDriverId: "",
    linkedAdminId: "",
    ...partial,
  };
}

function names(rows: PushCandidate[]): string[] {
  return rows.map((r) => r.username).sort();
}

Deno.test("class aliases treat 4A and Grade 4A as the same class", () => {
  assertEquals(classNamesOverlap("4A", "Grade 4A"), true);
  assertEquals(classNamesOverlap("Grade 2A", "Grade 4A"), false);
});

Deno.test("student ids match with or without STU- prefix", () => {
  assertEquals(studentIdsMatch("STU-1001", "1001"), true);
  assertEquals(studentIdsMatch("STU-1001", "STU-1002"), false);
});

Deno.test("staff id matches teacher prefix or raw id", () => {
  const sara = token({
    username: "sara.tch",
    linkedTeacherId: "TCH-SARA",
  });
  assertEquals(staffIdMatches(sara, "teacher:TCH-SARA"), true);
  assertEquals(staffIdMatches(sara, "TCH-SARA"), true);
  assertEquals(staffIdMatches(sara, "teacher:TCH-RAMI"), false);
});

Deno.test("teacher class daily activity does not fan to classroom peers", () => {
  const notice = parsePushNotice({
    type: "dailyActivity",
    recipientRole: "teacher",
    targetClassName: "Grade 4A",
  });
  const rows = filterPushCandidates(notice, [
    token({ username: "sara", assignedClassNames: ["4A"], linkedTeacherId: "TCH-SARA" }),
    token({ username: "rami", assignedClassNames: ["Grade 2A"], linkedTeacherId: "TCH-RAMI" }),
    token({ username: "finance", roleKey: "teacher", staffRoles: ["accountant"] }),
  ]);
  assertEquals(rows.length, 0);
});

Deno.test("teacher class homework stays with that class", () => {
  const notice = parsePushNotice({
    type: "homework",
    recipientRole: "teacher",
    targetClassName: "Grade 4A",
  });
  const rows = filterPushCandidates(notice, [
    token({ username: "sara", assignedClassNames: ["4A"], linkedTeacherId: "TCH-SARA" }),
    token({ username: "rami", assignedClassNames: ["Grade 2A"], linkedTeacherId: "TCH-RAMI" }),
    token({ username: "finance", roleKey: "teacher", staffRoles: ["accountant"] }),
  ]);
  assertEquals(names(rows), ["sara"]);
});

Deno.test("named teacher still receives own grade decision", () => {
  const notice = parsePushNotice({
    type: "grade",
    recipientRole: "teacher",
    recipientStaffId: "teacher:TCH-SARA",
  });
  const rows = filterPushCandidates(notice, [
    token({ username: "sara", assignedClassNames: ["4A"], linkedTeacherId: "TCH-SARA" }),
    token({ username: "rami", assignedClassNames: ["Grade 4A"], linkedTeacherId: "TCH-RAMI" }),
  ]);
  assertEquals(names(rows), ["sara"]);
});

Deno.test("VP staff-role grade notice does not reach a classroom teacher", () => {
  const notice = parsePushNotice({
    type: "grade",
    recipientRole: "teacher",
    recipientStaffRole: "vice_president",
  });
  const rows = filterPushCandidates(notice, [
    token({ username: "vp", staffRoles: ["vice_president"] }),
    token({ username: "sara", assignedClassNames: ["4A"], linkedTeacherId: "TCH-SARA" }),
  ]);
  assertEquals(names(rows), ["vp"]);
});

Deno.test("teacher DM does not fan to the rest of the role", () => {
  const notice = parsePushNotice({
    type: "message",
    recipientRole: "teacher",
    recipientUsername: "sara.tch",
    recipientStaffId: "teacher:TCH-SARA",
  });
  const rows = filterPushCandidates(notice, [
    token({ username: "sara.tch", linkedTeacherId: "TCH-SARA" }),
    token({ username: "rami.tch", linkedTeacherId: "TCH-RAMI" }),
  ]);
  assertEquals(names(rows), ["sara.tch"]);
});

Deno.test("untargeted staff message is not a role broadcast", () => {
  const notice = parsePushNotice({
    type: "message",
    recipientRole: "teacher",
  });
  const rows = filterPushCandidates(notice, [
    token({ username: "sara" }),
    token({ username: "rami" }),
  ]);
  assertEquals(rows.length, 0);
});

Deno.test("role-wide holiday still reaches every teacher in the school", () => {
  const notice = parsePushNotice({
    type: "announcement",
    recipientRole: "teacher",
  });
  const rows = filterPushCandidates(notice, [
    token({ username: "sara", schoolId: "SCH1" }),
    token({ username: "rami", schoolId: "SCH1" }),
    token({ username: "other", schoolId: "SCH2" }),
  ], { schoolId: "SCH1" });
  assertEquals(names(rows), ["rami", "sara"]);
});

Deno.test("VP staff-role notice does not reach a plain teacher", () => {
  const notice = parsePushNotice({
    type: "general",
    recipientRole: "teacher",
    recipientStaffRole: "vice_president",
  });
  const rows = filterPushCandidates(notice, [
    token({ username: "vp", staffRoles: ["vice_president"] }),
    token({ username: "sara", linkedTeacherId: "TCH-SARA" }),
  ]);
  assertEquals(names(rows), ["vp"]);
});

Deno.test("parent child grade does not reach another family or a teacher", () => {
  const notice = parsePushNotice({
    type: "grade",
    recipientRole: "parent",
    targetStudentId: "STU-1001",
  });
  const rows = filterPushCandidates(notice, [
    token({
      username: "parent.sara",
      roleKey: "parent",
      linkedStudentIds: ["STU-1001"],
    }),
    token({
      username: "parent.kidus",
      roleKey: "parent",
      linkedStudentIds: ["STU-1002"],
    }),
    token({ username: "sara", roleKey: "teacher", linkedTeacherId: "TCH-SARA" }),
  ]);
  assertEquals(names(rows), ["parent.sara"]);
});

Deno.test("class homework reaches only parents of that class", () => {
  const notice = parsePushNotice({
    type: "homework",
    recipientRole: "parent",
    targetClassName: "Grade 4A",
  });
  const rows = filterPushCandidates(notice, [
    token({
      username: "parent.sara",
      roleKey: "parent",
      linkedStudentIds: ["STU-1001"],
    }),
    token({
      username: "parent.kidus",
      roleKey: "parent",
      linkedStudentIds: ["STU-1002"],
    }),
  ], { studentClassById: { "STU-1001": "Grade 4A", "STU-1002": "Grade 2A" } });
  assertEquals(names(rows), ["parent.sara"]);
});

Deno.test("driver tokens do not receive teacher notices", () => {
  const notice = parsePushNotice({
    type: "announcement",
    recipientRole: "teacher",
  });
  const rows = filterPushCandidates(notice, [
    token({ username: "sara", roleKey: "teacher" }),
    token({ username: "drv1", roleKey: "driver", linkedDriverId: "DRV-1" }),
  ]);
  assertEquals(names(rows), ["sara"]);
});

Deno.test("student grade stays with that student login", () => {
  const notice = parsePushNotice({
    type: "grade",
    recipientRole: "student",
    targetStudentId: "STU-1002",
  });
  const rows = filterPushCandidates(notice, [
    token({
      username: "student.sara",
      roleKey: "student",
      linkedStudentIds: ["STU-1001"],
    }),
    token({
      username: "student.kidus",
      roleKey: "student",
      linkedStudentIds: ["STU-1002"],
    }),
  ]);
  assertEquals(names(rows), ["student.kidus"]);
});

Deno.test("empty audience does not fan to the whole school", () => {
  const notice = parsePushNotice({ type: "general" });
  const rows = filterPushCandidates(notice, [
    token({ username: "sara" }),
    token({ username: "parent.sara", roleKey: "parent" }),
  ]);
  assertEquals(rows.length, 0);
});

Deno.test("teacher registry classes fill in missing token class lists", () => {
  const notice = parsePushNotice({
    type: "homework",
    recipientRole: "teacher",
    targetClassName: "Grade 4A",
  });
  const sara = mergeTeacherOntoCandidate(
    token({ username: "sara.tch", linkedTeacherId: "TCH-SARA" }),
    {
      teacherId: "TCH-SARA",
      loginUsername: "sara.tch",
      assignedClass: "4A",
      classAssignments: [{ className: "Grade 4A" }],
    },
  );
  const rows = filterPushCandidates(notice, [
    sara,
    token({ username: "rami.tch", linkedTeacherId: "TCH-RAMI" }),
  ]);
  assertEquals(names(rows), ["sara.tch"]);
});

Deno.test("parsePushCandidate reads token metadata", () => {
  const row = parsePushCandidate("sara.tch", {
    token: "abc",
    username: "Sara.Tch",
    roleKey: "teacher",
    schoolId: "sch1",
    linkedTeacherId: "TCH-SARA",
    staffRoles: ["vice_president"],
    assignedClassNames: ["4A"],
  });
  assertEquals(row.username, "sara.tch");
  assertEquals(row.schoolId, "SCH1");
  assertEquals(row.staffRoles, ["vice_president"]);
});
