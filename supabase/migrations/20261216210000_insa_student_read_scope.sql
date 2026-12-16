-- Findings 4, 19, and 24. Additive only.
-- Does not replace app_doc_readable or app_documents_select_school.
-- A restrictive policy is AND-ed with the policies already on the school.

create or replace function public.app_doc_notification_viewer_student_ids()
returns text[]
language sql
stable
as $$
  select coalesce(
    (
      select array_agg(distinct upper(trim(x)))
      from unnest(
        public.jwt_linked_student_ids()
        || case
          when public.jwt_linked_student_id() is null then '{}'::text[]
          else array[public.jwt_linked_student_id()]
        end
      ) as t(x)
      where trim(coalesce(x, '')) <> ''
    ),
    '{}'::text[]
  );
$$;

create or replace function public.app_doc_notification_student_ids_match(
  p_target text,
  p_linked text[]
) returns boolean
language sql
immutable
as $$
  select exists (
    select 1
    from unnest(coalesce(p_linked, '{}'::text[])) as t(x)
    where upper(trim(x)) = upper(trim(coalesce(p_target, '')))
       or (
         nullif(regexp_replace(upper(trim(x)), '^STU-', ''), '') is not null
         and regexp_replace(upper(trim(x)), '^STU-', '')
           = regexp_replace(upper(trim(coalesce(p_target, ''))), '^STU-', '')
       )
  );
$$;

create or replace function public.app_doc_student_owns_grade_report(
  p_data jsonb
) returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  self_ids text[];
  uname text := public.jwt_username();
  doc_student text;
begin
  self_ids := public.app_doc_notification_viewer_student_ids();
  if coalesce(array_length(self_ids, 1), 0) = 0 then
    self_ids := array[upper(nullif(trim(coalesce(uname, '')), ''))];
  end if;
  self_ids := array(
    select x
    from unnest(self_ids) as t(x)
    where coalesce(x, '') <> ''
  );
  if coalesce(array_length(self_ids, 1), 0) = 0 then
    return false;
  end if;

  doc_student := upper(nullif(trim(coalesce(
    p_data ->> 'studentId',
    p_data ->> 'linkedStudentId',
    ''
  )), ''));
  if public.app_doc_notification_student_ids_match(doc_student, self_ids) then
    return true;
  end if;
  return exists (
    select 1
    from jsonb_array_elements_text(
      coalesce(p_data -> 'studentIds', '[]'::jsonb)
    ) as t(x)
    where public.app_doc_notification_student_ids_match(x, self_ids)
  );
end;
$$;

revoke all on function public.app_doc_student_owns_grade_report(jsonb)
  from public, anon;
grant execute on function public.app_doc_student_owns_grade_report(jsonb)
  to authenticated, service_role;

create or replace function public.app_doc_student_exam_readable(
  p_collection text,
  p_school_id text,
  p_data jsonb
) returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  self_ids text[];
  class_names text[] := public.jwt_linked_class_names();
  doc_class text;
begin
  if p_collection = 'exam_questions' then
    return false;
  end if;
  if p_collection is distinct from 'exam_papers' then
    return true;
  end if;
  if lower(trim(coalesce(p_data ->> 'status', ''))) is distinct from 'published' then
    return false;
  end if;
  doc_class := coalesce(p_data ->> 'className', '');
  if public.class_name_aliases(doc_class) && class_names then
    return true;
  end if;
  self_ids := public.app_doc_notification_viewer_student_ids();
  if coalesce(array_length(self_ids, 1), 0) = 0 then
    return false;
  end if;
  return public.app_doc_class_matches_linked(
    p_school_id,
    upper(nullif(trim(doc_class), '')),
    self_ids
  );
end;
$$;

revoke all on function public.app_doc_student_exam_readable(text, text, jsonb)
  from public, anon;
grant execute on function public.app_doc_student_exam_readable(text, text, jsonb)
  to authenticated, service_role;

drop policy if exists app_documents_insa_read_scope on public.app_documents;
create policy app_documents_insa_read_scope on public.app_documents
  as restrictive
  for select to authenticated
  using (
    (
      collection is distinct from 'grade_reports'
      or coalesce(public.jwt_role(), '') is distinct from 'student'
      or public.app_doc_student_owns_grade_report(data)
    )
    and (
      collection not in ('exam_questions', 'exam_papers')
      or coalesce(public.jwt_role(), '') is distinct from 'student'
      or public.app_doc_student_exam_readable(collection, school_id, data)
    )
    and (
      collection is distinct from 'discipline_cases'
      or coalesce(public.jwt_role(), '') is distinct from 'teacher'
      or public.jwt_can_read_all_school_data()
      or public.jwt_staff_roles() ? 'student_affairs'
      or public.jwt_staff_roles() ? 'principal'
      or public.jwt_staff_roles() ? 'vice_president'
      or public.jwt_staff_roles() ? 'full_access'
      or public.app_doc_teacher_class_readable(collection, doc_id, school_id, data)
    )
  );
