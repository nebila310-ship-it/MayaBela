-- Storage IDOR: a signed-in user must not download another school's file,
-- a private staff file, or another person's photo by changing the path.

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

create function t.can_read(claims jsonb, object_name text)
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
    from storage.objects
    where bucket_id = 'school-files' and name = object_name;
  exception when others then
    n := -1;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return n = 1;
end;
$$;

create function t.can_insert(claims jsonb, object_name text)
returns text
language plpgsql
as $$
declare
  res text := 'ok';
begin
  perform set_config('request.jwt.claims', claims::text, true);
  execute 'set local role authenticated';
  begin
    insert into storage.objects (bucket_id, name)
    values ('school-files', object_name);
  exception when others then
    res := sqlstate || ':' || sqlerrm;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return res;
end;
$$;

insert into storage.objects (bucket_id, name) values
  ('school-files', 'schools/SCH1/student_photos/STU1_STU1.jpg'),
  ('school-files', 'schools/SCH1/student_photos/STU2_STU2.jpg'),
  ('school-files', 'schools/SCH2/student_photos/STU9_STU9.jpg'),
  ('school-files', 'schools/SCH1/student_documents/secret.pdf'),
  ('school-files', 'schools/SCH1/institution_license_attachments/lic.pdf'),
  ('school-files', 'schools/SCH1/admission_documents/form.pdf'),
  ('school-files', 'schools/SCH1/inventory/item.pdf'),
  ('school-files', 'schools/SCH1/homework_attachments/hw.pdf'),
  ('school-files', 'schools/SCH1/branding/logo.png'),
  ('school-files', 'schools/SCH1/student_documents/branding/hidden.pdf'),
  ('school-files', 'schools/SCH1/branding/nested/logo.png'),
  ('school-files', 'schools/SCH1/driver_photos/DRV1_DRV1.jpg'),
  ('school-files', 'schools/SCH1/driver_photos/DRV2_DRV2.jpg'),
  ('school-files', '_app_setup_probe/global.txt'),
  ('school-files', 'schools/SCH1/_app_setup_probe/ok.txt'),
  ('school-files', 'schools/SCH1/../SCH2/student_photos/STU9_STU9.jpg'),
  ('school-files', 'schools/SCH1/exam_paper_attachments/paper.pdf'),
  ('school-files', 'schools/SCH1/grade_attachments/card.pdf');

select t.check('student reads own photo',
  t.can_read(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/student_photos/STU1_STU1.jpg'));
select t.check('student cannot read a classmate photo',
  not t.can_read(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/student_photos/STU2_STU2.jpg'));
select t.check('student cannot read another school photo',
  not t.can_read(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH2/student_photos/STU9_STU9.jpg'));
select t.check('student cannot read student documents',
  not t.can_read(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/student_documents/secret.pdf'));
select t.check('student can read class homework file',
  t.can_read(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/homework_attachments/hw.pdf'));
select t.check('student cannot read an exam paper',
  not t.can_read(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/exam_paper_attachments/paper.pdf'));
select t.check('teacher can read an exam paper',
  t.can_read(
    t.claims('teacher', 't1'),
    'schools/SCH1/exam_paper_attachments/paper.pdf'));
select t.check('student cannot read a grade attachment',
  not t.can_read(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/grade_attachments/card.pdf'));

select t.check('parent reads linked child photo',
  t.can_read(
    t.claims('parent', 'ada', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/student_photos/STU1_STU1.jpg'));
select t.check('parent cannot read another child photo',
  not t.can_read(
    t.claims('parent', 'ada', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/student_photos/STU2_STU2.jpg'));
select t.check('parent cannot read admission documents',
  not t.can_read(
    t.claims('parent', 'ada', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/admission_documents/form.pdf'));

select t.check('driver reads own photo',
  t.can_read(
    t.claims('driver', 'd1', '{"linkedDriverId":"DRV1"}'),
    'schools/SCH1/driver_photos/DRV1_DRV1.jpg'));
select t.check('driver cannot read another driver photo',
  not t.can_read(
    t.claims('driver', 'd1', '{"linkedDriverId":"DRV1"}'),
    'schools/SCH1/driver_photos/DRV2_DRV2.jpg'));
select t.check('driver cannot read a student photo',
  not t.can_read(
    t.claims('driver', 'd1', '{"linkedDriverId":"DRV1"}'),
    'schools/SCH1/student_photos/STU1_STU1.jpg'));

select t.check('teacher reads a student photo',
  t.can_read(
    t.claims('teacher', 't1'),
    'schools/SCH1/student_photos/STU2_STU2.jpg'));
select t.check('teacher cannot read another school photo',
  not t.can_read(
    t.claims('teacher', 't1'),
    'schools/SCH2/student_photos/STU9_STU9.jpg'));
select t.check('teacher cannot read a license file',
  not t.can_read(
    t.claims('teacher', 't1'),
    'schools/SCH1/institution_license_attachments/lic.pdf'));
select t.check('teacher cannot read inventory',
  not t.can_read(
    t.claims('teacher', 't1'),
    'schools/SCH1/inventory/item.pdf'));
select t.check('registrar teacher reads admission file',
  t.can_read(
    t.claims('teacher', 'reg', '{"staffRoles":["registrar"]}'),
    'schools/SCH1/admission_documents/form.pdf'));
select t.check('admin reads a license file',
  t.can_read(
    t.claims('admin', 'a1'),
    'schools/SCH1/institution_license_attachments/lic.pdf'));

select t.check('anon reads the logo',
  t.can_read(null, 'schools/SCH1/branding/logo.png'));
select t.check('anon cannot read a nested branding path',
  not t.can_read(null, 'schools/SCH1/student_documents/branding/hidden.pdf'));
select t.check('anon cannot read branding nested under the logo folder',
  not t.can_read(null, 'schools/SCH1/branding/nested/logo.png'));
select t.check('anon cannot read the shared probe prefix',
  not t.can_read(null, '_app_setup_probe/global.txt'));
select t.check('student cannot read a traversed path',
  not t.can_read(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/../SCH2/student_photos/STU9_STU9.jpg'));
select t.check('student reads own school probe',
  t.can_read(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/_app_setup_probe/ok.txt'));

select t.check('student cannot upload a student document',
  t.can_insert(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/student_documents/mine.pdf'
  ) like '42501:%');
select t.check('student cannot upload another photo',
  t.can_insert(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/student_photos/STU2_STU2.jpg'
  ) like '42501:%');
select t.check('student can upload own photo',
  t.can_insert(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/student_photos/STU1_STU1.jpg'
  ) = 'ok');
select t.check('student cannot upload into another school',
  t.can_insert(
    t.claims('student', 'stu1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH2/message_attachments/note.bin'
  ) like '42501:%');
select t.check('teacher cannot upload a license',
  t.can_insert(
    t.claims('teacher', 't1'),
    'schools/SCH1/institution_license_attachments/new.pdf'
  ) like '42501:%');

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
    raise exception '% of % storage authorization checks failed',
      fails, (select count(*) from t.results);
  end if;
  raise warning '% of % storage authorization checks passed',
    (select count(*) from t.results), (select count(*) from t.results);
end;
$$;
