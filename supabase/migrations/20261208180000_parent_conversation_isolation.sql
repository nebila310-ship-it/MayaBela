-- Parent portal must not download another parent's direct messages.
-- linkedStudentIds overlap was enough to leak every homeroom thread about
-- a child to both adults (and class-mates when IDs were broad). Doc-id
-- substring match leaked when one login key appeared inside another id.

create or replace function public.app_login_key_digits(raw text)
returns text
language sql
immutable
as $$
  select case
    when d = '' then ''
    when length(d) = 9 and left(d, 1) in ('9', '7') then d
    when length(d) = 10 and left(d, 1) = '0' then substring(d from 2)
    else d
  end
  from (
    select regexp_replace(
      case
        when regexp_replace(coalesce(raw, ''), '\D', '', 'g') like '251%'
          then substring(regexp_replace(coalesce(raw, ''), '\D', '', 'g') from 4)
        else regexp_replace(coalesce(raw, ''), '\D', '', 'g')
      end,
      '^0+',
      ''
    ) as d
  ) s;
$$;

create or replace function public.app_login_keys_match(left_key text, right_key text)
returns boolean
language sql
immutable
as $$
  select
    lower(trim(coalesce(left_key, ''))) <> ''
    and lower(trim(coalesce(right_key, ''))) <> ''
    and (
      lower(trim(left_key)) = lower(trim(right_key))
      or (
        public.app_login_key_digits(left_key) <> ''
        and length(public.app_login_key_digits(left_key)) >= 9
        and public.app_login_key_digits(left_key)
          = public.app_login_key_digits(right_key)
      )
    );
$$;

create or replace function public.app_doc_parent_conversation_visible(
  p_doc_id text,
  p_data jsonb
) returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  uname text := lower(trim(coalesce(public.jwt_username(), '')));
  linked text[] := public.jwt_linked_student_ids();
  keys jsonb;
  is_group boolean := coalesce((p_data ->> 'isGroup')::boolean, false);
  named_parents integer := 0;
  named_usernames integer := 0;
begin
  if uname = '' then
    return false;
  end if;

  if coalesce((p_data ->> 'isBroadcast')::boolean, false) then
    keys := coalesce(p_data -> 'broadcastAudienceKeys', '[]'::jsonb);
    if jsonb_typeof(keys) <> 'array' then
      return false;
    end if;
    return exists (
      select 1
      from jsonb_array_elements_text(keys) as t(x)
      where lower(trim(x)) in ('parent', 'parents', 'all')
         or public.app_login_keys_match(x, uname)
    );
  end if;

  if exists (
    select 1
    from jsonb_array_elements_text(
      coalesce(p_data -> 'parentParticipantUsernames', '[]'::jsonb)
    ) as t(x)
    where public.app_login_keys_match(x, uname)
  ) then
    return true;
  end if;

  if exists (
    select 1
    from jsonb_array_elements(coalesce(p_data -> 'messages', '[]'::jsonb)) as m(value)
    where lower(trim(coalesce(m.value ->> 'senderRole', ''))) = 'parent'
      and public.app_login_keys_match(m.value ->> 'senderUsername', uname)
  ) then
    return true;
  end if;

  -- Legacy thread ids: direct-TEACHER:TCH-1-user-0911... — whole-token match
  -- only. Substring would leak when one login key is a prefix of another.
  if exists (
    select 1
    from regexp_split_to_table(lower(coalesce(p_doc_id, '')), '[-_/:]+') as tok
    where length(tok) >= 6
      and (
        tok = uname
        or public.app_login_keys_match(tok, uname)
      )
  ) then
    return true;
  end if;

  if is_group then
    named_usernames := coalesce(jsonb_array_length(p_data -> 'parentParticipantUsernames'), 0);
    named_parents := coalesce(jsonb_array_length(p_data -> 'groupParentNames'), 0);
    if named_usernames > 0 then
      return false;
    end if;
    if named_parents > 0 then
      return false;
    end if;
    if cardinality(linked) = 0 then
      return false;
    end if;
    return exists (
      select 1
      from jsonb_array_elements_text(
        coalesce(p_data -> 'linkedStudentIds', '[]'::jsonb)
      ) as t(x)
      where upper(trim(x)) = any (linked)
    );
  end if;

  return false;
end;
$$;

grant execute on function public.app_login_key_digits(text) to authenticated, service_role;
grant execute on function public.app_login_keys_match(text, text) to authenticated, service_role;
grant execute on function public.app_doc_parent_conversation_visible(text, jsonb) to authenticated, service_role;
