-- INSA consolidated VAPT, remaining data-layer gates.
-- Students must not download exam files. A section director must not
-- replace another class's learning material, or wipe fields with a partial
-- save. Welfare rows need a welfare role, not "can view students".
-- Classroom teachers do not get the staff directory, login metadata,
-- live bus position, other people's presence phones, or another
-- account's authenticator seed.

create or replace function public.app_doc_vapt_select_allowed(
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
  role text := coalesce(public.jwt_role(), '');
  uname text := lower(trim(coalesce(public.jwt_username(), '')));
  account_name text;
begin
  if p_collection in (
    'health_records',
    'counseling_records',
    'iep_plans',
    'medication_stock',
    'sel_observations'
  ) then
    if role in ('admin', 'parent') then
      return true;
    end if;
    return role = 'teacher' and (
      public.jwt_staff_roles() ? 'student_affairs'
      or public.jwt_staff_roles() ? 'principal'
      or public.jwt_staff_roles() ? 'vice_president'
      or public.jwt_staff_roles() ? 'full_access'
    );
  end if;

  if p_collection = 'teacher_registry' then
    if role = 'admin' then
      return true;
    end if;
    if role = 'teacher' and (
      public.jwt_staff_roles() ? 'full_access'
      or public.jwt_staff_roles() ? 'human_resource'
      or public.jwt_staff_roles() ? 'principal'
      or public.jwt_staff_roles() ? 'vice_president'
      or public.jwt_has_permission('manage_staff_accounts')
    ) then
      return true;
    end if;
    return role = 'teacher' and uname <> '' and (
      lower(trim(coalesce(p_data ->> 'loginUsername', ''))) = uname
      or lower(trim(coalesce(p_doc_id, ''))) = uname
    );
  end if;

  if p_collection = 'app_auth_accounts' then
    account_name := lower(trim(coalesce(p_data ->> 'username', p_doc_id, '')));
    if uname <> '' and account_name = uname then
      return true;
    end if;
    if role = 'admin' then
      return true;
    end if;
    if role = 'teacher' and (
      public.jwt_staff_roles() ? 'full_access'
      or public.jwt_staff_roles() ? 'human_resource'
      or public.jwt_staff_roles() ? 'principal'
      or public.jwt_staff_roles() ? 'vice_president'
      or public.jwt_has_permission('manage_staff_accounts')
    ) then
      return lower(trim(coalesce(p_data ->> 'roleKey', '')))
        in ('admin', 'teacher', 'driver');
    end if;
    return false;
  end if;

  if p_collection = 'bus_live_positions' then
    if role in ('admin', 'driver', 'parent') then
      return true;
    end if;
    return role = 'teacher' and (
      public.jwt_staff_roles() ? 'transport_admin'
      or public.jwt_staff_roles() ? 'transport_head'
      or public.jwt_has_permission('manage_buses')
      or public.jwt_has_permission('manage_drivers')
    );
  end if;

  if p_collection = 'user_presence' then
    if role = 'admin' then
      return true;
    end if;
    return uname <> '' and (
      lower(trim(coalesce(p_doc_id, ''))) = uname
      or lower(trim(coalesce(p_data ->> 'username', ''))) = uname
      or lower(trim(coalesce(p_data ->> 'phone', ''))) = uname
    );
  end if;

  if p_collection = 'mfa_enrollments' then
    return uname <> ''
      and lower(trim(coalesce(p_data ->> 'username', ''))) = uname;
  end if;

  if p_collection = 'parent_link_requests' and role = 'teacher' then
    if public.jwt_staff_roles() ? 'section_director'
       and not (
         public.jwt_staff_roles() ? 'student_affairs'
         or public.jwt_staff_roles() ? 'full_access'
         or public.jwt_staff_roles() ? 'principal'
         or public.jwt_staff_roles() ? 'vice_president'
       ) then
      return public.app_doc_teacher_class_readable(
        p_collection, p_doc_id, p_school_id, p_data
      );
    end if;
    if public.jwt_staff_roles() ? 'student_affairs'
       or public.jwt_staff_roles() ? 'principal'
       or public.jwt_staff_roles() ? 'vice_president'
       or public.jwt_staff_roles() ? 'registrar'
       or public.jwt_staff_roles() ? 'full_access'
       or public.jwt_has_permission('manage_parent_links')
    then
      return true;
    end if;
    return public.app_doc_teacher_class_readable(
      p_collection, p_doc_id, p_school_id, p_data
    );
  end if;

  return true;
end;
$$;

revoke all on function public.app_doc_vapt_select_allowed(text, text, text, jsonb)
  from public, anon;
grant execute on function public.app_doc_vapt_select_allowed(text, text, text, jsonb)
  to authenticated, service_role;

drop policy if exists app_documents_vapt_select on public.app_documents;
create policy app_documents_vapt_select on public.app_documents
  as restrictive
  for select to authenticated
  using (
    public.app_doc_vapt_select_allowed(collection, doc_id, school_id, data)
  );

-- Exam attachments are staff files. Admin is already allowed above this
-- branch in app_storage_may_read. Students are not.
create or replace function public.app_storage_may_read(
  p_bucket text,
  p_name text
) returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  parts text[];
  school text;
  folder text;
  role text;
  sid text;
  photo text;
  self_ids text[];
begin
  if p_bucket is distinct from 'school-files' then
    return false;
  end if;
  if coalesce(auth.jwt() ->> 'role', '') <> 'authenticated' then
    return public.app_storage_is_public_branding(p_name);
  end if;
  if public.app_storage_is_public_branding(p_name) then
    return true;
  end if;

  parts := public.app_storage_segments(p_name);
  if parts is null or coalesce(array_length(parts, 1), 0) < 4 then
    return false;
  end if;
  if parts[1] <> 'schools' then
    return false;
  end if;

  school := upper(parts[2]);
  folder := parts[3];
  sid := public.jwt_school_id();
  role := coalesce(public.jwt_role(), '');
  if sid is null or sid = '' or school <> sid or role = '' then
    return false;
  end if;

  if folder = '_app_setup_probe' then
    return true;
  end if;
  if role = 'admin' then
    return true;
  end if;
  if public.app_storage_folder_is_private(folder) then
    return role = 'teacher' and public.app_storage_staff_may_open(folder);
  end if;

  if folder = 'student_photos' then
    if role = 'teacher' then
      return true;
    end if;
    if role not in ('parent', 'student') then
      return false;
    end if;
    photo := public.app_storage_photo_id(parts[4]);
    if photo is null then
      return false;
    end if;
    self_ids := public.app_doc_notification_viewer_student_ids();
    if role = 'student' then
      self_ids := self_ids || array[upper(nullif(trim(coalesce(public.jwt_username(), '')), ''))];
    end if;
    return public.app_doc_notification_student_ids_match(photo, self_ids);
  end if;

  if folder = 'driver_photos' then
    if role = 'teacher' then
      return true;
    end if;
    if role <> 'driver' then
      return false;
    end if;
    photo := public.app_storage_photo_id(parts[4]);
    return photo is not null and photo = public.jwt_linked_driver_id();
  end if;

  if folder = 'teacher_photos' then
    return role in ('teacher', 'parent', 'student', 'driver');
  end if;

  if folder = 'community_photos' then
    return role in ('teacher', 'parent', 'student');
  end if;

  if folder in (
    'gallery_attachments',
    'gallery_media',
    'homework_attachments',
    'learning_materials',
    'curriculum_attachments',
    'library',
    'lesson_plan_attachments',
    'message_attachments',
    'school_logos',
    'school_marks'
  ) then
    return role in ('teacher', 'parent', 'student', 'driver');
  end if;

  if folder in ('exam_question_attachments', 'exam_paper_attachments') then
    return role = 'teacher';
  end if;

  if folder in ('grade_attachments', 'grade_mark_photos') then
    return role = 'teacher';
  end if;

  if folder = 'student_homework_worksheets' then
    return role in ('teacher', 'parent', 'student');
  end if;

  return false;
end;
$$;

-- Partial learning-material saves merge into the existing record. A
-- section director, or any teacher who is not the librarian or full
-- access, can write only a class they are assigned.
create or replace function public.app_documents_learning_material_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  role text;
  merged jsonb;
  existing jsonb;
  school_wide boolean;
begin
  if coalesce(auth.jwt() ->> 'role', '') is distinct from 'authenticated' then
    if tg_op = 'DELETE' then
      return old;
    end if;
    return new;
  end if;

  if tg_op = 'DELETE' then
    if old.collection is distinct from 'learning_materials' then
      return old;
    end if;
  elsif new.collection is distinct from 'learning_materials' then
    return new;
  end if;

  role := coalesce(public.jwt_role(), '');
  school_wide := role = 'admin'
    or (
      role = 'teacher' and (
        public.jwt_staff_roles() ? 'full_access'
        or public.jwt_staff_roles() ? 'librarian'
      )
    );

  if tg_op = 'DELETE' then
    if school_wide then
      return old;
    end if;
    if role = 'teacher' and public.app_doc_teacher_class_readable(
      old.collection, old.doc_id, old.school_id, old.data
    ) then
      return old;
    end if;
    perform public.app_doc_deny();
  end if;

  -- An upsert fires this trigger as INSERT before the conflict is
  -- resolved, so OLD is empty and the stored book has to be loaded.
  if tg_op = 'UPDATE' then
    merged := coalesce(old.data, '{}'::jsonb) || coalesce(new.data, '{}'::jsonb);
  else
    select data into existing
    from public.app_documents
    where collection = new.collection
      and school_id = new.school_id
      and doc_id = new.doc_id;
    merged := coalesce(existing, '{}'::jsonb) || coalesce(new.data, '{}'::jsonb);
  end if;

  if school_wide then
    new.data := merged;
    return new;
  end if;
  if role = 'teacher' and public.app_doc_teacher_class_readable(
    new.collection, new.doc_id, new.school_id, merged
  ) then
    new.data := merged;
    return new;
  end if;
  perform public.app_doc_deny();
  return new;
end;
$$;

-- Sorts before app_documents_aaa_client_authz so a partial save is
-- merged before that trigger checks the class on the new row.
drop trigger if exists app_documents_aaa_0_learning_material_guard
  on public.app_documents;
create trigger app_documents_aaa_0_learning_material_guard
  before insert or update or delete on public.app_documents
  for each row
  execute function public.app_documents_learning_material_guard();
