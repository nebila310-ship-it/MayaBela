-- HIBIR: Broken Access Control – IDOR in Supabase Storage.
-- school-files SELECT allowed every object under the caller's school folder,
-- plus a shared _app_setup_probe prefix. The public branding rule used
-- LIKE '%/branding/%', so any object with a branding folder in its path was
-- world-readable. Guessing schools/<other school>/... or a classmate's
-- photo name downloaded the file.
--
-- Reads and writes now use the path segments. Logos stay public only at
-- schools/<id>/branding/<file>. Private folders and other people's photos
-- are refused. Service-role uploads still bypass these policies.

create or replace function public.app_storage_segments(p_name text)
returns text[]
language plpgsql
immutable
as $$
declare
  parts text[];
  seg text;
begin
  if p_name is null or length(p_name) = 0 or length(p_name) > 1024 then
    return null;
  end if;
  if position(E'\\' in p_name) > 0 then
    return null;
  end if;
  if left(p_name, 1) = '/' or right(p_name, 1) = '/' or position('//' in p_name) > 0 then
    return null;
  end if;
  parts := storage.foldername(p_name);
  if parts is null then
    return null;
  end if;
  foreach seg in array parts loop
    if seg is null or seg = '' or seg = '.' or seg = '..' or position('..' in seg) > 0 then
      return null;
    end if;
  end loop;
  return parts;
end;
$$;

create or replace function public.app_storage_is_public_branding(p_name text)
returns boolean
language plpgsql
immutable
as $$
declare
  parts text[] := public.app_storage_segments(p_name);
begin
  return parts is not null
     and array_length(parts, 1) = 4
     and parts[1] = 'schools'
     and parts[3] = 'branding'
     and parts[4] <> '';
end;
$$;

create or replace function public.app_storage_photo_id(p_file text)
returns text
language sql
immutable
as $$
  select case
    when stem is null or length(stem) < 3 or (length(stem) % 2) = 0 then null
    when substr(stem, 1, (length(stem) - 1) / 2)
       = substr(stem, ((length(stem) - 1) / 2) + 2)
    then substr(stem, 1, (length(stem) - 1) / 2)
    else null
  end
  from (
    select upper(regexp_replace(coalesce(p_file, ''), '\.[^.]*$', '')) as stem
  ) s;
$$;

create or replace function public.app_storage_folder_is_private(p_folder text)
returns boolean
language sql
immutable
as $$
  select p_folder in (
      'student_documents',
      'admission_documents',
      'college_artifacts',
      'institution_policy_attachments',
      'institution_circular_attachments',
      'institution_license_attachments',
      'institution_meeting_attachments'
    )
    or p_folder = 'inventory'
    or p_folder like 'inventory\_%' escape '\';
$$;

create or replace function public.app_storage_staff_may_open(p_folder text)
returns boolean
language sql
stable
as $$
  select case
    when p_folder = 'inventory' or p_folder like 'inventory\_%' escape '\' then
      public.jwt_staff_roles() ? 'full_access'
      or public.jwt_has_permission('receive_stock')
      or public.jwt_has_permission('issue_stock')
      or public.jwt_has_permission('adjust_stock')
      or public.jwt_has_permission('create_issue_requests')
      or public.jwt_has_permission('enter_purchased_items')
      or public.jwt_has_permission('manage_suppliers')
      or public.jwt_has_permission('create_purchase_requests')
      or public.jwt_has_permission('approve_purchase_requests')
      or public.jwt_has_permission('approve_issue_requests')
    when p_folder like 'institution\_%' escape '\' then
      public.jwt_staff_roles() ? 'full_access'
      or public.jwt_staff_roles() ? 'principal'
      or public.jwt_staff_roles() ? 'vice_president'
      or public.jwt_staff_roles() ? 'registrar'
      or public.jwt_has_permission('manage_school_settings')
    else
      public.jwt_staff_roles() ? 'full_access'
      or public.jwt_staff_roles() ? 'principal'
      or public.jwt_staff_roles() ? 'vice_president'
      or public.jwt_staff_roles() ? 'registrar'
      or public.jwt_staff_roles() ? 'student_affairs'
      or public.jwt_has_permission('manage_students')
  end;
$$;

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
    return role in ('teacher', 'student');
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

