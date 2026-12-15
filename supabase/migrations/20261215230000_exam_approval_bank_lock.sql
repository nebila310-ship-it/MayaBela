-- HIBIR: Broken Access Control – exam approval and question-bank writes.
-- school-upsert-registry stores rows with the service role, so this trigger
-- does not see that path (the edge record guard does). A teacher JWT can
-- also upsert exam_questions and exam_papers through PostgREST. The app
-- only lets the author or the exam office edit an item, the catalog
-- reviewer mark it reviewed, and the catalog approver approve it.
-- Classroom teachers were able to stamp reviewStatus=approved, publish an
-- unapproved paper, and replace another author's answer key.

create or replace function public.app_doc_canonical_staff_role(raw text)
returns text
language sql
immutable
as $$
  select case lower(trim(coalesce(raw, '')))
    when 'academic_admin' then 'section_director'
    when 'hr_admin' then 'human_resource'
    when 'finance' then 'accountant'
    when 'vice_principal' then 'vice_president'
    when 'finance_manager' then 'accountant'
    when 'transport_head' then 'transport_admin'
    else lower(trim(coalesce(raw, '')))
  end;
$$;

create or replace function public.app_doc_holds_staff_role(p_key text)
returns boolean
language sql
stable
as $$
  select public.app_doc_canonical_staff_role(p_key) <> ''
     and exists (
       select 1
       from jsonb_array_elements_text(
         case
           when jsonb_typeof(public.jwt_staff_roles()) = 'array'
             then public.jwt_staff_roles()
           else '[]'::jsonb
         end
       ) as r(value)
       where public.app_doc_canonical_staff_role(r.value)
           = public.app_doc_canonical_staff_role(p_key)
          or starts_with(
               public.app_doc_canonical_staff_role(r.value),
               'custom_' || public.app_doc_canonical_staff_role(p_key) || '_'
             )
     );
$$;

-- Exam office matches ExamService.isExamOffice: owner, Full Access,
-- Vice Principal, Section Director. approve_grades is not enough.
create or replace function public.app_doc_is_exam_office()
returns boolean
language sql
stable
as $$
  select public.jwt_role() = 'admin'
      or public.app_doc_holds_staff_role('full_access')
      or public.app_doc_holds_staff_role('vice_president')
      or public.app_doc_holds_staff_role('section_director');
$$;

create or replace function public.app_doc_exam_paper_workflow(p_school text)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    (
      select jsonb_build_object(
        'reviewer', coalesce(
          nullif(trim(data ->> 'examPaperReviewerRoleKey'), ''),
          'department_head'
        ),
        'approver', coalesce(
          nullif(trim(data ->> 'examPaperApproverRoleKey'), ''),
          'vice_president'
        )
      )
      from public.app_documents
      where collection = 'school_role_catalogs'
        and upper(school_id) = upper(coalesce(p_school, ''))
      limit 1
    ),
    jsonb_build_object(
      'reviewer', 'department_head',
      'approver', 'vice_president'
    )
  );
$$;

create or replace function public.app_doc_canon_review_status(raw text)
returns text
language sql
immutable
as $$
  select case lower(trim(coalesce(raw, '')))
    when 'pending' then 'pending'
    when 'reviewed' then 'reviewed'
    when 'approved' then 'approved'
    when 'changesrequested' then 'changesRequested'
    else 'none'
  end;
$$;

create or replace function public.app_doc_lock_exam_question(
  p_new jsonb,
  p_old jsonb
) returns jsonb
language plpgsql
stable
as $$
declare
  uname text := lower(trim(coalesce(public.jwt_username(), '')));
  owner text := lower(trim(coalesce(p_old ->> 'createdBy', '')));
begin
  if public.app_doc_is_exam_office() then
    return p_new;
  end if;
  if p_old is null then
    return coalesce(p_new, '{}'::jsonb)
      || jsonb_build_object('createdBy', coalesce(public.jwt_username(), ''));
  end if;
  if owner <> '' and owner = uname then
    return coalesce(p_new, '{}'::jsonb)
      || jsonb_build_object('createdBy', p_old -> 'createdBy');
  end if;
  return p_old;
