-- Notification isolation: school, teacher-to-teacher, parent, student, driver.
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

create function t.can_read(claims jsonb, school text, doc text)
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
    where collection = 'app_notifications' and school_id = school and doc_id = doc;
  exception when others then
    n := -1;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return n = 1;
end;
$$;

create function t.reaches(claims jsonb, payload jsonb)
returns boolean
language plpgsql
as $$
declare
  ok boolean := false;
begin
  perform set_config('request.jwt.claims', claims::text, true);
  select public.app_doc_notification_reaches_viewer(payload) into ok;
  perform set_config('request.jwt.claims', '', true);
  return coalesce(ok, false);
end;
$$;

insert into public.app_documents (collection, doc_id, school_id, data)
values
  ('student_registry', 'STU-1001', 'SCH1',
   '{"id":"STU-1001","fullName":"Sara","className":"Grade 4A"}'::jsonb),
  ('student_registry', 'STU-1002', 'SCH1',
   '{"id":"STU-1002","fullName":"Kidus","className":"Grade 2A"}'::jsonb),
  ('student_registry', 'STU-2001', 'SCH2',
   '{"id":"STU-2001","fullName":"Other","className":"Grade 4A"}'::jsonb),
  ('app_auth_accounts', 'sara.tch', 'SCH1',
   '{"username":"sara.tch","roleKey":"teacher","linkedTeacherId":"TCH-SARA"}'::jsonb),
  ('app_auth_accounts', 'rami.tch', 'SCH1',
   '{"username":"rami.tch","roleKey":"teacher","linkedTeacherId":"TCH-RAMI"}'::jsonb),
  ('app_notifications', 'n-sch1-holiday', 'SCH1',
   '{"type":"announcement","recipientRole":"teacher","title":"SCH1 holiday"}'::jsonb),
  ('app_notifications', 'n-sch2-holiday', 'SCH2',
   '{"type":"announcement","recipientRole":"teacher","title":"SCH2 holiday"}'::jsonb),
  ('app_notifications', 'n-daily-4a', 'SCH1',
   '{"type":"dailyActivity","recipientRole":"teacher","targetClassName":"Grade 4A","title":"4A daily"}'::jsonb),
  ('app_notifications', 'n-daily-2a', 'SCH1',
   '{"type":"dailyActivity","recipientRole":"teacher","targetClassName":"Grade 2A","title":"2A daily"}'::jsonb),
  ('app_notifications', 'n-hw-4a', 'SCH1',
   '{"type":"homework","recipientRole":"teacher","targetClassName":"Grade 4A","title":"4A homework"}'::jsonb),
  ('app_notifications', 'n-grade-sara', 'SCH1',
   '{"type":"grade","recipientRole":"teacher","recipientStaffId":"teacher:TCH-SARA","title":"Sara grade published"}'::jsonb),
  ('app_notifications', 'n-grade-vp', 'SCH1',
   '{"type":"grade","recipientRole":"teacher","recipientStaffRole":"vice_president","title":"Awaiting VP"}'::jsonb),
  ('app_notifications', 'n-dm-sara', 'SCH1',
   '{"type":"message","recipientRole":"teacher","recipientUsername":"sara.tch","recipientStaffId":"teacher:TCH-SARA","title":"DM Sara"}'::jsonb),
  ('app_notifications', 'n-vp-only', 'SCH1',
   '{"type":"general","recipientRole":"teacher","recipientStaffRole":"vice_president","title":"VP desk"}'::jsonb),
  ('app_notifications', 'n-untargeted-msg', 'SCH1',
   '{"type":"message","recipientRole":"teacher","title":"Staff briefing"}'::jsonb),
  ('app_notifications', 'n-parent-kidus', 'SCH1',
   '{"type":"grade","recipientRole":"parent","targetStudentId":"STU-1002","title":"Kidus grade"}'::jsonb),
  ('app_notifications', 'n-parent-sara', 'SCH1',
   '{"type":"grade","recipientRole":"parent","targetStudentId":"STU-1001","title":"Sara grade"}'::jsonb),
  ('app_notifications', 'n-parent-hw-4a', 'SCH1',
   '{"type":"homework","recipientRole":"parent","targetClassName":"Grade 4A","title":"4A homework"}'::jsonb),
  ('app_notifications', 'n-parent-hw-none', 'SCH1',
   '{"type":"homework","recipientRole":"parent","title":"Stray homework"}'::jsonb),
  ('app_notifications', 'n-parent-holiday', 'SCH1',
   '{"type":"announcement","recipientRole":"parent","title":"Family holiday"}'::jsonb),
  ('app_notifications', 'n-student-kidus', 'SCH1',
   '{"type":"grade","recipientRole":"student","targetStudentId":"STU-1002","title":"Kidus card"}'::jsonb),
  ('app_notifications', 'n-driver-bus', 'SCH1',
   '{"type":"bus","recipientRole":"driver","title":"Route update"}'::jsonb),
  ('app_notifications', 'n-teacher-to-parent', 'SCH1',
   '{"type":"message","recipientRole":"teacher","recipientUsername":"sara.tch","title":"From parent"}'::jsonb);