create or replace function public.app_storage_may_write(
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
begin
  if p_bucket is distinct from 'school-files' then
    return false;
  end if;
  if coalesce(auth.jwt() ->> 'role', '') <> 'authenticated' then
    return false;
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
  if public.app_storage_is_public_branding(p_name) then
    return public.jwt_staff_roles() ? 'full_access'
        or public.jwt_staff_roles() ? 'principal'
        or public.jwt_has_permission('manage_school_settings');
  end if;
  if public.app_storage_folder_is_private(folder) then
    return role = 'teacher' and public.app_storage_staff_may_open(folder);
  end if;

  if role = 'teacher' then
    if folder = 'teacher_photos' then
      return public.jwt_staff_roles() ? 'full_access'
          or public.jwt_staff_roles() ? 'human_resource'
          or public.jwt_staff_roles() ? 'hr_admin'
          or public.jwt_has_permission('manage_staff_accounts')
          or public.jwt_has_permission('assign_teachers');
    end if;
    if folder = 'driver_photos' then
      return public.jwt_staff_roles() ? 'full_access'
          or public.jwt_staff_roles() ? 'transport_admin'
          or public.jwt_staff_roles() ? 'transport_head'
          or public.jwt_has_permission('manage_drivers')
          or public.jwt_has_permission('manage_buses');
    end if;
    if folder = 'student_photos' then
      return public.jwt_staff_roles() ? 'full_access'
          or public.jwt_staff_roles() ? 'student_affairs'
          or public.jwt_staff_roles() ? 'registrar'
          or public.jwt_staff_roles() ? 'principal'
          or public.jwt_has_permission('manage_students');
    end if;
    return folder in (
      'community_photos',
      'gallery_attachments',
      'gallery_media',
      'homework_attachments',
      'learning_materials',
      'curriculum_attachments',
      'library',
      'lesson_plan_attachments',
      'message_attachments',
      'school_logos',
      'school_marks',
      'exam_question_attachments',
      'exam_paper_attachments',
      'grade_attachments',
      'grade_mark_photos',
      'student_homework_worksheets'
    );
  end if;

  if role in ('parent', 'student', 'driver') and folder = 'message_attachments' then
    return true;
  end if;
  if role in ('parent', 'student') and folder = 'student_homework_worksheets' then
    return true;
  end if;
  if role = 'student' and folder in (
    'exam_question_attachments',
    'exam_paper_attachments'
  ) then
    return true;
  end if;

  photo := public.app_storage_photo_id(parts[4]);
  if folder = 'student_photos' and photo is not null and role = 'student' then
    return public.app_doc_notification_student_ids_match(
      photo,
      public.app_doc_notification_viewer_student_ids()
        || array[upper(nullif(trim(coalesce(public.jwt_username(), '')), ''))]
    );
  end if;
  if folder = 'student_photos' and photo is not null and role = 'parent' then
    return public.app_doc_notification_student_ids_match(
      photo,
      public.app_doc_notification_viewer_student_ids()
    );
  end if;
  if folder = 'driver_photos' and photo is not null and role = 'driver' then
    return photo = public.jwt_linked_driver_id();
  end if;

  return false;
end;
$$;

create or replace function public.app_storage_may_delete(
  p_bucket text,
  p_name text
) returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  parts text[] := public.app_storage_segments(p_name);
begin
  if not public.app_storage_may_write(p_bucket, p_name) then
    return false;
  end if;
  if parts is not null and parts[3] = '_app_setup_probe' then
    return true;
  end if;
  return public.jwt_role() in ('admin', 'teacher');
end;
$$;

revoke all on function public.app_storage_segments(text) from public;
revoke all on function public.app_storage_is_public_branding(text) from public;
revoke all on function public.app_storage_photo_id(text) from public;
revoke all on function public.app_storage_folder_is_private(text) from public;
revoke all on function public.app_storage_staff_may_open(text) from public;
revoke all on function public.app_storage_may_read(text, text) from public;
revoke all on function public.app_storage_may_write(text, text) from public;
revoke all on function public.app_storage_may_delete(text, text) from public;

grant execute on function public.app_storage_segments(text)
  to anon, authenticated, service_role;
grant execute on function public.app_storage_is_public_branding(text)
  to anon, authenticated, service_role;
grant execute on function public.app_storage_photo_id(text)
  to authenticated, service_role;
grant execute on function public.app_storage_folder_is_private(text)
  to authenticated, service_role;
grant execute on function public.app_storage_staff_may_open(text)
  to authenticated, service_role;
grant execute on function public.app_storage_may_read(text, text)
  to anon, authenticated, service_role;
grant execute on function public.app_storage_may_write(text, text)
  to authenticated, service_role;
grant execute on function public.app_storage_may_delete(text, text)
  to authenticated, service_role;

grant select on storage.objects to anon, authenticated;
grant insert, update, delete on storage.objects to authenticated;

drop policy if exists school_files_read on storage.objects;
create policy school_files_read on storage.objects
  for select to authenticated
  using (
    bucket_id = 'school-files'
    and public.app_storage_may_read(bucket_id, name)
  );

drop policy if exists school_files_public_branding on storage.objects;
create policy school_files_public_branding on storage.objects
  for select to anon, authenticated
  using (
    bucket_id = 'school-files'
    and public.app_storage_is_public_branding(name)
  );

drop policy if exists school_branding_public_read on storage.objects;
create policy school_branding_public_read on storage.objects
  for select to anon, authenticated
  using (
    bucket_id = 'school-branding'
    and public.app_storage_is_public_branding(name)
  );

drop policy if exists school_files_write on storage.objects;
create policy school_files_write on storage.objects
  for insert to authenticated
  with check (
    bucket_id = 'school-files'
    and public.app_storage_may_write(bucket_id, name)
  );

drop policy if exists school_files_update on storage.objects;
create policy school_files_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'school-files'
    and public.app_storage_may_write(bucket_id, name)
  )
  with check (
    bucket_id = 'school-files'
    and public.app_storage_may_write(bucket_id, name)
  );

drop policy if exists school_files_delete on storage.objects;
create policy school_files_delete on storage.objects
  for delete to authenticated
  using (
    bucket_id = 'school-files'
    and public.app_storage_may_delete(bucket_id, name)
  );