end;
$$;

create or replace function public.app_doc_merge_exam_reviews(
  p_new jsonb,
  p_old jsonb,
  p_allow_approved boolean
) returns jsonb
language plpgsql
stable
as $$
declare
  old_reviews jsonb := coalesce(p_old -> 'reviews', '[]'::jsonb);
  new_reviews jsonb := coalesce(p_new -> 'reviews', '[]'::jsonb);
  last_review jsonb;
  decision text;
begin
  if jsonb_typeof(old_reviews) is distinct from 'array' then
    old_reviews := '[]'::jsonb;
  end if;
  if jsonb_typeof(new_reviews) is distinct from 'array' then
    return old_reviews;
  end if;
  if jsonb_array_length(new_reviews) is distinct from jsonb_array_length(old_reviews) + 1 then
    return old_reviews;
  end if;
  last_review := new_reviews -> (jsonb_array_length(new_reviews) - 1);
  if jsonb_typeof(last_review) is distinct from 'object' then
    return old_reviews;
  end if;
  if lower(trim(coalesce(last_review ->> 'reviewerUsername', '')))
     is distinct from lower(trim(coalesce(public.jwt_username(), ''))) then
    return old_reviews;
  end if;
  decision := coalesce(last_review ->> 'decision', '');
  if decision in ('reviewed', 'changesRequested')
     or (coalesce(p_allow_approved, false) and decision = 'approved') then
    return old_reviews || jsonb_build_array(last_review);
  end if;
  return old_reviews;
end;
$$;

create or replace function public.app_doc_lock_exam_paper(
  p_new jsonb,
  p_old jsonb,
  p_school text
) returns jsonb
language plpgsql
stable
as $$
declare
  result jsonb;
  workflow jsonb;
  reviewer boolean;
  approver boolean;
  same_gate boolean;
  owner boolean;
  uname text := lower(trim(coalesce(public.jwt_username(), '')));
  incoming text;
  prior text;
  next_status text;
  paper_status text;
begin
  if public.app_doc_is_exam_office() then
    return p_new;
  end if;

  workflow := public.app_doc_exam_paper_workflow(p_school);
  reviewer := public.app_doc_holds_staff_role(workflow ->> 'reviewer');
  approver := public.app_doc_holds_staff_role(workflow ->> 'approver');
  same_gate := public.app_doc_canonical_staff_role(workflow ->> 'reviewer')
            = public.app_doc_canonical_staff_role(workflow ->> 'approver')
           and public.app_doc_canonical_staff_role(workflow ->> 'reviewer') <> '';
  owner := p_old is null
    or (
      uname <> ''
      and lower(trim(coalesce(p_old ->> 'createdBy', ''))) = uname
    );

  if p_old is not null and not owner and not reviewer and not approver then
    return p_old;
  end if;

  if p_old is not null and not owner then
    result := p_old;
  else
    result := coalesce(p_new, '{}'::jsonb);
    if p_old is null then
      result := result || jsonb_build_object(
        'createdBy', coalesce(public.jwt_username(), '')
      );
    elsif p_old ? 'createdBy' then
      result := result || jsonb_build_object('createdBy', p_old -> 'createdBy');
    end if;
  end if;

  prior := public.app_doc_canon_review_status(
    case when p_old is null then 'none' else p_old ->> 'reviewStatus' end
  );
  incoming := public.app_doc_canon_review_status(
    coalesce(p_new ->> 'reviewStatus', prior)
  );
  next_status := prior;

  if approver and incoming = 'approved' then
    if p_old is null then
      next_status := case when same_gate then 'approved' else 'none' end;
    elsif prior in ('reviewed', 'approved') or same_gate then
      next_status := 'approved';
    else
      next_status := prior;
    end if;
  elsif approver
    and incoming = 'changesRequested'
    and p_old is not null
    and prior in ('reviewed', 'approved') then
    next_status := 'changesRequested';
  elsif reviewer
    and p_old is not null
    and prior = 'pending'
    and incoming in ('reviewed', 'changesRequested') then
    next_status := incoming;
  elsif owner then
    if p_old is not null and prior in ('reviewed', 'approved') then
      next_status := prior;
    elsif incoming in ('pending', 'none') then
      next_status := incoming;
    elsif p_old is not null and incoming = 'changesRequested' then
      next_status := 'changesRequested';
    else
      next_status := case when p_old is null then 'none' else prior end;
    end if;
  else
    next_status := prior;
  end if;

  result := result || jsonb_build_object('reviewStatus', next_status);

  if owner and not reviewer and not approver then
    if p_old is null or not (p_old ? 'reviews') then
      result := result || jsonb_build_object('reviews', '[]'::jsonb);
    else
      result := jsonb_set(
        result, '{reviews}', coalesce(p_old -> 'reviews', '[]'::jsonb), true
      );
    end if;
  elsif reviewer or approver then
    result := jsonb_set(
      result,
      '{reviews}',
      public.app_doc_merge_exam_reviews(p_new, p_old, next_status = 'approved'),
      true
    );
  end if;

  if owner then
    paper_status := coalesce(result ->> 'status', 'draft');
    if paper_status = 'published' and next_status <> 'approved' then
      result := result || jsonb_build_object('status', 'draft');
    elsif paper_status = 'closed'
      and next_status <> 'approved'
      and coalesce(p_old ->> 'status', '') <> 'closed' then
      result := result || jsonb_build_object(
        'status', coalesce(p_old ->> 'status', 'draft')
      );
    end if;
  end if;

  return result;