-- Cross-school
select t.check('SCH1 teacher cannot read SCH2 holiday',
  not t.can_read(
    t.claims('SCH1','teacher','sara.tch',
      '{"linkedTeacherId":"TCH-SARA","assignedClassNames":["Grade 4A"]}'),
    'SCH2', 'n-sch2-holiday'));
select t.check('SCH2 teacher cannot read SCH1 holiday',
  not t.can_read(
    t.claims('SCH2','teacher','other.tch',
      '{"linkedTeacherId":"TCH-OTH","assignedClassNames":["Grade 4A"]}'),
    'SCH1', 'n-sch1-holiday'));
select t.check('SCH1 teacher reads own-school role-wide holiday',
  t.can_read(
    t.claims('SCH1','teacher','rami.tch',
      '{"linkedTeacherId":"TCH-RAMI","assignedClassNames":["Grade 2A"]}'),
    'SCH1', 'n-sch1-holiday'));

-- Teacher to teacher: child-named toasts stay off every teacher desk
select t.check('Grade 4A teacher does not read 4A daily activity',
  not t.can_read(
    t.claims('SCH1','teacher','sara.tch',
      '{"linkedTeacherId":"TCH-SARA","assignedClassNames":["Grade 4A"]}'),
    'SCH1', 'n-daily-4a'));
select t.check('Grade 2A teacher does not read 4A daily activity',
  not t.can_read(
    t.claims('SCH1','teacher','rami.tch',
      '{"linkedTeacherId":"TCH-RAMI","assignedClassNames":["Grade 2A"]}'),
    'SCH1', 'n-daily-4a'));
select t.check('Grade 4A teacher reads 4A homework',
  t.can_read(
    t.claims('SCH1','teacher','sara.tch',
      '{"linkedTeacherId":"TCH-SARA","assignedClassNames":["Grade 4A"]}'),
    'SCH1', 'n-hw-4a'));
select t.check('Grade 2A teacher does not read 4A homework',
  not t.can_read(
    t.claims('SCH1','teacher','rami.tch',
      '{"linkedTeacherId":"TCH-RAMI","assignedClassNames":["Grade 2A"]}'),
    'SCH1', 'n-hw-4a'));
select t.check('Named teacher still reads own grade decision',
  t.can_read(
    t.claims('SCH1','teacher','sara.tch',
      '{"linkedTeacherId":"TCH-SARA","assignedClassNames":["Grade 4A"]}'),
    'SCH1', 'n-grade-sara'));
select t.check('Peer teacher does not read that grade decision',
  not t.can_read(
    t.claims('SCH1','teacher','rami.tch',
      '{"linkedTeacherId":"TCH-RAMI","assignedClassNames":["Grade 2A"]}'),
    'SCH1', 'n-grade-sara'));
select t.check('VP staff-role grade notice reaches VP',
  t.can_read(
    t.claims('SCH1','teacher','vp.tch',
      '{"staffRoles":["vice_president"]}'),
    'SCH1', 'n-grade-vp'));
select t.check('Classroom teacher does not read VP grade notice',
  not t.can_read(
    t.claims('SCH1','teacher','sara.tch',
      '{"linkedTeacherId":"TCH-SARA","assignedClassNames":["Grade 4A"]}'),
    'SCH1', 'n-grade-vp'));
select t.check('Office staff with no class does not read 4A daily activity',
  not t.can_read(
    t.claims('SCH1','teacher','yohannes.fm',
      '{"staffRoles":["accountant"]}'),
    'SCH1', 'n-daily-4a'));
select t.check('Teacher DM stays with addressee',
  t.can_read(
    t.claims('SCH1','teacher','sara.tch',
      '{"linkedTeacherId":"TCH-SARA","assignedClassNames":["Grade 4A"]}'),
    'SCH1', 'n-dm-sara'));
select t.check('Other teacher cannot read that DM',
  not t.can_read(
    t.claims('SCH1','teacher','rami.tch',
      '{"linkedTeacherId":"TCH-RAMI","assignedClassNames":["Grade 2A"]}'),
    'SCH1', 'n-dm-sara'));
