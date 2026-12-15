-- A classroom teacher must not stamp exam approval or replace another
-- author's answer key. The catalog reviewer and approver may decide a
-- paper without rewriting it. The exam office may edit the bank.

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
values (
  'exam_questions', 'Q-OTHER', 'SCH1',
  '{"id":"Q-OTHER","className":"Grade 5A","prompt":"Capital","correctChoiceId":"B","createdBy":"keeper"}'::jsonb
);

select t.check(
  'teacher cannot self-approve or publish a new paper',
  (
    select t.upsert(
      t.teacher('author1'),
      'exam_papers',
      'P1',
      '{"id":"P1","className":"Grade 5A","title":"Midterm","questionIds":["Q-OTHER"],"reviewStatus":"approved","status":"published","reviews":[{"decision":"approved","reviewerUsername":"author1"}],"createdBy":"someone"}'::jsonb
    )
  ) = 'ok'
  and t.doc('exam_papers', 'P1') ->> 'reviewStatus' = 'none'
  and t.doc('exam_papers', 'P1') ->> 'status' = 'draft'
  and jsonb_array_length(t.doc('exam_papers', 'P1') -> 'reviews') = 0
  and t.doc('exam_papers', 'P1') ->> 'createdBy' = 'author1'
);

select t.check(
  'author can submit their paper for review',
  (
    select t.upsert(
      t.teacher('author1'),
      'exam_papers',
      'P1',
      '{"id":"P1","className":"Grade 5A","title":"Midterm","questionIds":["Q-OTHER"],"reviewStatus":"pending","status":"draft","createdBy":"author1"}'::jsonb
    )
  ) = 'ok'
  and t.doc('exam_papers', 'P1') ->> 'reviewStatus' = 'pending'
);

select t.check(
  'teacher cannot replace another author answer key',
  (
    select t.upsert(
      t.teacher('author1'),
      'exam_questions',
      'Q-OTHER',
      '{"id":"Q-OTHER","className":"Grade 5A","correctChoiceId":"A","createdBy":"author1"}'::jsonb
    )
  ) = 'ok'
  and t.doc('exam_questions', 'Q-OTHER') ->> 'correctChoiceId' = 'B'
  and t.doc('exam_questions', 'Q-OTHER') ->> 'createdBy' = 'keeper'
);

select t.check(
  'author can update their own answer key',
  (
    select t.upsert(
      t.teacher('author1'),
      'exam_questions',
      'Q-OWN',
      '{"id":"Q-OWN","className":"Grade 5A","correctChoiceId":"C","createdBy":"other"}'::jsonb
    )
  ) = 'ok'
  and t.doc('exam_questions', 'Q-OWN') ->> 'correctChoiceId' = 'C'
  and t.doc('exam_questions', 'Q-OWN') ->> 'createdBy' = 'author1'
  and (
    select t.upsert(
      t.teacher('author1'),
      'exam_questions',
      'Q-OWN',
      '{"id":"Q-OWN","className":"Grade 5A","correctChoiceId":"D","createdBy":"author1"}'::jsonb
    )
  ) = 'ok'
  and t.doc('exam_questions', 'Q-OWN') ->> 'correctChoiceId' = 'D'
);

select t.check(
  'department head reviews a pending paper without rewriting it',
  (
    select t.upsert(
      t.teacher('dh1', '{"staffRoles":["department_head"]}'::jsonb),
      'exam_papers',
      'P1',
      '{"id":"P1","className":"Grade 5A","title":"Replaced","questionIds":["Q-OWN"],"reviewStatus":"reviewed","status":"published","reviews":[{"decision":"reviewed","reviewerUsername":"dh1"}],"createdBy":"dh1"}'::jsonb
    )
  ) = 'ok'
  and t.doc('exam_papers', 'P1') ->> 'reviewStatus' = 'reviewed'
  and t.doc('exam_papers', 'P1') ->> 'title' = 'Midterm'
  and t.doc('exam_papers', 'P1') -> 'questionIds' ->> 0 = 'Q-OTHER'
  and t.doc('exam_papers', 'P1') ->> 'status' = 'draft'
  and jsonb_array_length(t.doc('exam_papers', 'P1') -> 'reviews') = 1
);

select t.check(
  'department head cannot approve or change another key',
  (
    select t.upsert(
      t.teacher('dh1', '{"staffRoles":["department_head"],"permissions":["approve_grades"]}'::jsonb),
      'exam_papers',
      'P1',
      '{"id":"P1","className":"Grade 5A","title":"Midterm","reviewStatus":"approved","status":"published","createdBy":"author1"}'::jsonb
    )
  ) = 'ok'
  and t.doc('exam_papers', 'P1') ->> 'reviewStatus' = 'reviewed'
  and (
    select t.upsert(
      t.teacher('dh1', '{"staffRoles":["department_head"]}'::jsonb),
      'exam_questions',
      'Q-OTHER',
      '{"id":"Q-OTHER","className":"Grade 5A","correctChoiceId":"A","createdBy":"dh1"}'::jsonb
    )
  ) = 'ok'
  and t.doc('exam_questions', 'Q-OTHER') ->> 'correctChoiceId' = 'B'
);

