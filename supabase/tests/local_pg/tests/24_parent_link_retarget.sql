-- A parent must not move an approved guardian link onto another student
-- or approve their own request. Staff can still record the decision, and
-- that decision stays on the student who was requested.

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

insert into public.app_documents (collection, doc_id, school_id, data, updated_at)
values
  (
    'student_registry', 'STU-PL1', 'SCH1',
    '{"studentId":"STU-PL1","schoolId":"SCH1","className":"Grade 5A","isActive":true,"dateOfBirth":"2014-01-02"}'::jsonb,
    now()
  ),
  (
    'student_registry', 'STU-PL2', 'SCH1',
    '{"studentId":"STU-PL2","schoolId":"SCH1","className":"Grade 6B","isActive":true,"dateOfBirth":"2013-05-05"}'::jsonb,
    now()
  ),
  (
    'parent_link_requests', 'PL-LOCK1', 'SCH1',
    '{"id":"PL-LOCK1","parentUsername":"par1","parentFullName":"Parent One","studentId":"STU-PL1","schoolId":"SCH1","status":"approved","reviewedBy":"clerk","className":"Grade 5A"}'::jsonb,
    now()
  );

select t.check(
  'parent cannot move an approved link onto another student',
  (
    select t.upsert(
      t.claims('parent', 'par1'),
      'parent_link_requests',
      'PL-LOCK1',
      '{"id":"PL-LOCK1","parentUsername":"par1","studentId":"STU-PL2","schoolId":"SCH1","status":"approved","reviewedBy":"par1","className":"Grade 6B"}'::jsonb
    )
  ) = 'ok'
  and t.doc('parent_link_requests', 'PL-LOCK1') ->> 'studentId' = 'STU-PL1'
  and t.doc('parent_link_requests', 'PL-LOCK1') ->> 'status' = 'approved'
  and t.doc('parent_link_requests', 'PL-LOCK1') ->> 'reviewedBy' = 'clerk'
  and t.doc('parent_link_requests', 'PL-LOCK1') ->> 'className' = 'Grade 5A'
  and t.doc('parent_link_requests', 'PL-LOCK1') ->> 'parentUsername' = 'par1'
);

select t.check(
  'parent cannot approve a new link or name a student who is not enrolled',
  (
    select t.upsert(
      t.claims('parent', 'par1'),
      'parent_link_requests',
      'PL-GHOST',
      '{"id":"PL-GHOST","parentUsername":"par1","studentId":"STU9","schoolId":"SCH1","status":"approved","reviewedBy":"par1"}'::jsonb
    )
  ) like 'denied:%'
  and t.doc('parent_link_requests', 'PL-GHOST') is null
);

select t.check(
  'a new parent request stays pending on the enrolled student',
  (
    select t.upsert(
      t.claims('parent', 'par1'),
      'parent_link_requests',
      'PL2',
      '{"id":"PL2","parentUsername":"par1","studentId":"stu-pl2","schoolId":"OTHER","status":"approved","reviewedBy":"par1","className":"Wrong"}'::jsonb
    )
  ) = 'ok'
  and t.doc('parent_link_requests', 'PL2') ->> 'studentId' = 'STU-PL2'
  and t.doc('parent_link_requests', 'PL2') ->> 'status' = 'pending'
  and t.doc('parent_link_requests', 'PL2') ->> 'schoolId' = 'SCH1'
  and t.doc('parent_link_requests', 'PL2') ->> 'className' = 'Grade 6B'
  and not (t.doc('parent_link_requests', 'PL2') ? 'reviewedBy')
);

select t.check(
  'parent cannot later approve or retarget that request',
  (
    select t.upsert(
      t.claims('parent', 'par1'),
      'parent_link_requests',
      'PL2',
      '{"id":"PL2","parentUsername":"par1","studentId":"STU-PL1","schoolId":"SCH1","status":"approved","reviewedBy":"par1","className":"Grade 5A"}'::jsonb
    )
  ) = 'ok'
  and t.doc('parent_link_requests', 'PL2') ->> 'studentId' = 'STU-PL2'
  and t.doc('parent_link_requests', 'PL2') ->> 'status' = 'pending'
  and t.doc('parent_link_requests', 'PL2') ->> 'className' = 'Grade 6B'
  and not (t.doc('parent_link_requests', 'PL2') ? 'reviewedBy')
);

select t.check(
  'staff can reject a request without moving it to another student',
  (
    select t.upsert(
      t.claims('admin', 'owner'),
      'parent_link_requests',
      'PL-LOCK1',
      '{"id":"PL-LOCK1","parentUsername":"par2","studentId":"STU-PL2","schoolId":"SCH9","status":"rejected","reviewedBy":"owner","className":"Grade 6B"}'::jsonb
    )
  ) = 'ok'
  and t.doc('parent_link_requests', 'PL-LOCK1') ->> 'status' = 'rejected'
  and t.doc('parent_link_requests', 'PL-LOCK1') ->> 'reviewedBy' = 'owner'
  and t.doc('parent_link_requests', 'PL-LOCK1') ->> 'studentId' = 'STU-PL1'
  and t.doc('parent_link_requests', 'PL-LOCK1') ->> 'parentUsername' = 'par1'
  and t.doc('parent_link_requests', 'PL-LOCK1') ->> 'schoolId' = 'SCH1'
);

do $$
declare
  failed int;
begin
  select count(*) into failed from t.results where not passed;
  if failed > 0 then
    raise exception 'parent link retarget lock failed: %',
      (select string_agg(name || coalesce(' (' || detail || ')', ''), '; ')
       from t.results where not passed);
  end if;
  raise notice 'parent link retarget lock: %/% passed',
    (select count(*) from t.results where passed),
    (select count(*) from t.results);
end $$;