select t.check('Untargeted staff message is not a role broadcast',
  not t.can_read(
    t.claims('SCH1','teacher','rami.tch',
      '{"linkedTeacherId":"TCH-RAMI","assignedClassNames":["Grade 2A"]}'),
    'SCH1', 'n-untargeted-msg'));
select t.check('VP staff-role notice reaches VP',
  t.can_read(
    t.claims('SCH1','teacher','vp.user',
      '{"staffRoles":["vice_president"]}'),
    'SCH1', 'n-vp-only'));
select t.check('Plain teacher does not read VP staff-role notice',
  not t.can_read(
    t.claims('SCH1','teacher','sara.tch',
      '{"linkedTeacherId":"TCH-SARA","assignedClassNames":["Grade 4A"]}'),
    'SCH1', 'n-vp-only'));

-- Parent / student / driver vs other roles
select t.check('Parent reads own child grade',
  t.can_read(
    t.claims('SCH1','parent','parent.sara',
      '{"linkedStudentIds":["STU-1001"]}'),
    'SCH1', 'n-parent-sara'));
select t.check('Parent does not read another child grade',
  not t.can_read(
    t.claims('SCH1','parent','parent.sara',
      '{"linkedStudentIds":["STU-1001"]}'),
    'SCH1', 'n-parent-kidus'));
select t.check('Parent reads own-class homework',
  t.can_read(
    t.claims('SCH1','parent','parent.sara',
      '{"linkedStudentIds":["STU-1001"]}'),
    'SCH1', 'n-parent-hw-4a'));
select t.check('Parent does not read other-class homework',
  not t.can_read(
    t.claims('SCH1','parent','parent.kidus',
      '{"linkedStudentIds":["STU-1002"]}'),
    'SCH1', 'n-parent-hw-4a'));
select t.check('Parent does not read homework with no child or class',
  not t.can_read(
    t.claims('SCH1','parent','parent.sara',
      '{"linkedStudentIds":["STU-1001"]}'),
    'SCH1', 'n-parent-hw-none'));
select t.check('Parent still reads school-wide family announcement',
  t.can_read(
    t.claims('SCH1','parent','parent.sara',
      '{"linkedStudentIds":["STU-1001"]}'),
    'SCH1', 'n-parent-holiday'));
select t.check('Parent cannot read teacher DM',
  not t.can_read(
    t.claims('SCH1','parent','parent.sara',
      '{"linkedStudentIds":["STU-1001"]}'),
    'SCH1', 'n-dm-sara'));
select t.check('Student does not read another student grade',
  not t.can_read(
    t.claims('SCH1','student','student.sara',
      '{"linkedStudentId":"STU-1001","linkedStudentIds":["STU-1001"]}'),
    'SCH1', 'n-student-kidus'));
select t.check('Driver cannot read teacher holiday',
  not t.can_read(
    t.claims('SCH1','driver','drv1',
      '{"linkedDriverId":"DRV-1"}'),
    'SCH1', 'n-sch1-holiday'));
select t.check('Driver reads driver-role notice',
  t.can_read(
    t.claims('SCH1','driver','drv1',
      '{"linkedDriverId":"DRV-1"}'),
    'SCH1', 'n-driver-bus'));
select t.check('Teacher cannot read driver notice',
  not t.can_read(
    t.claims('SCH1','teacher','sara.tch',
      '{"linkedTeacherId":"TCH-SARA","assignedClassNames":["Grade 4A"]}'),
    'SCH1', 'n-driver-bus'));
select t.check('Admin still reads school teacher holiday',
  t.can_read(
    t.claims('SCH1','admin','sch1_admin'),
    'SCH1', 'n-sch1-holiday'));
select t.check('Admin cannot read other school holiday',
  not t.can_read(
    t.claims('SCH1','admin','sch1_admin'),
    'SCH2', 'n-sch2-holiday'));

-- Direct helper: 4A vs 4 A aliases
select t.check('Class alias Grade 4A reaches teacher assigned 4A',
  t.reaches(
    t.claims('SCH1','teacher','sara.tch',
      '{"linkedTeacherId":"TCH-SARA","assignedClassNames":["4A"]}'),
    '{"type":"homework","recipientRole":"teacher","targetClassName":"Grade 4A"}'::jsonb));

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
    raise exception '% of % notification isolation checks failed',
      fails, (select count(*) from t.results);
  end if;
  raise warning '% of % notification isolation checks passed',
    (select count(*) from t.results), (select count(*) from t.results);
end;
$$;
