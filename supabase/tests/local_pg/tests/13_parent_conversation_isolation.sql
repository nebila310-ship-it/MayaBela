-- Parent portal must not download another parent's direct messages.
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

create function t.claims(uname text, extra jsonb default '{}')
returns jsonb
language sql
as $$
  select jsonb_build_object(
    'role', 'authenticated',
    'sub', gen_random_uuid(),
    'app_metadata',
    jsonb_build_object(
      'role', 'parent',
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

create function t.visible(claims jsonb, doc text, payload jsonb)
returns boolean
language plpgsql
as $$
declare
  ok boolean := false;
begin
  perform set_config('request.jwt.claims', claims::text, true);
  select public.app_doc_parent_conversation_visible(doc, payload) into ok;
  perform set_config('request.jwt.claims', '', true);
  return coalesce(ok, false);
end;
$$;

create function t.can_read(claims jsonb, doc text) returns boolean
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
    where collection = 'conversations' and school_id = 'SCH1' and doc_id = doc;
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
  ('conversations', 'direct-father-dm', 'SCH1',
    jsonb_build_object(
      'id', 'direct-father-dm',
      'isGroup', false,
      'isBroadcast', false,
      'parentParticipantUsernames', jsonb_build_array('0911111111'),
      'linkedStudentIds', jsonb_build_array('STU-A'),
      'messages', jsonb_build_array(
        jsonb_build_object(
          'text', 'Father private note',
          'senderRole', 'parent',
          'senderUsername', '0911111111'
        )
      )
    )),
  ('conversations', 'direct-mother-dm', 'SCH1',
    jsonb_build_object(
      'id', 'direct-mother-dm',
      'isGroup', false,
      'isBroadcast', false,
      'parentParticipantUsernames', jsonb_build_array('0911222222'),
      'linkedStudentIds', jsonb_build_array('STU-A'),
      'messages', jsonb_build_array(
        jsonb_build_object(
          'text', 'Mother private note',
          'senderRole', 'parent',
          'senderUsername', '0911222222'
        )
      )
    )),
  ('conversations', 'direct-other-class-dm', 'SCH1',
    jsonb_build_object(
      'id', 'direct-other-class-dm',
      'isGroup', false,
      'isBroadcast', false,
      'parentParticipantUsernames', jsonb_build_array('0911333333'),
      'linkedStudentIds', jsonb_build_array('STU-B'),
      'staffParticipantId', 'TEACHER:TCH-1'
    )),
  ('conversations', 'direct-TEACHER:TCH-1-user-0911111111', 'SCH1',
    jsonb_build_object(
      'id', 'direct-TEACHER:TCH-1-user-0911111111',
      'isGroup', false,
      'parentParticipantUsernames', '[]'::jsonb,
      'linkedStudentIds', jsonb_build_array('STU-A')
    )),
  ('conversations', 'direct-prefix-trap', 'SCH1',
    jsonb_build_object(
      'id', 'direct-user-09111111119',
      'isGroup', false,
      'parentParticipantUsernames', jsonb_build_array('09111111119')
    )),
  ('conversations', 'broadcast-empty', 'SCH1',
    jsonb_build_object(
      'id', 'broadcast-empty',
      'isBroadcast', true,
      'broadcastAudienceKeys', '[]'::jsonb
    )),
  ('conversations', 'broadcast-parents', 'SCH1',
    jsonb_build_object(
      'id', 'broadcast-parents',
      'isBroadcast', true,
      'broadcastAudienceKeys', jsonb_build_array('parents')
    )),
  ('conversations', 'group-named-other', 'SCH1',
    jsonb_build_object(
      'id', 'group-named-other',
      'isGroup', true,
      'groupParentNames', jsonb_build_array('Other Family'),
      'linkedStudentIds', jsonb_build_array('STU-A')
    )),
  ('conversations', 'group-class-unnamed', 'SCH1',
    jsonb_build_object(
      'id', 'group-class-unnamed',
      'isGroup', true,
      'groupParentNames', '[]'::jsonb,
      'parentParticipantUsernames', '[]'::jsonb,
      'linkedStudentIds', jsonb_build_array('STU-A', 'STU-B')
    ));

select t.check('father reads own DM',
  t.can_read(t.claims('0911111111', '{"linkedStudentIds":["STU-A"]}'), 'direct-father-dm'));
select t.check('father cannot read mother DM on the same child',
  not t.can_read(t.claims('0911111111', '{"linkedStudentIds":["STU-A"]}'), 'direct-mother-dm'));
select t.check('mother cannot read father DM on the same child',
  not t.can_read(t.claims('0911222222', '{"linkedStudentIds":["STU-A"]}'), 'direct-father-dm'));
select t.check('classmate parent cannot read homeroom DM',
  not t.can_read(t.claims('0911333333', '{"linkedStudentIds":["STU-B"]}'), 'direct-father-dm'));
select t.check('linkedStudentIds alone does not open a DM',
  not t.visible(
    t.claims('0911222222', '{"linkedStudentIds":["STU-A"]}'),
    'direct-no-names',
    '{"isGroup":false,"linkedStudentIds":["STU-A"]}'::jsonb));
select t.check('phone format still matches own username',
  t.visible(
    t.claims('+251911111111', '{"linkedStudentIds":["STU-A"]}'),
    'direct-father-dm',
    (select data from public.app_documents where doc_id = 'direct-father-dm')));
select t.check('legacy user-phone doc id is visible to that parent',
  t.can_read(t.claims('0911111111'), 'direct-TEACHER:TCH-1-user-0911111111'));
select t.check('doc id substring does not leak another login',
  not t.can_read(t.claims('0911111111'), 'direct-prefix-trap'));
select t.check('empty broadcast is not all-parents',
  not t.can_read(t.claims('0911111111'), 'broadcast-empty'));
select t.check('parents broadcast is visible',
  t.can_read(t.claims('0911111111'), 'broadcast-parents'));
select t.check('named group for another family is hidden',
  not t.can_read(t.claims('0911111111', '{"linkedStudentIds":["STU-A"]}'), 'group-named-other'));
select t.check('unnamed class group is visible to linked child',
  t.can_read(t.claims('0911111111', '{"linkedStudentIds":["STU-A"]}'), 'group-class-unnamed'));
select t.check('unnamed class group is hidden without a linked child',
  not t.can_read(t.claims('0911999999'), 'group-class-unnamed'));
select t.check('senderUsername still grants own thread',
  t.visible(
    t.claims('0911111111'),
    'legacy-sender-only',
    '{"isGroup":false,"messages":[{"senderRole":"parent","senderUsername":"0911111111"}]}'::jsonb));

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
    raise exception '% of % parent conversation isolation checks failed',
      fails, (select count(*) from t.results);
  end if;
  raise warning '% of % parent conversation isolation checks passed',
    (select count(*) from t.results), (select count(*) from t.results);
end;
$$;
