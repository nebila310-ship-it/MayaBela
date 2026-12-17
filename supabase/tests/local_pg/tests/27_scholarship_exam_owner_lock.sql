-- A service-role upsert cannot rebind a scholarship or an exam sitting
-- onto another student. A student JWT cannot award themselves. Staff can
-- still award and score when the stored student id stays.

set client_min_messages = warning;

drop schema if exists t cascade;
create schema t;

create table t.results (
  seq serial primary key,
  name text not null,
  passed boolean not null,
  detail text
);

create function t.check(name text, passed boolean, detail text default null)
returns void
language sql
as $$
  insert into t.results (name, passed, detail)
  values (name, coalesce(passed, false), detail);
$$;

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

create function t.as_role(p_role text, claims jsonb, p_collection text, p_doc text, payload jsonb)
returns text
language plpgsql
as $$
declare
  res text := 'ok';
begin
  perform set_config('request.jwt.claims', coalesce(claims::text, ''), true);
  execute format('set local role %I', p_role);
  begin
    insert into public.app_documents (collection, doc_id, school_id, data, updated_at)
    values (p_collection, p_doc, 'SCH1', payload, clock_timestamp())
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

create function t.doc(p_collection text, doc text) returns jsonb
language sql
as $$
  select data from public.app_documents
  where collection = p_collection and school_id = 'SCH1' and doc_id = doc;
$$;

create function t.lock(claims jsonb, p_collection text, p_new jsonb, p_old jsonb)
returns jsonb
language plpgsql
as $$
declare
  result jsonb;
begin
  perform set_config('request.jwt.claims', coalesce(claims::text, ''), true);
  result := public.app_doc_lock_owned_student_row(p_collection, p_new, p_old);
  perform set_config('request.jwt.claims', '', true);
  return result;
end;
$$;

insert into public.app_documents (collection, doc_id, school_id, data)
values
  ('scholarships', 'SCH-A', 'SCH1',
   '{"id":"SCH-A","studentId":"STU2","status":"awarded","snapshotAverage":88,"minAverage":80}'::jsonb),
  ('exam_attempts', 'AT-A', 'SCH1',
   '{"id":"AT-A","studentId":"STU2","status":"scored","scoredBy":"Teacher1","pushedToMarkbook":true,"answers":[{"questionId":"Q1","choiceId":"A","pointsAwarded":4}]}'::jsonb);

select t.check('service role cannot rebind a scholarship',
  t.as_role('service_role', '{}'::jsonb, 'scholarships', 'SCH-A',
    '{"id":"SCH-A","studentId":"STU1","status":"awarded","snapshotAverage":99}'::jsonb
  ) = 'ok'
  and t.doc('scholarships', 'SCH-A') ->> 'studentId' = 'STU2'
  and t.doc('scholarships', 'SCH-A') ->> 'status' = 'awarded'
  and (t.doc('scholarships', 'SCH-A') ->> 'snapshotAverage')::numeric = 88);

select t.check('service role cannot rebind an exam sitting',
  t.as_role('service_role', '{}'::jsonb, 'exam_attempts', 'AT-A',
    '{"id":"AT-A","studentId":"STU1","status":"scored","scoredBy":"auto","pushedToMarkbook":true,"answers":[]}'::jsonb
  ) = 'ok'
  and t.doc('exam_attempts', 'AT-A') ->> 'studentId' = 'STU2'
  and t.doc('exam_attempts', 'AT-A') ->> 'scoredBy' = 'Teacher1'
  and coalesce((t.doc('exam_attempts', 'AT-A') ->> 'pushedToMarkbook')::boolean, false) = true);

select t.check('a student jwt cannot award a new scholarship',
  t.lock(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'scholarships',
    '{"id":"SCH-NEW","studentId":"STU1","status":"awarded","snapshotAverage":99}'::jsonb,
    null
  ) ->> 'status' = 'applied');

select t.check('a student jwt cannot change a stored award',
  t.lock(
    t.claims('student', 'stu2', '{"linkedStudentId":"STU2"}'),
    'scholarships',
    '{"id":"SCH-A","studentId":"STU2","status":"declined"}'::jsonb,
    '{"id":"SCH-A","studentId":"STU2","status":"awarded","snapshotAverage":88}'::jsonb
  ) ->> 'status' = 'awarded');

select t.check('staff can still award through the service role',
  t.as_role('service_role', '{}'::jsonb, 'scholarships', 'SCH-NEW',
    '{"id":"SCH-NEW","studentId":"STU1","status":"awarded","snapshotAverage":91}'::jsonb
  ) = 'ok'
  and t.doc('scholarships', 'SCH-NEW') ->> 'status' = 'awarded'
  and (t.doc('scholarships', 'SCH-NEW') ->> 'snapshotAverage')::numeric = 91);

select t.check('staff can still score an existing sitting',
  t.as_role('service_role', '{}'::jsonb, 'exam_attempts', 'AT-A',
    '{"id":"AT-A","studentId":"STU2","status":"scored","scoredBy":"Teacher1","pushedToMarkbook":true,"answers":[{"questionId":"Q1","choiceId":"A","pointsAwarded":4}]}'::jsonb
  ) = 'ok'
  and t.doc('exam_attempts', 'AT-A') ->> 'studentId' = 'STU2'
  and t.doc('exam_attempts', 'AT-A') ->> 'scoredBy' = 'Teacher1');

select t.check('a qualifying student application stays eligible',
  t.lock(
    t.claims('parent', 'par1', '{"linkedStudentIds":["STU3"]}'),
    'scholarships',
    '{"id":"SCH-EL","studentId":"STU3","status":"eligible"}'::jsonb,
    null
  ) ->> 'status' = 'eligible');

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
    raise exception '% of % scholarship/exam owner-lock checks failed',
      fails, (select count(*) from t.results);
  end if;
  raise warning '% of % scholarship/exam owner-lock checks passed',
    (select count(*) from t.results), (select count(*) from t.results);
end;
$$;
