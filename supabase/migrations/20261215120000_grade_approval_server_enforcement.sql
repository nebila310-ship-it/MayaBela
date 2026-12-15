-- HIBIR: Broken Access Control – grade approval and publication workflow
-- bypass. The app only lets Section Director / principal / admin approve and
-- publish. A class teacher JWT could still upsert grade_reports with
-- status=approved, publishedToParents=true, and reportCardPublished=true
-- because RLS only checked school + class. Same shape as the fee-payment
-- trigger: the write is accepted, workflow fields are not.

create or replace function public.app_doc_can_approve_or_publish_grades()
returns boolean
language sql
stable
as $$
  -- Match the app: school owner, Full Access, catalog roles that carry
  -- approve_grades, or a JWT that already lists that permission (custom
  -- roles). Do not require the permissions array alone — a principal JWT
  -- can still approve from staffRoles while claims catch up.
  select public.jwt_role() = 'admin'
      or coalesce(public.jwt_staff_roles() ? 'full_access', false)
      or coalesce(public.jwt_staff_roles() ? 'principal', false)
      or coalesce(public.jwt_staff_roles() ? 'vice_president', false)
      or coalesce(public.jwt_staff_roles() ? 'vice_principal', false)
      or coalesce(public.jwt_staff_roles() ? 'section_director', false)
      or coalesce(public.jwt_staff_roles() ? 'academic_admin', false)
      or coalesce(public.jwt_staff_roles() ? 'department_head', false)
      or coalesce(public.jwt_staff_roles() ? 'general_manager', false)
      or coalesce(public.jwt_staff_roles() ? 'deputy_general_manager', false)
      or public.jwt_has_permission('approve_grades');
$$;

grant execute on function public.app_doc_can_approve_or_publish_grades()
  to authenticated, service_role;

create or replace function public.app_doc_lock_grade_workflow_fields(
  p_new jsonb,
  p_old jsonb
) returns jsonb
language plpgsql
stable
as $$
declare
  result jsonb := coalesce(p_new, '{}'::jsonb);
  new_subjects jsonb := coalesce(p_new -> 'subjects', '[]'::jsonb);
  old_subjects jsonb := coalesce(p_old -> 'subjects', '[]'::jsonb);
  rebuilt jsonb := '[]'::jsonb;
  item jsonb;
  prev jsonb;
  new_status text;
  old_status text;
  locked boolean;
begin
  if p_old is null then
    result := (result - 'reportCardPublishedAt')
      || jsonb_build_object('reportCardPublished', false);
  else
    result := result
      || jsonb_build_object(
           'reportCardPublished',
           coalesce((p_old ->> 'reportCardPublished')::boolean, false)
         );
    if p_old ? 'reportCardPublishedAt'
       and coalesce((p_old ->> 'reportCardPublished')::boolean, false) then
      result := jsonb_set(
        result,
        '{reportCardPublishedAt}',
        p_old -> 'reportCardPublishedAt',
        true
      );
    else
      result := result - 'reportCardPublishedAt';
    end if;
  end if;

  if jsonb_typeof(new_subjects) is distinct from 'array' then
    return result;
  end if;

  for item in select value from jsonb_array_elements(new_subjects)
  loop
    prev := (
      select v.value
      from jsonb_array_elements(old_subjects) as v(value)
      where lower(trim(coalesce(v.value ->> 'subject', '')))
          = lower(trim(coalesce(item ->> 'subject', '')))
      limit 1
    );
    new_status := lower(trim(coalesce(item ->> 'status', '')));
    old_status := lower(trim(coalesce(prev ->> 'status', '')));
    locked := old_status in ('approved', 'rejected')
           or new_status in ('approved', 'rejected', 'changesrequested');

    if prev is null then
      if new_status in ('approved', 'rejected', 'changesrequested') then
        item := (item - 'publishedAt') || jsonb_build_object(
          'status', 'pendingApproval',
          'publishedToParents', false
        );
      else
        item := (item - 'publishedAt')
          || jsonb_build_object('publishedToParents', false);
      end if;
    elsif locked then
      item := item || jsonb_build_object(
        'status', coalesce(prev -> 'status', to_jsonb(item ->> 'status')),
        'publishedToParents', coalesce(prev -> 'publishedToParents', 'false'::jsonb)
      );
      if prev ? 'publishedAt' then
        item := jsonb_set(item, '{publishedAt}', prev -> 'publishedAt', true);
      else
        item := item - 'publishedAt';
      end if;
      if prev ? 'lastReviewedBy' then
        item := jsonb_set(item, '{lastReviewedBy}', prev -> 'lastReviewedBy', true);
      end if;
      if prev ? 'lastReviewedAt' then
        item := jsonb_set(item, '{lastReviewedAt}', prev -> 'lastReviewedAt', true);
      end if;
      if prev ? 'reviewComment' then
        item := jsonb_set(item, '{reviewComment}', prev -> 'reviewComment', true);
      end if;
      if prev ? 'approvalLevelIndex' then
        item := jsonb_set(
          item, '{approvalLevelIndex}', prev -> 'approvalLevelIndex', true
        );
      end if;
    else
      item := (item - 'publishedAt')
        || jsonb_build_object('publishedToParents', false);
    end if;

    rebuilt := rebuilt || jsonb_build_array(item);
  end loop;

  result := jsonb_set(result, '{subjects}', rebuilt, true);
  return result;
end;
$$;

grant execute on function public.app_doc_lock_grade_workflow_fields(jsonb, jsonb)
  to authenticated, service_role;

create or replace function public.app_documents_grade_approval_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  jwt_kind text := coalesce(auth.jwt() ->> 'role', '');
begin
  if new.collection is distinct from 'grade_reports' then
    return new;
  end if;
  -- Service-role / edge writes keep working. Authenticated JWTs cannot
  -- stamp approval or parent publication without approve_grades.
  if jwt_kind <> 'authenticated' then
    return new;
  end if;
  if public.app_doc_can_approve_or_publish_grades() then
    return new;
  end if;
  if tg_op = 'INSERT' then
    new.data := public.app_doc_lock_grade_workflow_fields(new.data, null);
  else
    new.data := public.app_doc_lock_grade_workflow_fields(new.data, old.data);
  end if;
  return new;
end;
$$;

drop trigger if exists app_documents_zzz_grade_approval on public.app_documents;
create trigger app_documents_zzz_grade_approval
  before insert or update on public.app_documents
  for each row
  execute function public.app_documents_grade_approval_guard();
