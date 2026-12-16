-- Paid materials, authenticator seeds, parent links, and the
-- temporary-password template. Does not contact hosted Supabase.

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

create function t.check(name text, passed boolean, detail text default null)
returns void
language sql
as $$
  insert into t.results (name, passed, detail)
  values (name, coalesce(passed, false), detail);
$$;

create function t.can_read(claims jsonb, coll text, doc text)
returns boolean
language plpgsql
as $$
declare
  n integer := 0;
begin
  perform set_config('request.jwt.claims', coalesce(claims, '{}')::text, true);
  execute 'set local role authenticated';
  begin
    select count(*) into n
    from public.app_documents
    where collection = coll and school_id = 'SCH1' and doc_id = doc;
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
  ('learning_materials', 'LM-PAID', 'SCH1',
   '{"id":"LM-PAID","className":"Grade 4A","isFree":false,"price":120,"bookName":"Paid Book"}'),
  ('learning_materials', 'LM-FREE', 'SCH1',
   '{"id":"LM-FREE","className":"Grade 4A","isFree":true,"bookName":"Free Book"}'),
  ('material_purchase_requests', 'BUY-1', 'SCH1',
   '{"materialId":"LM-PAID","studentId":"STU-BUY","status":"approved"}'),
  ('parent_link_requests', 'LINK-PAR', 'SCH1',
   '{"studentId":"STU1","className":"Grade 4A","parentUsername":"par-close","hasMedicalCondition":true,"status":"approved"}'),
  ('mfa_enrollments', 'MFA-CLOSE', 'SCH1',
   '{"username":"teacher1","secret":"JBSWY3DPEHPK3PXP","enabled":false}'),
  ('school_registry', 'SCH-CLOSE', 'SCH1',
   '{"name":"Closeout School","studentPortal":{"enabled":true,"tempPasswordTemplate":"Welcome{year}"}}');

select t.check('student cannot read a paid book',
  not t.can_read(
    t.claims('student', 'stu-buy', '{"linkedStudentId":"STU-OTHER"}'),
    'learning_materials', 'LM-PAID'));
select t.check('student with an approved purchase can read the paid book',
  t.can_read(
    t.claims('student', 'stu-buy', '{"linkedStudentId":"STU-BUY"}'),
    'learning_materials', 'LM-PAID'));
select t.check('student can read a free book',
  t.can_read(
    t.claims('student', 'stu-buy', '{"linkedStudentId":"STU-OTHER"}'),
    'learning_materials', 'LM-FREE'));
select t.check('teacher cannot read a parent link',
  not t.can_read(
    t.claims('teacher', 'teacher1', '{"assignedClassNames":["Grade 4A"]}'),
    'parent_link_requests', 'LINK-PAR'));
select t.check('the parent can read their own link',
  t.can_read(t.claims('parent', 'par-close'), 'parent_link_requests', 'LINK-PAR'));
select t.check('the medical flag is not on the parent link',
  not coalesce((
    select data ? 'hasMedicalCondition'
    from public.app_documents
    where collection = 'parent_link_requests' and doc_id = 'LINK-PAR'
  ), false));
select t.check('admin can read the medical flag row',
  t.can_read(t.claims('admin', 'owner1'), 'parent_link_health_flags', 'LINK-PAR'));
select t.check('teacher cannot read the medical flag row',
  not t.can_read(t.claims('teacher', 'teacher1'), 'parent_link_health_flags', 'LINK-PAR'));
select t.check('the account holder can read the authenticator row',
  t.can_read(t.claims('teacher', 'teacher1'), 'mfa_enrollments', 'MFA-CLOSE'));
select t.check('the authenticator row does not contain the seed',
  coalesce((
    select data ->> 'secret'
    from public.app_documents
    where collection = 'mfa_enrollments' and doc_id = 'MFA-CLOSE'
  ), '') = '');
select t.check('the temporary password template left the school row',
  coalesce((
    select data #>> '{studentPortal,tempPasswordTemplate}'
    from public.app_documents
    where collection = 'school_registry' and doc_id = 'SCH-CLOSE'
  ), '') = '');
select t.check('admin can read the temporary password template',
  t.can_read(t.claims('admin', 'owner1'), 'school_portal_secrets', 'SCH-CLOSE'));
select t.check('teacher cannot read the temporary password template',
  not t.can_read(t.claims('teacher', 'teacher1'), 'school_portal_secrets', 'SCH-CLOSE'));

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
    raise exception '% of % closeout checks failed',
      fails, (select count(*) from t.results);
  end if;
  raise warning '% of % closeout checks passed',
    (select count(*) from t.results), (select count(*) from t.results);
end;
$$;
