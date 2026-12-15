-- HIBIR: guardian-link forgery on parent_link_requests.
--
-- A parent JWT may insert and update their own link rows. The write guard
-- already keeps a new request pending and preserves status on update, but it
-- left studentId writable. Login copies every approved link's studentId into
-- linkedStudentIds, so changing the student on an approved row granted that
-- student's records. This trigger freezes who the request is about. A parent
-- still cannot approve it. Staff can record a decision without moving it.

create or replace function public.app_documents_parent_link_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  jwt_kind text := coalesce(auth.jwt() ->> 'role', '');
  result jsonb;
  field text;
  student_id text;
  stu jsonb;
  identity_fields text[] := array['studentId', 'parentUsername', 'schoolId'];
  parent_fields text[] := array['className', 'status', 'reviewedBy', 'reviewedAt'];
begin
  if new.collection is distinct from 'parent_link_requests' then
    return new;
  end if;
  if jwt_kind <> 'authenticated' then
    return new;
  end if;
  -- INSERT ... ON CONFLICT DO UPDATE fires this trigger twice. Leave an
  -- existing row untouched on the INSERT pass so the UPDATE pass still
  -- compares the caller's payload with the stored row.
  if tg_op = 'INSERT' and exists (
    select 1
    from public.app_documents d
    where d.collection = new.collection
      and d.school_id = new.school_id
      and d.doc_id = new.doc_id
  ) then
    return new;
  end if;

  result := coalesce(new.data, '{}'::jsonb);

  if tg_op = 'INSERT' then
    if public.jwt_role() = 'parent' then
      if lower(trim(coalesce(result ->> 'parentUsername', '')))
         is distinct from lower(trim(coalesce(public.jwt_username(), '')))
      then
        perform public.app_doc_deny();
      end if;
      student_id := upper(trim(coalesce(result ->> 'studentId', '')));
      if student_id = '' then
        perform public.app_doc_deny();
      end if;
      select s.data into stu
      from public.app_documents s
      where s.collection = 'student_registry'
        and upper(s.school_id) = upper(new.school_id)
        and (
          upper(s.doc_id) = student_id
          or upper(trim(coalesce(s.data ->> 'studentId', ''))) = student_id
        )
        and coalesce(s.data ->> 'isActive', 'true') not in ('false', 'f', '0')
      limit 1;
      if stu is null then
        perform public.app_doc_deny();
      end if;
      result := jsonb_set(result, '{studentId}', to_jsonb(student_id), true);
      result := jsonb_set(
        result,
        '{schoolId}',
        to_jsonb(upper(trim(new.school_id))),
        true
      );
      if nullif(trim(coalesce(stu ->> 'className', '')), '') is not null then
        result := jsonb_set(
          result,
          '{className}',
          to_jsonb(trim(stu ->> 'className')),
          true
        );
      end if;
      result := jsonb_set(result, '{status}', '"pending"'::jsonb, true);
      result := result - 'reviewedBy' - 'reviewedAt';
    end if;
    new.data := result;
    return new;
  end if;

  foreach field in array identity_fields loop
    if old.data ? field then
      result := jsonb_set(result, array[field], old.data -> field, true);
    else
      result := result - field;
    end if;
  end loop;

  if public.jwt_role() = 'parent' then
    foreach field in array parent_fields loop
      if old.data ? field then
        result := jsonb_set(result, array[field], old.data -> field, true);
      else
        result := result - field;
      end if;
    end loop;
  end if;

  new.data := result;
  return new;
end;
$$;

drop trigger if exists app_documents_zzz_parent_link_lock on public.app_documents;
create trigger app_documents_zzz_parent_link_lock
  before insert or update on public.app_documents
  for each row
  execute function public.app_documents_parent_link_guard();
