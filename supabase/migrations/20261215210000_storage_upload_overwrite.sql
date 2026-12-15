-- HIBIR: Broken Access Control – unauthorized file upload and overwrite.
-- A parent, student, or driver who could upload into a shared folder could
-- replace any object already stored there, including another person's
-- message or worksheet. A student could also upload into the exam-paper
-- folders. The client allow-list did not apply to a direct storage call.
--
-- New objects still follow the folder rules. Replacing an existing personal
-- file requires that object’s owner. Exam papers stay staff uploads.
-- Script and archive names are refused.

create or replace function public.app_storage_extension_allowed(p_name text)
returns boolean
language sql
immutable
as $$
  select lower(regexp_replace(coalesce(p_name, ''), '^.*\.', '')) in (
    'pdf', 'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp', 'heic', 'heif',
    'tif', 'tiff', 'txt', 'csv', 'rtf', 'doc', 'docx', 'ppt', 'pptx',
    'xls', 'xlsx', 'odt', 'ods', 'mp3', 'm4a', 'wav', 'aac', 'ogg',
    'mp4', 'mov', 'webm'
  );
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
  if not public.app_storage_extension_allowed(p_name) then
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

create or replace function public.app_storage_may_overwrite(
  p_bucket text,
  p_name text,
  p_owner uuid
) returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  parts text[] := public.app_storage_segments(p_name);
  folder text;
  role text;
begin
  if not public.app_storage_may_write(p_bucket, p_name) then
    return false;
  end if;
  if parts is null then
    return false;
  end if;
  folder := parts[3];
  role := coalesce(public.jwt_role(), '');
  if role = 'admin' then
    return true;
  end if;
  if folder in (
    'student_photos',
    'teacher_photos',
    'driver_photos',
    'community_photos',
    '_app_setup_probe'
  ) or public.app_storage_is_public_branding(p_name) then
    return true;
  end if;
  if folder in ('message_attachments', 'student_homework_worksheets') then
    return p_owner is not null and p_owner = auth.uid();
  end if;
  if role = 'teacher' then
    return true;
  end if;
  return p_owner is not null and p_owner = auth.uid();
end;
$$;

drop policy if exists school_files_delete on storage.objects;
drop function if exists public.app_storage_may_delete(text, text);

create or replace function public.app_storage_may_delete(
  p_bucket text,
  p_name text,
  p_owner uuid
) returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  parts text[] := public.app_storage_segments(p_name);
  folder text;
begin
  if not public.app_storage_may_write(p_bucket, p_name) then
    return false;
  end if;
  if parts is null then
    return false;
  end if;
  folder := parts[3];
  if folder = '_app_setup_probe' then
    return true;
  end if;
  if public.jwt_role() = 'admin' then
    return true;
  end if;
  if folder in ('message_attachments', 'student_homework_worksheets') then
    return p_owner is not null and p_owner = auth.uid();
  end if;
  return public.jwt_role() = 'teacher';
end;
$$;

revoke all on function public.app_storage_extension_allowed(text) from public;
revoke all on function public.app_storage_may_overwrite(text, text, uuid) from public;
revoke all on function public.app_storage_may_delete(text, text, uuid) from public;

grant execute on function public.app_storage_extension_allowed(text)
  to authenticated, service_role;
grant execute on function public.app_storage_may_overwrite(text, text, uuid)
  to authenticated, service_role;
grant execute on function public.app_storage_may_delete(text, text, uuid)
  to authenticated, service_role;

drop policy if exists school_files_update on storage.objects;
create policy school_files_update on storage.objects
  for update to authenticated
  using (
    bucket_id = 'school-files'
    and public.app_storage_may_overwrite(bucket_id, name, owner)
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
    and public.app_storage_may_delete(bucket_id, name, owner)
  );
