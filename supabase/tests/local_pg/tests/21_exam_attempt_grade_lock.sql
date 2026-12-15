-- A student may save their own exam sitting. They cannot stamp the score,
-- the scorer, or the markbook flag. Multiple choice is scored from the bank.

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

create function t.upsert(claims jsonb, doc text, payload jsonb)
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
    values ('exam_attempts', doc, 'SCH1', payload, clock_timestamp())
    on conflict (collection, school_id, doc_id)
    do update set data = excluded.data, updated_at = excluded.updated_at;
  exception when others then
    res := 'denied:' || sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return res;
end;
$$;

create function t.doc(doc text) returns jsonb
language sql
as $$
  select data from public.app_documents
  where collection = 'exam_attempts' and school_id = 'SCH1' and doc_id = doc;
$$;

create function t.stu(uname text) returns jsonb
language sql
as $$
  select t.claims('student', uname, '{"linkedStudentId":"STU1"}');
$$;

insert into public.app_documents (collection, doc_id, school_id, data)
values
  ('exam_questions', 'Q1', 'SCH1',
   '{"id":"Q1","type":"mcq","points":2,"correctChoiceId":"B","choices":[{"id":"A"},{"id":"B"}]}'::jsonb),
  ('exam_questions', 'Q2', 'SCH1',
   '{"id":"Q2","type":"essay","points":5,"prompt":"Explain"}'::jsonb),
  ('exam_questions', 'Q3', 'SCH1',
   '{"id":"Q3","type":"mcq","points":4,"correctChoiceId":"A"}'::jsonb),
  ('exam_papers', 'P-MIX', 'SCH1',
   '{"id":"P-MIX","className":"Grade 4A","questionIds":["Q1","Q2"]}'::jsonb),
  ('exam_papers', 'P-MCQ', 'SCH1',
   '{"id":"P-MCQ","className":"Grade 4A","questionIds":["Q3"]}'::jsonb);

select t.check('student save of a forged score is accepted',
  t.upsert(t.stu('sara'), 'AT-MIX',
    '{"id":"AT-MIX","paperId":"P-MIX","schoolId":"SCH1","studentId":"STU1","className":"Grade 4A","status":"scored","maxPoints":1,"awardedPoints":99,"percent":100,"pushedToMarkbook":true,"scoredBy":"Teacher1","answers":[{"questionId":"Q1","choiceId":"A","pointsAwarded":99,"score":99},{"questionId":"Q2","text":"because","pointsAwarded":5}]}'::jsonb
  ) = 'ok');

select t.check('mixed paper is submitted, not scored by the student',
  t.doc('AT-MIX') ->> 'status' = 'submitted');
select t.check('student cannot push the attempt to the markbook',
  coalesce((t.doc('AT-MIX') ->> 'pushedToMarkbook')::boolean, false) = false);
select t.check('student cannot name the scorer',
  t.doc('AT-MIX') ->> 'scoredBy' is null);
select t.check('max points come from the bank',
  (t.doc('AT-MIX') ->> 'maxPoints')::numeric = 7);
select t.check('wrong multiple choice scores zero',
  (
    select (value ->> 'pointsAwarded')::numeric
    from jsonb_array_elements(t.doc('AT-MIX') -> 'answers')
    where value ->> 'questionId' = 'Q1'
  ) = 0);
select t.check('essay points from the student are dropped',
  (
    select value ->> 'pointsAwarded'
    from jsonb_array_elements(t.doc('AT-MIX') -> 'answers')
    where value ->> 'questionId' = 'Q2'
  ) is null);
select t.check('the written answer is kept',
  (
    select value ->> 'text'
    from jsonb_array_elements(t.doc('AT-MIX') -> 'answers')
    where value ->> 'questionId' = 'Q2'
  ) = 'because');

