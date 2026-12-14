-- Student grade reports are own-record only. A classmate in the same room
-- must not download another student's report card (HIBIR IDOR).
-- Does not contact hosted Supabase.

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

insert into public.app_documents (collection, doc_id, school_id, data)
values
  ('student_registry', 'STU-GR1', 'SCH1',
   '{"id":"STU-GR1","studentId":"STU-GR1","fullName":"Sara","className":"Grade 4A"}'::jsonb),
  ('student_registry', 'STU-GR3', 'SCH1',
   '{"id":"STU-GR3","studentId":"STU-GR3","fullName":"Daniel","className":"Grade 4A"}'::jsonb),
  ('student_registry', 'STU-GR9', 'SCH2',
   '{"id":"STU-GR9","studentId":"STU-GR9","fullName":"Other","className":"Grade 4A"}'::jsonb),
  ('grade_reports', 'gr-own', 'SCH1',
   '{"studentId":"STU-GR1","studentName":"Sara","className":"Grade 4A","term":"Term 1","subjects":[{"subject":"Math","score":88}]}'::jsonb),
  ('grade_reports', 'gr-peer', 'SCH1',
   '{"studentId":"STU-GR3","studentName":"Daniel","className":"Grade 4A","term":"Term 1","subjects":[{"subject":"Math","score":42}]}'::jsonb),
  ('grade_reports', 'gr-own-alias', 'SCH1',
   '{"studentId":"GR1","studentName":"Sara","className":"Grade 4A","term":"Term 2","subjects":[{"subject":"English","score":90}]}'::jsonb),
  ('grade_reports', 'gr-own-ids', 'SCH1',
   '{"studentIds":["STU-GR1"],"studentName":"Sara","className":"Grade 4A","term":"Term 3","subjects":[{"subject":"Science","score":85}]}'::jsonb),
  ('grade_reports', 'gr-class-only', 'SCH1',
   '{"studentName":"Mystery","className":"Grade 4A","term":"Term 1","subjects":[{"subject":"Art","score":99}]}'::jsonb),
  ('grade_reports', 'gr-other-school', 'SCH2',
   '{"studentId":"STU-GR9","studentName":"Other","className":"Grade 4A","term":"Term 1","subjects":[{"subject":"Math","score":70}]}'::jsonb),
  ('homework', 'hw-gr-4a', 'SCH1',
   '{"id":"hw-gr-4a","className":"Grade 4A","subject":"Math","title":"Fractions"}'::jsonb);

select t.check('Student reads own grade report',
  t.can_read(
    t.claims('SCH1','student','student.sara',
      '{"linkedStudentId":"STU-GR1","linkedStudentIds":["STU-GR1"]}'),
    'SCH1', 'grade_reports', 'gr-own'));
select t.check('Student does not read classmate grade report',
  not t.can_read(
    t.claims('SCH1','student','student.sara',
      '{"linkedStudentId":"STU-GR1","linkedStudentIds":["STU-GR1"]}'),
    'SCH1', 'grade_reports', 'gr-peer'));
select t.check('Student reads own report when studentId omits STU- prefix',
  t.can_read(
    t.claims('SCH1','student','student.sara',
      '{"linkedStudentId":"STU-GR1","linkedStudentIds":["STU-GR1"]}'),
    'SCH1', 'grade_reports', 'gr-own-alias'));
select t.check('Student reads own report keyed only on studentIds array',
  t.can_read(
    t.claims('SCH1','student','student.sara',
      '{"linkedStudentId":"STU-GR1","linkedStudentIds":["STU-GR1"]}'),
    'SCH1', 'grade_reports', 'gr-own-ids'));
select t.check('Student does not read class-only report without student id',
  not t.can_read(
    t.claims('SCH1','student','student.sara',
      '{"linkedStudentId":"STU-GR1","linkedStudentIds":["STU-GR1"]}'),
    'SCH1', 'grade_reports', 'gr-class-only'));
select t.check('Classmate does not read Sara grade report',
  not t.can_read(
    t.claims('SCH1','student','student.daniel',
      '{"linkedStudentId":"STU-GR3","linkedStudentIds":["STU-GR3"]}'),
    'SCH1', 'grade_reports', 'gr-own'));
select t.check('Student still reads class homework',
  t.can_read(
    t.claims('SCH1','student','student.sara',
      '{"linkedStudentId":"STU-GR1","linkedStudentIds":["STU-GR1"]}'),
    'SCH1', 'homework', 'hw-gr-4a'));
select t.check('Parent reads linked child grade report',
  t.can_read(
    t.claims('SCH1','parent','parent.sara',
      '{"linkedStudentId":"STU-GR1","linkedStudentIds":["STU-GR1"]}'),
    'SCH1', 'grade_reports', 'gr-own'));
select t.check('Parent does not read classmate grade report',
  not t.can_read(
    t.claims('SCH1','parent','parent.sara',
      '{"linkedStudentId":"STU-GR1","linkedStudentIds":["STU-GR1"]}'),
    'SCH1', 'grade_reports', 'gr-peer'));
select t.check('Homeroom teacher still reads class grade reports',
  t.can_read(
    t.claims('SCH1','teacher','sara.tch',
      '{"assignedClassNames":["Grade 4A"],"linkedClassNames":["Grade 4A"]}'),
    'SCH1', 'grade_reports', 'gr-peer'));
select t.check('Admin still reads school grade reports',
  t.can_read(
    t.claims('SCH1','admin','sch1_admin'),
    'SCH1', 'grade_reports', 'gr-peer'));
select t.check('Student cannot read other school grade report',
  not t.can_read(
    t.claims('SCH1','student','student.sara',
      '{"linkedStudentId":"STU-GR1","linkedStudentIds":["STU-GR1"]}'),
    'SCH2', 'grade_reports', 'gr-other-school'));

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
    raise exception '% of % student grade-report isolation checks failed',
      fails, (select count(*) from t.results);
  end if;
  raise warning '% of % student grade-report isolation checks passed',
    (select count(*) from t.results), (select count(*) from t.results);
end;
$$;
