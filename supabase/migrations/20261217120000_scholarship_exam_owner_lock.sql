-- HIBIR: Student/Parent Can Self-Award Scholarships and Overwrite Other
-- Students’ Scholarship & Exam Records via school-upsert-registry.
--
-- The edge function writes with the service role, so JWT write-guard and
-- RLS do not run. The registry guard already refuses a rebind and strips
-- award/grade fields for student/parent callers. This trigger is the
-- database copy of the ownership rule: it runs for every writer, including
-- the service role. A later save cannot attach someone else's scholarship
-- or exam sitting to a different student. Staff can still award and score
-- because those saves keep the stored student id.

create or replace function public.app_doc_lock_owned_student_row(
  p_collection text,
  p_new jsonb,
  p_old jsonb
) returns jsonb
language plpgsql
stable
as $$
declare
  result jsonb := coalesce(p_new, '{}'::jsonb);
  old_sid text;
  new_sid text;
  jwt_kind text := coalesce(auth.jwt() ->> 'role', '');
  app_role text := public.jwt_role();
  status text;
begin
  if p_collection is distinct from 'scholarships'
     and p_collection is distinct from 'exam_attempts' then
    return result;
  end if;

  old_sid := upper(trim(coalesce(p_old ->> 'studentId', '')));
  new_sid := upper(trim(coalesce(result ->> 'studentId', '')));

  if p_old is not null and old_sid <> '' and old_sid is distinct from new_sid then
    return p_old;
  end if;

  if p_old is not null and old_sid <> '' then
    result := jsonb_set(result, '{studentId}', p_old -> 'studentId', true);
  end if;

  if p_collection is distinct from 'scholarships' then
    return result;
  end if;

  if jwt_kind is distinct from 'authenticated'
     or app_role not in ('student', 'parent') then
    return result;
  end if;

  if p_old is not null then
    if p_old ? 'status' then
      result := jsonb_set(result, '{status}', p_old -> 'status', true);
    end if;
    if p_old ? 'snapshotAverage' then
      result := jsonb_set(
        result, '{snapshotAverage}', p_old -> 'snapshotAverage', true
      );
    end if;
    if p_old ? 'minAverage' then
      result := jsonb_set(result, '{minAverage}', p_old -> 'minAverage', true);
    end if;
    if p_old ? 'createdBy' then
      result := jsonb_set(result, '{createdBy}', p_old -> 'createdBy', true);
    end if;
    return result;
  end if;

  status := lower(trim(coalesce(result ->> 'status', '')));
  if status is distinct from 'applied'
     and status is distinct from 'eligible'
     and status is distinct from 'draft' then
    result := result || jsonb_build_object('status', 'applied');
  end if;
  return result;
end;
$$;

create or replace function public.app_documents_owned_student_row_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.collection is distinct from 'scholarships'
     and new.collection is distinct from 'exam_attempts' then
    return new;
  end if;
  -- INSERT ... ON CONFLICT DO UPDATE fires this twice. Leave an existing
  -- row for the UPDATE pass so the stored student id is what we compare.
  if tg_op = 'INSERT' and exists (
    select 1
    from public.app_documents d
    where d.collection = new.collection
      and d.school_id = new.school_id
      and d.doc_id = new.doc_id
  ) then
    return new;
  end if;
  if tg_op = 'INSERT' then
    new.data := public.app_doc_lock_owned_student_row(
      new.collection, new.data, null
    );
  else
    new.data := public.app_doc_lock_owned_student_row(
      new.collection, new.data, old.data
    );
  end if;
  return new;
end;
$$;

drop trigger if exists app_documents_zzz_owned_student_row on public.app_documents;
create trigger app_documents_zzz_owned_student_row
  before insert or update on public.app_documents
  for each row
  execute function public.app_documents_owned_student_row_guard();

revoke all on function public.app_doc_lock_owned_student_row(text, jsonb, jsonb)
  from public, anon;
grant execute on function public.app_doc_lock_owned_student_row(text, jsonb, jsonb)
  to authenticated, service_role;
grant execute on function public.app_documents_owned_student_row_guard()
  to authenticated, service_role;