insert into public.app_documents (collection, doc_id, school_id, data)
values (
  'school_role_catalogs', 'SCH1', 'SCH1',
  '{"examPaperReviewerRoleKey":"department_head","examPaperApproverRoleKey":"student_affairs"}'::jsonb
);

update public.app_documents
set data = jsonb_set(data, '{reviewStatus}', '"pending"')
where collection = 'exam_papers' and doc_id = 'P1' and school_id = 'SCH1';

select t.check(
  'custom approver cannot skip review',
  (
    select t.upsert(
      t.teacher('sa1', '{"staffRoles":["student_affairs"]}'::jsonb),
      'exam_papers',
      'P1',
      '{"id":"P1","className":"Grade 5A","title":"Stolen","questionIds":["Q-OWN"],"reviewStatus":"approved","reviews":[{"decision":"reviewed","reviewerUsername":"dh1"},{"decision":"approved","reviewerUsername":"sa1"}]}'::jsonb
    )
  ) = 'ok'
  and t.doc('exam_papers', 'P1') ->> 'reviewStatus' = 'pending'
  and t.doc('exam_papers', 'P1') ->> 'title' = 'Midterm'
);

-- Put the paper in the reviewed state the approver is allowed to sign.
update public.app_documents
set data = data || '{"reviewStatus":"reviewed"}'::jsonb
where collection = 'exam_papers' and doc_id = 'P1' and school_id = 'SCH1';

select t.check(
  'custom approver signs a reviewed paper without replacing questions',
  (
    select t.upsert(
      t.teacher('sa1', '{"staffRoles":["student_affairs"]}'::jsonb),
      'exam_papers',
      'P1',
      '{"id":"P1","className":"Grade 5A","title":"Stolen","questionIds":["Q-OWN"],"reviewStatus":"approved","status":"published","reviews":[{"decision":"reviewed","reviewerUsername":"dh1"},{"decision":"approved","reviewerUsername":"sa1"}]}'::jsonb
    )
  ) = 'ok'
  and t.doc('exam_papers', 'P1') ->> 'reviewStatus' = 'approved'
  and t.doc('exam_papers', 'P1') -> 'questionIds' ->> 0 = 'Q-OTHER'
  and t.doc('exam_papers', 'P1') ->> 'status' = 'draft'
  and jsonb_array_length(t.doc('exam_papers', 'P1') -> 'reviews') = 2
);

select t.check(
  'author keeps the approval and may publish it',
  (
    select t.upsert(
      t.teacher('author1'),
      'exam_papers',
      'P1',
      '{"id":"P1","className":"Grade 5A","title":"Midterm","questionIds":["Q-OTHER"],"reviewStatus":"none","status":"published","reviews":[],"createdBy":"author1"}'::jsonb
    )
  ) = 'ok'
  and t.doc('exam_papers', 'P1') ->> 'reviewStatus' = 'approved'
  and t.doc('exam_papers', 'P1') ->> 'status' = 'published'
  and jsonb_array_length(t.doc('exam_papers', 'P1') -> 'reviews') = 2
);

select t.check(
  'vice principal exam office can edit the bank',
  (
    select t.upsert(
      t.teacher('vp1', '{"staffRoles":["vice_principal"]}'::jsonb),
      'exam_questions',
      'Q-OTHER',
      '{"id":"Q-OTHER","className":"Grade 5A","correctChoiceId":"A","createdBy":"author1"}'::jsonb
    )
  ) = 'ok'
  and t.doc('exam_questions', 'Q-OTHER') ->> 'correctChoiceId' = 'A'
);

update public.app_documents
set data = '{"examPaperReviewerRoleKey":"department_head","examPaperApproverRoleKey":"department_head"}'::jsonb
where collection = 'school_role_catalogs' and school_id = 'SCH1';

update public.app_documents
set data = jsonb_set(data, '{reviewStatus}', '"pending"')
where collection = 'exam_papers' and doc_id = 'P1' and school_id = 'SCH1';

select t.check(
  'department head approves when they are also the approver',
  (
    select t.upsert(
      t.teacher('dh1', '{"staffRoles":["department_head"]}'::jsonb),
      'exam_papers',
      'P1',
      jsonb_build_object(
        'id', 'P1',
        'className', 'Grade 5A',
        'title', 'Midterm',
        'reviewStatus', 'approved',
        'reviews', (t.doc('exam_papers', 'P1') -> 'reviews')
          || '[{"decision":"approved","reviewerUsername":"dh1"}]'::jsonb
      )
    )
  ) = 'ok'
  and t.doc('exam_papers', 'P1') ->> 'reviewStatus' = 'approved'
);

do $$
declare
  failed int;
begin
  select count(*) into failed from t.results where not passed;
  if failed > 0 then
    raise exception 'exam approval bank lock failed: %',
      (select string_agg(name || coalesce(' (' || detail || ')', ''), '; ')
       from t.results where not passed);
  end if;
  raise notice 'exam approval bank lock: %/% passed',
    (select count(*) from t.results where passed),
    (select count(*) from t.results);
end $$;
