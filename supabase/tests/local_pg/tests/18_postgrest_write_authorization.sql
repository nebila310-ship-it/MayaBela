-- PostgREST write authorization. A signed-in school member must not be
-- able to insert or update a collection their role does not own.

set client_min_messages = warning;

drop schema if exists t cascade;
create schema t;

create table t.results (
  seq serial primary key,
  name text not null,
  passed boolean not null,
  detail text
);

create function t.claims(app_role text, uname text, extra jsonb default '{}')
returns jsonb
language sql
as $$
  select jsonb_build_object(
    'role', 'authenticated',
    'sub', gen_random_uuid(),
    'app_metadata',
    jsonb_build_object(
      'role', app_role,
      'schoolId', 'SCH1',
      'username', uname
    ) || extra
  );
$$;

create function t.upsert(claims jsonb, coll text, doc text, payload jsonb)
returns text
language plpgsql
as $$
declare
  res text := 'ok';
begin
  perform set_config('request.jwt.claims', claims::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.app_documents (collection, doc_id, school_id, data, updated_at)
    values (coll, doc, 'SCH1', payload, clock_timestamp())
    on conflict (collection, school_id, doc_id)
    do update set data = excluded.data, updated_at = excluded.updated_at;
  exception when others then
    res := 'denied:' || sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return res;
end;
$$;

create function t.doc(coll text, doc text) returns jsonb
language sql
as $$
  select data from public.app_documents
  where collection = coll and school_id = 'SCH1' and doc_id = doc;
$$;

create function t.check(name text, passed boolean, detail text default null)
returns void
language sql
as $$
  insert into t.results (name, passed, detail)
  values (name, coalesce(passed, false), detail);
$$;

create function t.allowed(name text, outcome text) returns void
language sql
as $$ select t.check(name, outcome = 'ok', outcome); $$;

create function t.denied(name text, outcome text) returns void
language sql
as $$ select t.check(name, outcome like 'denied:%', outcome); $$;

insert into public.app_documents (collection, doc_id, school_id, data) values
  ('student_registry', 'STU1', 'SCH1', '{"studentId":"STU1","className":"Grade 5A"}'),
  ('parents', 'other-parent', 'SCH1', '{"username":"other-parent","fullName":"Other"}'),
  ('conversations', 'other-thread', 'SCH1',
    '{"isBroadcast":false,"parentParticipantUsernames":["other-parent"],"messages":[]}'),
  ('teacher_registry', 'TCH-9', 'SCH1', '{"teacherId":"TCH-9"}'),
  ('exam_questions', 'q-vault', 'SCH1',
    '{"id":"q-vault","className":"Grade 9B","correctChoiceId":"c"}')
on conflict do nothing;

-- Classroom teacher: own class stays, everything else is refused.
select t.denied('teacher cannot plant a payroll row',
  t.upsert(
    t.claims('teacher', 'teacher1', '{"assignedClassNames":["Grade 5A"],"permissions":["message_parents"]}'),
    'payroll_runs', 'run-x', '{"id":"run-x","total":1}'));
select t.denied('teacher cannot write the staff directory',
  t.upsert(
    t.claims('teacher', 'teacher1', '{"assignedClassNames":["Grade 5A"]}'),
    'teacher_registry', 'TCH-9', '{"teacherId":"TCH-9","note":"edited"}'));
select t.check('staff directory unchanged',
  t.doc('teacher_registry', 'TCH-9') ->> 'note' is null);
select t.denied('teacher cannot write another class exam key',
  t.upsert(
    t.claims('teacher', 'teacher1', '{"assignedClassNames":["Grade 5A"]}'),
    'exam_questions', 'q-vault', '{"id":"q-vault","className":"Grade 9B","correctChoiceId":"hacked"}'));
select t.check('exam key unchanged',
  t.doc('exam_questions', 'q-vault') ->> 'correctChoiceId' = 'c');
select t.allowed('teacher can write an exam item for their class',
  t.upsert(
    t.claims('teacher', 'teacher1', '{"assignedClassNames":["Grade 5A"]}'),
    'exam_questions', 'q-own', '{"id":"q-own","className":"Grade 5A","prompt":"2+2"}'));
select t.denied('teacher cannot post a school-wide announcement',
  t.upsert(
    t.claims('teacher', 'teacher1', '{"assignedClassNames":["Grade 5A"]}'),
    'app_announcements', 'ann-all', '{"id":"ann-all","title":"Everyone"}'));
select t.allowed('teacher can post an announcement for their class',
  t.upsert(
    t.claims('teacher', 'teacher1', '{"assignedClassNames":["Grade 5A"]}'),
    'app_announcements', 'ann-5a', '{"id":"ann-5a","title":"5A","className":"Grade 5A"}'));
select t.denied('board view-all cannot write the exam bank',
  t.upsert(
    t.claims('teacher', 'board1', '{"staffRoles":["school_board"],"permissions":["view_all_school_data"]}'),
    'exam_questions', 'q-board', '{"id":"q-board","className":"Grade 1A"}'));
select t.allowed('principal can write an exam item',
  t.upsert(
    t.claims('teacher', 'pri1', '{"staffRoles":["principal"],"permissions":["approve_grades","view_all_school_data"]}'),
    'exam_questions', 'q-pri', '{"id":"q-pri","className":"Grade 9B"}'));
select t.allowed('HR can still write the staff directory',
  t.upsert(
    t.claims('teacher', 'hr1', '{"staffRoles":["human_resource"],"permissions":["manage_staff_accounts","view_all_school_data"]}'),
    'teacher_registry', 'TCH-1', '{"teacherId":"TCH-1"}'));

-- Parent / student rows are their own, not the whole collection.
select t.denied('parent cannot overwrite another parent row',
  t.upsert(
    t.claims('parent', 'par1', '{"linkedStudentIds":["STU1"]}'),
    'parents', 'other-parent', '{"username":"par1","fullName":"Taken"}'));
select t.check('other parent row unchanged',
  t.doc('parents', 'other-parent') ->> 'fullName' = 'Other');
select t.allowed('parent can write their own parent row',
  t.upsert(
    t.claims('parent', 'par1', '{"linkedStudentIds":["STU1"]}'),
    'parents', 'par1', '{"id":"par1","username":"par1","fullName":"Parent One"}'));
select t.denied('student cannot write another family thread',
  t.upsert(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'conversations', 'other-thread',
    '{"isBroadcast":false,"parentParticipantUsernames":["other-parent"],"messages":[{"senderUsername":"stu1","text":"hi"}]}'));
select t.denied('student cannot plant a school notification',
  t.upsert(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'app_notifications', 'n-all',
    '{"title":"skip class","recipientRole":"student","type":"announcement"}'));
select t.allowed('student can write a notice addressed to themselves',
  t.upsert(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'app_notifications', 'n-stu1',
    '{"title":"read","recipientUsername":"stu1","recipientRole":"student","type":"general"}'));

-- Driver cannot adopt another driver's directory row.
select t.denied('driver cannot write the driver directory',
  t.upsert(
    t.claims('driver', 'drv1', '{"linkedDriverId":"DRV-1"}'),
    'driver_registry', 'DRV-2', '{"driverId":"DRV-2","fullName":"Spoofed"}'));
select t.allowed('driver can write their own drivers row',
  t.upsert(
    t.claims('driver', 'drv1', '{"linkedDriverId":"DRV-1"}'),
    'drivers', 'DRV-1', '{"driverId":"DRV-1","note":"me"}'));

select case when passed then 'PASS' else 'FAIL' end as result, name,
       case when passed then null else detail end as detail
from t.results
order by seq;

do $$
declare
  failed integer;
  total integer;
begin
  select count(*) filter (where not passed), count(*) into failed, total from t.results;
  raise warning '% of % checks passed', total - failed, total;
  if failed > 0 then
    raise exception '% check(s) failed', failed;
  end if;
end;
$$;
