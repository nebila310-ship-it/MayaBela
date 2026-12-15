-- Upload and overwrite: a student cannot replace another person's file or
-- an exam paper, and a direct storage call cannot store a script.

set client_min_messages = warning;

drop schema if exists t cascade;
create schema t;

create table t.results (
  seq serial primary key,
  name text not null,
  passed boolean not null,
  detail text
);

create function t.claims(app_role text, uname text, sub uuid, extra jsonb default '{}')
returns jsonb
language sql
as $$
  select jsonb_build_object(
    'role', 'authenticated',
    'sub', sub,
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

create function t.can_insert(claims jsonb, object_name text, object_owner uuid)
returns text
language plpgsql
as $$
declare
  res text := 'ok';
begin
  perform set_config('request.jwt.claims', claims::text, true);
  execute 'set local role authenticated';
  begin
    insert into storage.objects (bucket_id, name, owner)
    values ('school-files', object_name, object_owner);
  exception when others then
    res := sqlstate || ':' || sqlerrm;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return res;
end;
$$;

create function t.can_replace(claims jsonb, object_name text)
returns text
language plpgsql
as $$
declare
  n integer := 0;
  res text := 'ok';
begin
  perform set_config('request.jwt.claims', claims::text, true);
  execute 'set local role authenticated';
  begin
    update storage.objects
    set metadata = '{"replaced":true}'::jsonb
    where bucket_id = 'school-files' and name = object_name;
    get diagnostics n = row_count;
    if n <> 1 then
      res := 'denied';
    end if;
  exception when others then
    res := sqlstate || ':' || sqlerrm;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return res;
end;
$$;

insert into storage.objects (bucket_id, name, owner) values
  (
    'school-files',
    'schools/SCH1/message_attachments/ada-note.pdf',
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1'
  ),
  (
    'school-files',
    'schools/SCH1/student_homework_worksheets/ada-work.pdf',
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1'
  ),
  (
    'school-files',
    'schools/SCH1/exam_paper_attachments/midterm.pdf',
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa3'
  );

select t.check('student can upload a document message',
  t.can_insert(
    t.claims('student', 'stu1', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/message_attachments/stu1-hello.pdf',
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1'
  ) = 'ok');
select t.check('student cannot upload a script',
  t.can_insert(
    t.claims('student', 'stu1', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/message_attachments/payload.html',
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1'
  ) like '42501:%');
select t.check('student cannot upload an exam paper',
  t.can_insert(
    t.claims('student', 'stu1', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/exam_paper_attachments/stolen.pdf',
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1'
  ) like '42501:%');
select t.check('student cannot upload another student photo',
  t.can_insert(
    t.claims('student', 'stu1', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/student_photos/STU2_STU2.jpg',
    'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1'
  ) like '42501:%');

select t.check('owner can replace their own message',
  t.can_replace(
    t.claims('student', 'stu1', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/message_attachments/ada-note.pdf'
  ) = 'ok');
select t.check('another student cannot replace that message',
  t.can_replace(
    t.claims('student', 'stu2', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', '{"linkedStudentId":"STU2"}'),
    'schools/SCH1/message_attachments/ada-note.pdf'
  ) = 'denied');
select t.check('teacher cannot replace a student message',
  t.can_replace(
    t.claims('teacher', 't1', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa3'),
    'schools/SCH1/message_attachments/ada-note.pdf'
  ) = 'denied');
select t.check('another student cannot replace a worksheet',
  t.can_replace(
    t.claims('student', 'stu2', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa2', '{"linkedStudentId":"STU2"}'),
    'schools/SCH1/student_homework_worksheets/ada-work.pdf'
  ) = 'denied');
select t.check('student cannot replace an exam paper',
  t.can_replace(
    t.claims('student', 'stu1', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa1', '{"linkedStudentId":"STU1"}'),
    'schools/SCH1/exam_paper_attachments/midterm.pdf'
  ) = 'denied');
select t.check('teacher can replace an exam paper',
  t.can_replace(
    t.claims('teacher', 't1', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa3'),
    'schools/SCH1/exam_paper_attachments/midterm.pdf'
  ) = 'ok');
select t.check('admin can replace a student message',
  t.can_replace(
    t.claims('admin', 'a1', 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaa4'),
    'schools/SCH1/message_attachments/ada-note.pdf'
  ) = 'ok');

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
    raise exception '% of % storage upload checks failed',
      fails, (select count(*) from t.results);
  end if;
  raise warning '% of % storage upload checks passed',
    (select count(*) from t.results), (select count(*) from t.results);
end;
$$;
