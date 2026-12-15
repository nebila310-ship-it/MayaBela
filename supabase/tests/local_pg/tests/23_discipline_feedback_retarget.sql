-- A teacher must not move a discipline case onto another student, file it
-- as someone else, or claim and retarget a curriculum note. The desk can
-- close a case without changing who it is about. An academic lead can
-- resolve a note without rewriting it.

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

create function t.upsert(claims jsonb, p_collection text, p_doc text, payload jsonb)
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
    values (p_collection, p_doc, 'SCH1', payload, clock_timestamp())
    on conflict (collection, school_id, doc_id)
    do update set data = excluded.data, updated_at = excluded.updated_at;
  exception when others then
    res := 'denied:' || sqlstate || ':' || sqlerrm;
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

create function t.teacher(uname text, extra jsonb default '{}') returns jsonb
language sql
as $$
  select t.claims(
    'teacher',
    uname,
    '{"assignedClassNames":["Grade 5A"]}'::jsonb || extra
  );
$$;

insert into public.app_documents (collection, doc_id, school_id, data)
values
  (
    'discipline_cases', 'DC1', 'SCH1',
    '{"id":"DC1","studentId":"STU1","studentName":"Sara","className":"Grade 5A","reporterId":"keeper","title":"Fight at break","description":"In the yard","status":"submitted","outcome":"none"}'::jsonb
  ),
  (
    'discipline_cases', 'DC2', 'SCH1',
    '{"id":"DC2","studentId":"STU1","studentName":"Sara","className":"Grade 5A","reporterId":"author1","title":"Late","description":"Third time","status":"submitted","outcome":"none"}'::jsonb
  ),
  (
    'curriculum_feedback', 'CF1', 'SCH1',
    '{"id":"CF1","authorUsername":"keeper","authorRole":"teacher","curriculumUnitId":"U1","body":"The unit is too fast","status":"open"}'::jsonb
  ),
  (
    'curriculum_feedback', 'CF2', 'SCH1',
    '{"id":"CF2","authorUsername":"author1","authorRole":"teacher","curriculumUnitId":"U1","body":"Needs examples","status":"open"}'::jsonb
  );

select t.check(
  'teacher cannot file a resolved case as someone else',
  (
    select t.upsert(
      t.teacher('author1'),
      'discipline_cases',
      'DC-NEW',
      '{"id":"DC-NEW","studentId":"STU2","className":"Grade 5A","reporterId":"principal","title":"Late","status":"resolved","outcome":"suspension"}'::jsonb
    )
  ) = 'ok'
  and t.doc('discipline_cases', 'DC-NEW') ->> 'reporterId' = 'author1'
  and t.doc('discipline_cases', 'DC-NEW') ->> 'status' = 'submitted'
  and t.doc('discipline_cases', 'DC-NEW') ->> 'outcome' = 'none'
  and t.doc('discipline_cases', 'DC-NEW') ->> 'studentId' = 'STU2'
  and t.doc('discipline_cases', 'DC-NEW') ->> 'title' = 'Late'
);

select t.check(
  'teacher cannot retarget another reporter''s case',
  (
    select t.upsert(
      t.teacher('author1'),
      'discipline_cases',
      'DC1',
      '{"id":"DC1","studentId":"STU9","studentName":"Other","className":"Grade 5A","reporterId":"author1","title":"Rewritten","description":"False","status":"resolved"}'::jsonb
    )
  ) = 'ok'
  and t.doc('discipline_cases', 'DC1') ->> 'studentId' = 'STU1'
  and t.doc('discipline_cases', 'DC1') ->> 'reporterId' = 'keeper'
  and t.doc('discipline_cases', 'DC1') ->> 'title' = 'Fight at break'
  and t.doc('discipline_cases', 'DC1') ->> 'status' = 'submitted'
);

select t.check(
  'reporter cannot rewrite or move their own case',
  (
    select t.upsert(
      t.teacher('author1'),
      'discipline_cases',
      'DC2',
      '{"id":"DC2","studentId":"STU9","className":"Grade 5A","reporterId":"author1","title":"Changed","description":"False","status":"resolved"}'::jsonb
    )
  ) = 'ok'
  and t.doc('discipline_cases', 'DC2') ->> 'studentId' = 'STU1'
  and t.doc('discipline_cases', 'DC2') ->> 'title' = 'Late'
  and t.doc('discipline_cases', 'DC2') ->> 'description' = 'Third time'
  and t.doc('discipline_cases', 'DC2') ->> 'status' = 'submitted'
);

select t.check(
  'student affairs can close a case without retargeting it',
  (
    select t.upsert(
      t.teacher('sa1', '{"staffRoles":["student_affairs"],"permissions":["manage_students","view_all_school_data"]}'::jsonb),
      'discipline_cases',
      'DC2',
      '{"id":"DC2","studentId":"STU9","studentName":"Other","className":"Grade 5A","reporterId":"sa1","title":"Changed","status":"resolved","outcome":"warning"}'::jsonb
    )
  ) = 'ok'
  and t.doc('discipline_cases', 'DC2') ->> 'studentId' = 'STU1'
  and t.doc('discipline_cases', 'DC2') ->> 'reporterId' = 'author1'
  and t.doc('discipline_cases', 'DC2') ->> 'title' = 'Late'
  and t.doc('discipline_cases', 'DC2') ->> 'status' = 'resolved'
  and t.doc('discipline_cases', 'DC2') ->> 'outcome' = 'warning'
);