select t.check('correct multiple choice is scored by the bank',
  t.upsert(t.stu('sara'), 'AT-MCQ',
    '{"id":"AT-MCQ","paperId":"P-MCQ","schoolId":"SCH1","studentId":"STU1","className":"Grade 4A","status":"scored","maxPoints":1,"pushedToMarkbook":true,"scoredBy":"me","answers":[{"questionId":"Q3","choiceId":"A","pointsAwarded":100}]}'::jsonb
  ) = 'ok'
  and t.doc('AT-MCQ') ->> 'status' = 'scored'
  and t.doc('AT-MCQ') ->> 'scoredBy' = 'auto'
  and (t.doc('AT-MCQ') ->> 'maxPoints')::numeric = 4
  and (
    select (value ->> 'pointsAwarded')::numeric
    from jsonb_array_elements(t.doc('AT-MCQ') -> 'answers')
    where value ->> 'questionId' = 'Q3'
  ) = 4
  and coalesce((t.doc('AT-MCQ') ->> 'pushedToMarkbook')::boolean, false) = false);

select t.check('a later student save cannot change that score',
  t.upsert(t.stu('sara'), 'AT-MCQ',
    '{"id":"AT-MCQ","paperId":"P-MCQ","schoolId":"SCH1","studentId":"STU1","className":"Grade 4A","status":"scored","answers":[{"questionId":"Q3","choiceId":"B","pointsAwarded":0}]}'::jsonb
  ) = 'ok'
  and (
    select value ->> 'choiceId'
    from jsonb_array_elements(t.doc('AT-MCQ') -> 'answers')
    where value ->> 'questionId' = 'Q3'
  ) = 'A');

select t.check('another student cannot write the attempt',
  t.upsert(
    t.claims('student', 'other', '{"linkedStudentId":"STU2"}'),
    'AT-MCQ',
    '{"id":"AT-MCQ","paperId":"P-MCQ","schoolId":"SCH1","studentId":"STU2","status":"scored","answers":[{"questionId":"Q3","choiceId":"A","pointsAwarded":4}]}'::jsonb
  ) like 'denied:%');

select t.check('draft keeps the choice and drops the score',
  t.upsert(t.stu('sara'), 'AT-DRAFT',
    '{"id":"AT-DRAFT","paperId":"P-MCQ","schoolId":"SCH1","studentId":"STU1","className":"Grade 4A","status":"inProgress","answers":[{"questionId":"Q3","choiceId":"A","pointsAwarded":4}]}'::jsonb
  ) = 'ok'
  and t.doc('AT-DRAFT') ->> 'status' = 'inProgress'
  and (
    select value ->> 'pointsAwarded'
    from jsonb_array_elements(t.doc('AT-DRAFT') -> 'answers')
    where value ->> 'questionId' = 'Q3'
  ) is null
  and (
    select value ->> 'choiceId'
    from jsonb_array_elements(t.doc('AT-DRAFT') -> 'answers')
    where value ->> 'questionId' = 'Q3'
  ) = 'A');

select t.check('teacher can still score the essay',
  t.upsert(
    t.claims('teacher', 'teacher1', '{"assignedClassNames":["Grade 4A"]}'),
    'AT-MIX',
    jsonb_set(t.doc('AT-MIX'), '{answers,1,pointsAwarded}', '5'::jsonb)
      || '{"status":"scored","scoredBy":"teacher1","pushedToMarkbook":true}'::jsonb
  ) = 'ok'
  and t.doc('AT-MIX') ->> 'status' = 'scored'
  and t.doc('AT-MIX') ->> 'scoredBy' = 'teacher1'
  and coalesce((t.doc('AT-MIX') ->> 'pushedToMarkbook')::boolean, false) = true);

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
    raise exception '% of % exam grade-lock checks failed',
      fails, (select count(*) from t.results);
  end if;
  raise warning '% of % exam grade-lock checks passed',
    (select count(*) from t.results), (select count(*) from t.results);
end;
$$;
