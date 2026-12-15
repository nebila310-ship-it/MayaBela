-- HIBIR: Broken Access Control – unauthorized modification and retargeting
-- of disciplinary cases and curriculum feedback.
--
-- school-upsert-registry writes with the service role, so this trigger does
-- not see that path (the registry guard does). A teacher JWT could also
-- upsert these collections through PostgREST. The payload's student, reporter,
-- author, and curriculum unit were trusted, so a caller could move a case
-- onto another student or claim someone else's curriculum note.

create or replace function public.app_doc_is_discipline_desk()
returns boolean
language sql
stable
as $$
  select public.jwt_role() = 'admin'
      or public.app_doc_holds_staff_role('full_access')
      or public.app_doc_holds_staff_role('student_affairs')
      or public.jwt_has_permission('manage_students');
$$;

create or replace function public.app_doc_is_curriculum_lead()
returns boolean
language sql
stable
as $$
  select public.jwt_role() = 'admin'
      or public.app_doc_holds_staff_role('full_access')
      or public.app_doc_holds_staff_role('department_head')
      or public.app_doc_holds_staff_role('vice_president')
      or public.app_doc_holds_staff_role('section_director')
      or public.jwt_has_permission('manage_classes')
      or public.jwt_has_permission('manage_subjects')
      or public.jwt_has_permission('assign_teachers')
      or public.jwt_has_permission('manage_timetables');
$$;

create or replace function public.app_doc_lock_discipline_case(
  p_new jsonb,
  p_old jsonb
) returns jsonb
language plpgsql
stable
as $$
declare
  result jsonb := coalesce(p_new, '{}'::jsonb);
  desk boolean := public.app_doc_is_discipline_desk();
  escalated boolean := false;
  field text;
begin
  if p_old is not null then
    escalated := public.app_doc_holds_staff_role(p_old ->> 'escalatedTo');
    if not desk and not escalated then
      return p_old;
    end if;
    foreach field in array array[
      'studentId', 'studentName', 'className', 'reporterId', 'reporterName',
      'reporterRole', 'kind', 'title', 'description', 'conductCode',
      'createdAt', 'schoolId'
    ]
    loop
      if p_old ? field then
        result := jsonb_set(result, array[field], p_old -> field, true);
      else
        result := result - field;
      end if;
    end loop;
    return result;
  end if;

  if lower(trim(coalesce(result ->> 'reporterId', '')))
     is distinct from lower(trim(coalesce(public.jwt_username(), ''))) then
    result := result || jsonb_build_object(
      'reporterId', coalesce(public.jwt_username(), '')
    );
  end if;
  if desk then
    return result;
  end if;
  return (result - 'calendarEventId')
    || jsonb_build_object(
         'status', 'submitted',
         'outcome', 'none',
         'outcomeNotes', '',
         'parentInvited', false,
         'escalatedTo', '',
         'handledByName', ''
       )
    || '{"hearingAt":null}'::jsonb;
end;
$$;

create or replace function public.app_doc_lock_curriculum_feedback(
  p_new jsonb,
  p_old jsonb
) returns jsonb
language plpgsql
stable
as $$
declare
  result jsonb := coalesce(p_new, '{}'::jsonb);
  uname text := lower(trim(coalesce(public.jwt_username(), '')));
  owns boolean;
  lead boolean;
  next_status text;
begin
  lead := public.app_doc_is_curriculum_lead();
  if p_old is null then
    if uname <> ''
       and lower(trim(coalesce(result ->> 'authorUsername', ''))) is distinct from uname then
      result := result || jsonb_build_object('authorUsername', public.jwt_username());
    end if;
    return result || jsonb_build_object('status', 'open');
  end if;

  owns := uname <> ''
      and lower(trim(coalesce(p_old ->> 'authorUsername', ''))) = uname;
  if not owns and not lead then
    return p_old;
  end if;

  result := p_old;
  if owns then
    if p_new ? 'body' then
      result := jsonb_set(result, '{body}', p_new -> 'body', true);
    end if;
    if p_new ? 'rating' then
      result := jsonb_set(result, '{rating}', p_new -> 'rating', true);
    end if;
    if p_new ? 'updatedAt' then
      result := jsonb_set(result, '{updatedAt}', p_new -> 'updatedAt', true);
    end if;
  end if;
  if lead then
    next_status := coalesce(p_new ->> 'status', '');
    if next_status in ('open', 'acknowledged', 'resolved') then
      result := result || jsonb_build_object('status', next_status);
    end if;
  end if;
  return result;
end;
$$;

create or replace function public.app_documents_discipline_feedback_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  jwt_kind text := coalesce(auth.jwt() ->> 'role', '');
begin
  if new.collection is distinct from 'discipline_cases'
     and new.collection is distinct from 'curriculum_feedback' then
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
  if new.collection = 'discipline_cases' then
    if tg_op = 'INSERT' then
      new.data := public.app_doc_lock_discipline_case(new.data, null);
    else
      new.data := public.app_doc_lock_discipline_case(new.data, old.data);
    end if;
  elsif tg_op = 'INSERT' then
    new.data := public.app_doc_lock_curriculum_feedback(new.data, null);
  else
    new.data := public.app_doc_lock_curriculum_feedback(new.data, old.data);
  end if;
  return new;
end;
$$;

drop trigger if exists app_documents_zzz_discipline_feedback on public.app_documents;
create trigger app_documents_zzz_discipline_feedback
  before insert or update on public.app_documents
  for each row
  execute function public.app_documents_discipline_feedback_guard();

grant execute on function public.app_doc_is_discipline_desk()
  to authenticated, service_role;
grant execute on function public.app_doc_is_curriculum_lead()
  to authenticated, service_role;
grant execute on function public.app_doc_lock_discipline_case(jsonb, jsonb)
  to authenticated, service_role;
grant execute on function public.app_doc_lock_curriculum_feedback(jsonb, jsonb)
  to authenticated, service_role;