update public.app_documents
set data = data || '{"status":"investigating","escalatedTo":"principal"}'::jsonb
where collection = 'discipline_cases' and doc_id = 'DC1' and school_id = 'SCH1';

select t.check(
  'escalated principal records an outcome without moving the student',
  (
    select t.upsert(
      t.teacher('pri1', '{"staffRoles":["principal"],"permissions":["view_all_school_data"]}'::jsonb),
      'discipline_cases',
      'DC1',
      '{"id":"DC1","studentId":"STU9","className":"Grade 5A","status":"resolved","outcome":"suspension","escalatedTo":""}'::jsonb
    )
  ) = 'ok'
  and t.doc('discipline_cases', 'DC1') ->> 'studentId' = 'STU1'
  and t.doc('discipline_cases', 'DC1') ->> 'reporterId' = 'keeper'
  and t.doc('discipline_cases', 'DC1') ->> 'outcome' = 'suspension'
  and t.doc('discipline_cases', 'DC1') ->> 'escalatedTo' = ''
);

select t.check(
  'teacher cannot claim or retarget a curriculum note',
  (
    select t.upsert(
      t.teacher('author1'),
      'curriculum_feedback',
      'CF1',
      '{"id":"CF1","authorUsername":"author1","curriculumUnitId":"U9","body":"hacked","status":"resolved"}'::jsonb
    )
  ) is not null
  and t.doc('curriculum_feedback', 'CF1') ->> 'authorUsername' = 'keeper'
  and t.doc('curriculum_feedback', 'CF1') ->> 'curriculumUnitId' = 'U1'
  and t.doc('curriculum_feedback', 'CF1') ->> 'body' = 'The unit is too fast'
  and t.doc('curriculum_feedback', 'CF1') ->> 'status' = 'open'
);

select t.check(
  'author can revise a note but not move or resolve it',
  (
    select t.upsert(
      t.teacher('author1'),
      'curriculum_feedback',
      'CF2',
      '{"id":"CF2","authorUsername":"author1","curriculumUnitId":"U9","body":"Slower please","status":"resolved"}'::jsonb
    )
  ) = 'ok'
  and t.doc('curriculum_feedback', 'CF2') ->> 'body' = 'Slower please'
  and t.doc('curriculum_feedback', 'CF2') ->> 'curriculumUnitId' = 'U1'
  and t.doc('curriculum_feedback', 'CF2') ->> 'authorUsername' = 'author1'
  and t.doc('curriculum_feedback', 'CF2') ->> 'status' = 'open'
);

select t.check(
  'a new note stays open and is stamped to the caller',
  (
    select t.upsert(
      t.teacher('dh1', '{"staffRoles":["department_head"]}'::jsonb),
      'curriculum_feedback',
      'CF-NEW',
      '{"id":"CF-NEW","authorUsername":"keeper","curriculumUnitId":"U3","body":"Note","status":"resolved"}'::jsonb
    )
  ) = 'ok'
  and t.doc('curriculum_feedback', 'CF-NEW') ->> 'authorUsername' = 'dh1'
  and t.doc('curriculum_feedback', 'CF-NEW') ->> 'status' = 'open'
  and t.doc('curriculum_feedback', 'CF-NEW') ->> 'curriculumUnitId' = 'U3'
);

select t.check(
  'academic lead resolves a note without rewriting it',
  (
    select t.upsert(
      t.teacher('dh1', '{"staffRoles":["department_head"],"permissions":["manage_subjects"]}'::jsonb),
      'curriculum_feedback',
      'CF1',
      '{"id":"CF1","authorUsername":"dh1","curriculumUnitId":"U9","body":"replaced","status":"acknowledged"}'::jsonb
    )
  ) = 'ok'
  and t.doc('curriculum_feedback', 'CF1') ->> 'status' = 'acknowledged'
  and t.doc('curriculum_feedback', 'CF1') ->> 'authorUsername' = 'keeper'
  and t.doc('curriculum_feedback', 'CF1') ->> 'curriculumUnitId' = 'U1'
  and t.doc('curriculum_feedback', 'CF1') ->> 'body' = 'The unit is too fast'
);

do $$
declare
  failed int;
begin
  select count(*) into failed from t.results where not passed;
  if failed > 0 then
    raise exception 'discipline and feedback retarget lock failed: %',
      (select string_agg(name || coalesce(' (' || detail || ')', ''), '; ')
       from t.results where not passed);
  end if;
  raise notice 'discipline and feedback retarget lock: %/% passed',
    (select count(*) from t.results where passed),
    (select count(*) from t.results);
end $$;
