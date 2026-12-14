-- Students must not read the vaulted exam question bank or answer keys.
-- Published class papers stay readable. Does not contact hosted Supabase.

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

create function t.can_read(claims jsonb, school text, coll text, doc text)
returns boolean
language plpgsql
as $$
declare
  n integer := 0;
begin
  perform set_config('request.jwt.claims', claims::text, true);
  execute 'set local role authenticated';
  begin
    select count(*) into n
    from public.app_documents
    where collection = coll and school_id = school and doc_id = doc;
  exception when others then
    n := -1;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return n = 1;
end;
$$;

create function t.question_has_key(claims jsonb, school text, doc text)
returns boolean
language plpgsql
as $$
declare
  key text;
begin
  perform set_config('request.jwt.claims', claims::text, true);
  execute 'set local role authenticated';
  begin
    select data ->> 'correctChoiceId' into key
    from public.app_documents
    where collection = 'exam_questions' and school_id = school and doc_id = doc;
  exception when others then
    key := null;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(key, '') <> '';
end;
$$;

insert into public.app_documents (collection, doc_id, school_id, data)
values
  ('student_registry', 'STU-EX1', 'SCH1',
   '{"id":"STU-EX1","studentId":"STU-EX1","fullName":"Sara","className":"Grade 4A"}'::jsonb),
  ('exam_questions', 'Q-VAULT', 'SCH1',
   '{"id":"Q-VAULT","prompt":"2+2?","type":"mcq","correctChoiceId":"B","vaultAccess":"vault","choices":[{"id":"A","text":"3"},{"id":"B","text":"4"}]}'::jsonb),
  ('exam_questions', 'Q-PRIV', 'SCH1',
   '{"id":"Q-PRIV","prompt":"Capital?","type":"mcq","correctChoiceId":"A","vaultAccess":"private","choices":[{"id":"A","text":"Addis"}]}'::jsonb),
  ('exam_papers', 'EX-DRAFT', 'SCH1',
   '{"id":"EX-DRAFT","title":"Draft vault paper","className":"Grade 4A","status":"draft","vaultAccess":"vault","questionIds":["Q-VAULT"]}'::jsonb),
  ('exam_papers', 'EX-PUB', 'SCH1',
   '{"id":"EX-PUB","title":"Open sitting","className":"Grade 4A","status":"published","questionIds":["Q-VAULT"]}'::jsonb),
  ('exam_papers', 'EX-OTHER', 'SCH1',
   '{"id":"EX-OTHER","title":"Other class","className":"Grade 9B","status":"published","questionIds":["Q-PRIV"]}'::jsonb);

select t.check('Student cannot read vaulted exam question',
  not t.can_read(
    t.claims('SCH1','student','student.sara',
      '{"linkedStudentId":"STU-EX1","linkedClassNames":["Grade 4A"]}'),
    'SCH1', 'exam_questions', 'Q-VAULT'));
select t.check('Student cannot read private exam question',
  not t.can_read(
    t.claims('SCH1','student','student.sara',
      '{"linkedStudentId":"STU-EX1","linkedClassNames":["Grade 4A"]}'),
    'SCH1', 'exam_questions', 'Q-PRIV'));
select t.check('Student cannot read correct answers from the bank',
  not t.question_has_key(
    t.claims('SCH1','student','student.sara',
      '{"linkedStudentId":"STU-EX1","linkedClassNames":["Grade 4A"]}'),
    'SCH1', 'Q-VAULT'));
select t.check('Student cannot read draft vault paper',
  not t.can_read(
    t.claims('SCH1','student','student.sara',
      '{"linkedStudentId":"STU-EX1","linkedClassNames":["Grade 4A"]}'),
    'SCH1', 'exam_papers', 'EX-DRAFT'));
select t.check('Student reads published paper for own class',
  t.can_read(
    t.claims('SCH1','student','student.sara',
      '{"linkedStudentId":"STU-EX1","linkedClassNames":["Grade 4A"]}'),
    'SCH1', 'exam_papers', 'EX-PUB'));
select t.check('Student does not read published paper for another class',
  not t.can_read(
    t.claims('SCH1','student','student.sara',
      '{"linkedStudentId":"STU-EX1","linkedClassNames":["Grade 4A"]}'),
    'SCH1', 'exam_papers', 'EX-OTHER'));
select t.check('Teacher still reads vault question',
  t.can_read(
    t.claims('SCH1','teacher','sara.tch',
      '{"assignedClassNames":["Grade 4A"],"linkedClassNames":["Grade 4A"]}'),
    'SCH1', 'exam_questions', 'Q-VAULT'));
select t.check('Teacher still reads correct answer key',
  t.question_has_key(
    t.claims('SCH1','teacher','sara.tch',
      '{"assignedClassNames":["Grade 4A"],"linkedClassNames":["Grade 4A"]}'),
    'SCH1', 'Q-VAULT'));
select t.check('Admin still reads vault question',
  t.can_read(
    t.claims('SCH1','admin','sch1_admin'),
    'SCH1', 'exam_questions', 'Q-PRIV'));
select t.check('Teacher still reads draft paper',
  t.can_read(
    t.claims('SCH1','teacher','sara.tch',
      '{"assignedClassNames":["Grade 4A"],"linkedClassNames":["Grade 4A"]}'),
    'SCH1', 'exam_papers', 'EX-DRAFT'));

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
    raise exception '% of % student exam-bank isolation checks failed',
      fails, (select count(*) from t.results);
  end if;
  raise warning '% of % student exam-bank isolation checks passed',
    (select count(*) from t.results), (select count(*) from t.results);
end;
$$;
