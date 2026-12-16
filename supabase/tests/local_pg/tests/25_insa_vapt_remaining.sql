-- INSA consolidated report: exam files, welfare, staff directory, bus
-- position, presence phones, authenticator seeds, and learning-material
-- overwrite. Does not contact hosted Supabase.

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
  if claims is null then
    execute 'set local role anon';
  else
    execute 'set local role authenticated';
  end if;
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

create function t.write(claims jsonb, coll text, doc text, payload jsonb)
returns text
language plpgsql
as $$
declare
  res text := 'ok';
begin
  perform set_config('request.jwt.claims', claims::text, true);
  execute 'set local role authenticated';
  begin
    insert into public.app_documents (collection, doc_id, school_id, data)
    values (coll, doc, 'SCH1', payload)
    on conflict (collection, school_id, doc_id)
    do update set data = excluded.data, updated_at = clock_timestamp();
  exception when others then
    res := sqlstate || ':' || sqlerrm;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return res;
end;
$$;

insert into public.app_documents (collection, doc_id, school_id, data)
values
  ('health_records', 'HR-VAPT', 'SCH1',
   '{"studentId":"STU-VAPT","className":"Grade 5A","severity":"mild","title":"Clinic"}'),
  ('teacher_registry', 'TCH-VAPT-1', 'SCH1',
   '{"teacherId":"TCH-VAPT-1","fullName":"Own","loginUsername":"teacher1","phone":"0911000001"}'),
  ('teacher_registry', 'TCH-VAPT-2', 'SCH1',
   '{"teacherId":"TCH-VAPT-2","fullName":"Other","loginUsername":"other-vapt","phone":"0911000002"}'),
  ('app_auth_accounts', 'SCH1__other-vapt', 'SCH1',
   '{"username":"other-vapt","roleKey":"teacher","phone":"0911000002","mustChangePassword":false}'),
  ('app_auth_accounts', 'SCH1__sd-vapt', 'SCH1',
   '{"username":"sd-vapt","roleKey":"teacher","staffRoles":["section_director"]}'),
  ('bus_live_positions', 'BUS-VAPT', 'SCH1',
   '{"driverId":"DRV-VAPT","latitude":9.0,"longitude":38.7}'),
  ('user_presence', '0911000099', 'SCH1',
   '{"phone":"0911000099","roleKey":"teacher","lastSeen":"2026-12-15T00:00:00Z"}'),
  ('mfa_enrollments', 'MFA-VAPT', 'SCH1',
   '{"username":"other-vapt","secret":"JBSWY3DPEHPK3PXPJBSWY3DPEHPK3PXP","enabled":false}'),
  ('parent_link_requests', 'LINK-VAPT', 'SCH1',
   '{"studentId":"STU-VAPT9","className":"Grade 3A","parentUsername":"parent-vapt","hasMedicalCondition":false,"status":"approved"}'),
  ('learning_materials', 'LM-VAPT', 'SCH1',
   '{"id":"LM-VAPT","className":"Grade 2C","bookName":"Alphabet","teacherId":"TCH-VAPT-2","materialName":"Letters"}');

select t.check('section director cannot read a health record',
  not t.can_read(
    t.claims('teacher', 'sd1',
      '{"staffRoles":["section_director"],"permissions":["view_students","manage_students","access_support"]}'),
    'health_records', 'HR-VAPT'));
select t.check('student affairs can read a health record',
  t.can_read(
    t.claims('teacher', 'sa1', '{"staffRoles":["student_affairs"]}'),
    'health_records', 'HR-VAPT'));
select t.check('classroom teacher cannot read the staff directory',
  not t.can_read(
    t.claims('teacher', 'teacher1', '{"assignedClassNames":["Grade 2C"]}'),
    'teacher_registry', 'TCH-VAPT-2'));
select t.check('classroom teacher reads their own staff card',
  t.can_read(
    t.claims('teacher', 'teacher1', '{"assignedClassNames":["Grade 2C"]}'),
    'teacher_registry', 'TCH-VAPT-1'));
select t.check('section director cannot read another login row',
  not t.can_read(
    t.claims('teacher', 'sd1',
      '{"staffRoles":["section_director"],"permissions":["view_staff","view_students"]}'),
    'app_auth_accounts', 'SCH1__other-vapt'));
select t.check('section director reads their own login row',
  t.can_read(
    t.claims('teacher', 'sd-vapt', '{"staffRoles":["section_director"]}'),
    'app_auth_accounts', 'SCH1__sd-vapt'));
select t.check('classroom teacher cannot read the live bus',
  not t.can_read(
    t.claims('teacher', 'teacher1', '{"assignedClassNames":["Grade 2C"]}'),
    'bus_live_positions', 'BUS-VAPT'));
select t.check('transport admin can read the live bus',
  t.can_read(
    t.claims('teacher', 'tr1', '{"staffRoles":["transport_admin"]}'),
    'bus_live_positions', 'BUS-VAPT'));
select t.check('parent can read the live bus',
  t.can_read(
    t.claims('parent', 'par1', '{"linkedStudentId":"STU1"}'),
    'bus_live_positions', 'BUS-VAPT'));
select t.check('student cannot read staff phone presence',
  not t.can_read(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'user_presence', '0911000099'));
select t.check('admin can read staff presence',
  t.can_read(t.claims('admin', 'owner1'), 'user_presence', '0911000099'));
select t.check('admin cannot read another authenticator seed',
  not t.can_read(t.claims('admin', 'owner1'), 'mfa_enrollments', 'MFA-VAPT'));
select t.check('account holder can read their authenticator row',
  t.can_read(t.claims('teacher', 'other-vapt'), 'mfa_enrollments', 'MFA-VAPT'));
select t.check('the authenticator row has no seed',
  coalesce((
    select data ->> 'secret'
    from public.app_documents
    where collection = 'mfa_enrollments' and doc_id = 'MFA-VAPT'
  ), '') = '');
select t.check('section director cannot read every parent link',
  not t.can_read(
    t.claims('teacher', 'sd1',
      '{"staffRoles":["section_director"],"permissions":["manage_parent_links","view_all_school_data"]}'),
    'parent_link_requests', 'LINK-VAPT'));

select t.check('section director cannot overwrite another class book',
  t.write(
    t.claims('teacher', 'sd1',
      '{"staffRoles":["section_director"],"permissions":["manage_learning_materials","manage_material_access"]}'),
    'learning_materials', 'LM-VAPT', '{"title":"OVERWRITTEN"}'
  ) like '42501:%');
select t.check('assigned teacher update is accepted',
  t.write(
    t.claims('teacher', 'teacher1', '{"assignedClassNames":["Grade 2C"]}'),
    'learning_materials', 'LM-VAPT', '{"title":"Updated title"}'
  ) = 'ok');
select t.check('assigned teacher keeps the original book fields',
  (select data ->> 'bookName' from public.app_documents
   where collection = 'learning_materials' and doc_id = 'LM-VAPT') = 'Alphabet'
  and (select data ->> 'title' from public.app_documents
       where collection = 'learning_materials' and doc_id = 'LM-VAPT') = 'Updated title');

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
    raise exception '% of % INSA remaining-gate checks failed',
      fails, (select count(*) from t.results);
  end if;
  raise warning '% of % INSA remaining-gate checks passed',
    (select count(*) from t.results), (select count(*) from t.results);
end;
$$;
