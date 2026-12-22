-- Compact "5A" and roster "Grade 5A" are the same class. JWT class claims
-- used exact upper() equality, so a homeroom teacher save was write_denied
-- and vanished after logout (local persist is cleared on sign-out).

create or replace function public.normalize_class_name(p text)
returns text
language sql
immutable
as $$
  select regexp_replace(
    regexp_replace(upper(trim(coalesce(p, ''))), '\s+', '', 'g'),
    '^GRADE',
    ''
  );
$$;

create or replace function public.class_names_equivalent(a text, b text)
returns boolean
language sql
immutable
as $$
  select public.normalize_class_name(a) <> ''
     and public.normalize_class_name(a) = public.normalize_class_name(b);
$$;

create or replace function public.app_doc_teacher_class_readable(
  p_collection text,
  p_doc_id text,
  p_school_id text,
  p_data jsonb
) returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  classes text[] := public.jwt_teacher_class_names();
  doc_student text;
  doc_class text;
begin
  if cardinality(classes) = 0 then
    return false;
  end if;

  doc_student := upper(nullif(trim(coalesce(
    p_data ->> 'studentId',
    p_data ->> 'linkedStudentId',
    ''
  )), ''));
  doc_class := nullif(trim(coalesce(p_data ->> 'className', '')), '');

  if doc_class is not null and exists (
    select 1 from unnest(classes) as c
    where public.class_names_equivalent(c, doc_class)
  ) then
    return true;
  end if;

  if exists (
    select 1
    from jsonb_array_elements_text(
      coalesce(p_data -> 'studentIds', '[]'::jsonb)
    ) as t(x)
    join public.app_documents s
      on s.collection = 'student_registry'
     and upper(s.school_id) = upper(p_school_id)
     and upper(s.doc_id) = upper(trim(x))
    where exists (
      select 1 from unnest(classes) as c
      where public.class_names_equivalent(c, s.data ->> 'className')
    )
  ) then
    return true;
  end if;

  if doc_student is not null then
    if exists (
      select 1
      from public.app_documents s
      where s.collection = 'student_registry'
        and upper(s.school_id) = upper(p_school_id)
        and upper(s.doc_id) = doc_student
        and exists (
          select 1 from unnest(classes) as c
          where public.class_names_equivalent(c, s.data ->> 'className')
        )
    ) then
      return true;
    end if;
  end if;

  if p_collection = 'student_registry' then
    return exists (
      select 1 from unnest(classes) as c
      where public.class_names_equivalent(c, p_data ->> 'className')
    )
      or (
        upper(p_doc_id) <> ''
        and exists (
          select 1
          from public.app_documents s
          where s.collection = 'student_registry'
            and upper(s.school_id) = upper(p_school_id)
            and upper(s.doc_id) = upper(p_doc_id)
            and exists (
              select 1 from unnest(classes) as c
              where public.class_names_equivalent(c, s.data ->> 'className')
            )
        )
      );
  end if;

  return false;
end;
$$;
