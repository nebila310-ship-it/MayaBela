-- Classroom teachers may enter and submit grades. They must not approve or
-- publish to parents. Does not contact hosted Supabase.

set client_min_messages = warning;

drop schema if exists t cascade;
create schema t;

create table t.results (
  seq serial primary key,
  name text not null,
  passed boolean not null,
  detail text
);

create function t.claims(school text, app_role text, uname text, extra jsonb default '{}')
returns jsonb
language sql
as $$
  select jsonb_build_object(
    'role', 'authenticated',
    'sub', gen_random_uuid(),
    'app_metadata',
    jsonb_build_object(
      'role', app_role,
      'schoolId', school,
      'username', uname
    ) || extra
  );
$$;

create function t.check(name text, passed boolean, detail text default null)
returns void
language sql
as $$
  insert into t.results (name, passed, detail)
  values (name, coalesce(passed, false), detail);
$$;

create function t.upsert(claims jsonb, school text, coll text, doc text, payload jsonb)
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
    values (coll, doc, school, payload, clock_timestamp())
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

create function t.doc(school text, coll text, doc text) returns jsonb
language sql
as $$
  select data from public.app_documents
  where collection = coll and school_id = school and doc_id = doc;
$$;

create function t.teacher() returns jsonb
language sql
as $$
  select t.claims('SCH1', 'teacher', 'teacher.sara',
    '{"assignedClassNames":["Grade 4A"],"linkedClassNames":["Grade 4A"],'
    '"permissions":["access_support","message_parents"]}');
$$;

create function t.principal() returns jsonb
language sql
as $$
  -- staffRoles carry approve_grades in the catalog. view_all_school_data is
  -- still required on the JWT so RLS lets the principal write the row.
  select t.claims('SCH1', 'teacher', 'pri1',
    '{"staffRoles":["principal"],'
    '"permissions":["view_all_school_data"]}');
$$;

create function t.admin() returns jsonb
language sql
as $$
  select t.claims('SCH1', 'admin', 'sch1_admin');
$$;

insert into public.app_documents (collection, doc_id, school_id, data)
values
  ('student_registry', 'STU-GA1', 'SCH1',
   '{"id":"STU-GA1","studentId":"STU-GA1","fullName":"Sara","className":"Grade 4A"}'::jsonb);

select t.check('Teacher write of a self-approved report is accepted',
  t.upsert(t.teacher(), 'SCH1', 'grade_reports', 'gr-ga1',
    '{"studentId":"STU-GA1","studentName":"Sara","className":"Grade 4A",'
    '"term":"Term 1","reportCardPublished":true,'
    '"subjects":[{"subject":"Math","score":88,"status":"approved",'
    '"publishedToParents":true}]}') = 'ok');

select t.check('Teacher cannot stamp approved or parent publication',
  t.doc('SCH1','grade_reports','gr-ga1') ->> 'reportCardPublished' = 'false'
  and t.doc('SCH1','grade_reports','gr-ga1') -> 'subjects' -> 0 ->> 'status'
      = 'pendingApproval'
  and t.doc('SCH1','grade_reports','gr-ga1') -> 'subjects' -> 0 ->> 'publishedToParents'
      = 'false',
  t.doc('SCH1','grade_reports','gr-ga1')::text);

select t.check('Teacher can submit a draft for approval',
  t.upsert(t.teacher(), 'SCH1', 'grade_reports', 'gr-ga1',
    '{"studentId":"STU-GA1","studentName":"Sara","className":"Grade 4A",'
    '"term":"Term 1","reportCardPublished":false,'
    '"subjects":[{"subject":"Math","score":90,"status":"pendingApproval",'
    '"publishedToParents":false}]}') = 'ok'
  and t.doc('SCH1','grade_reports','gr-ga1') -> 'subjects' -> 0 ->> 'status'
      = 'pendingApproval'
  and t.doc('SCH1','grade_reports','gr-ga1') -> 'subjects' -> 0 ->> 'score' = '90');

select t.check('Principal can approve and publish',
  t.upsert(t.principal(), 'SCH1', 'grade_reports', 'gr-ga1',
    '{"studentId":"STU-GA1","studentName":"Sara","className":"Grade 4A",'
    '"term":"Term 1","reportCardPublished":true,'
    '"subjects":[{"subject":"Math","score":90,"status":"approved",'
    '"publishedToParents":true,"publishedAt":"2026-12-15T12:00:00Z"}]}') = 'ok'
  and t.doc('SCH1','grade_reports','gr-ga1') ->> 'reportCardPublished' = 'true'
  and t.doc('SCH1','grade_reports','gr-ga1') -> 'subjects' -> 0 ->> 'status'
      = 'approved'
  and t.doc('SCH1','grade_reports','gr-ga1') -> 'subjects' -> 0 ->> 'publishedToParents'
      = 'true');

select t.check('Teacher re-sync cannot unpublish an approved report',
  t.upsert(t.teacher(), 'SCH1', 'grade_reports', 'gr-ga1',
    '{"studentId":"STU-GA1","studentName":"Sara","className":"Grade 4A",'
    '"term":"Term 1","reportCardPublished":false,'
    '"subjects":[{"subject":"Math","score":40,"status":"draft",'
    '"publishedToParents":false}]}') = 'ok'
  and t.doc('SCH1','grade_reports','gr-ga1') ->> 'reportCardPublished' = 'true'
  and t.doc('SCH1','grade_reports','gr-ga1') -> 'subjects' -> 0 ->> 'status'
      = 'approved'
  and t.doc('SCH1','grade_reports','gr-ga1') -> 'subjects' -> 0 ->> 'publishedToParents'
      = 'true'
  and t.doc('SCH1','grade_reports','gr-ga1') -> 'subjects' -> 0 ->> 'score' = '40');

select t.check('School admin can publish a new report card',
  t.upsert(t.admin(), 'SCH1', 'grade_reports', 'gr-ga2',
    '{"studentId":"STU-GA1","studentName":"Sara","className":"Grade 4A",'
    '"term":"Term 2","reportCardPublished":true,'
    '"subjects":[{"subject":"English","score":70,"status":"approved",'
    '"publishedToParents":true}]}') = 'ok'
  and t.doc('SCH1','grade_reports','gr-ga2') ->> 'reportCardPublished' = 'true'
  and t.doc('SCH1','grade_reports','gr-ga2') -> 'subjects' -> 0 ->> 'status'
      = 'approved');

select result, name, detail
from (
  select case when passed then 'PASS' else 'FAIL' end as result, name, detail
  from t.results
  order by seq
) s;

do $$
declare
  fails int;
begin
  select count(*) into fails from t.results where not passed;
  if fails > 0 then
    raise exception '% of % grade-approval workflow checks failed',
      fails, (select count(*) from t.results);
  end if;
  raise warning '% of % grade-approval workflow checks passed',
    (select count(*) from t.results), (select count(*) from t.results);
end;
$$;