end;
$$;

create or replace function public.app_documents_exam_bank_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  jwt_kind text := coalesce(auth.jwt() ->> 'role', '');
begin
  if new.collection is distinct from 'exam_questions'
     and new.collection is distinct from 'exam_papers' then
    return new;
  end if;
  -- Service-role / edge writes are checked in registry_write_policy.ts.
  if jwt_kind <> 'authenticated' then
    return new;
  end if;
  if public.app_doc_is_exam_office() then
    return new;
  end if;
  -- INSERT ... ON CONFLICT DO UPDATE fires this trigger twice. The INSERT
  -- pass must leave an existing row alone so the UPDATE pass still sees
  -- the caller's payload against the stored row.
  if tg_op = 'INSERT' and exists (
    select 1
    from public.app_documents d
    where d.collection = new.collection
      and d.school_id = new.school_id
      and d.doc_id = new.doc_id
  ) then
    return new;
  end if;
  if new.collection = 'exam_questions' then
    if tg_op = 'INSERT' then
      new.data := public.app_doc_lock_exam_question(new.data, null);
    else
      new.data := public.app_doc_lock_exam_question(new.data, old.data);
    end if;
  elsif tg_op = 'INSERT' then
    new.data := public.app_doc_lock_exam_paper(new.data, null, new.school_id);
  else
    new.data := public.app_doc_lock_exam_paper(new.data, old.data, new.school_id);
  end if;
  return new;
end;
$$;

drop trigger if exists app_documents_zzz_exam_bank_lock on public.app_documents;
create trigger app_documents_zzz_exam_bank_lock
  before insert or update on public.app_documents
  for each row
  execute function public.app_documents_exam_bank_guard();

grant execute on function public.app_doc_canonical_staff_role(text)
  to authenticated, service_role;
grant execute on function public.app_doc_holds_staff_role(text)
  to authenticated, service_role;
grant execute on function public.app_doc_is_exam_office()
  to authenticated, service_role;
grant execute on function public.app_doc_exam_paper_workflow(text)
  to authenticated, service_role;
grant execute on function public.app_doc_canon_review_status(text)
  to authenticated, service_role;
grant execute on function public.app_doc_lock_exam_question(jsonb, jsonb)
  to authenticated, service_role;
grant execute on function public.app_doc_merge_exam_reviews(jsonb, jsonb, boolean)
  to authenticated, service_role;
grant execute on function public.app_doc_lock_exam_paper(jsonb, jsonb, text)
  to authenticated, service_role;
