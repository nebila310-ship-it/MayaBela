-- Notification audience isolation (school already gated by app_doc_readable).
-- A teacher must not download another teacher's class toast or DM. A parent
-- or student must not download another family's child notice. A driver must
-- not download teacher/parent/admin inboxes. Role-wide announcements with no
-- person or class target still reach that role.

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

create or replace function public.app_doc_notification_staff_id_matches(
  p_staff_id text
) returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  raw text := upper(trim(coalesce(p_staff_id, '')));
  kind text := '';
  id_only text := raw;
  colon_at int;
  teacher_id text;
  driver_id text;
  admin_id text;
  uname text := lower(trim(coalesce(public.jwt_username(), '')));
  sid text := public.jwt_school_id();
begin
  if raw = '' then
    return true;
  end if;

  colon_at := strpos(raw, ':');
  if colon_at > 0 then
    kind := substr(raw, 1, colon_at - 1);
    id_only := substr(raw, colon_at + 1);
  end if;

  teacher_id := upper(nullif(trim(coalesce(
    auth.jwt() -> 'app_metadata' ->> 'linkedTeacherId',
    ''
  )), ''));
  if (teacher_id is null or teacher_id = '') and uname <> '' and sid is not null then
    select upper(trim(coalesce(d.data ->> 'linkedTeacherId', '')))
      into teacher_id
      from public.app_documents d
     where d.collection = 'app_auth_accounts'
       and upper(d.school_id) = sid
       and lower(trim(coalesce(d.data ->> 'username', ''))) = uname
     limit 1;
  end if;

  driver_id := public.jwt_linked_driver_id();
  admin_id := upper(nullif(trim(coalesce(
    auth.jwt() -> 'app_metadata' ->> 'linkedAdminId',
    ''
  )), ''));

  if teacher_id is not null and teacher_id <> '' then
    if raw in (teacher_id, 'TEACHER:' || teacher_id) or id_only = teacher_id then
      if kind = '' or kind = 'TEACHER' then
        return true;
      end if;
    end if;
  end if;

  if driver_id is not null and driver_id <> '' then
    if raw in (driver_id, 'DRIVER:' || driver_id) or id_only = driver_id then
      if kind = '' or kind = 'DRIVER' then
        return true;
      end if;
    end if;
  end if;

  if admin_id is not null and admin_id <> '' then
    if raw in (admin_id, 'ADMIN:' || admin_id) or id_only = admin_id then
      if kind = '' or kind = 'ADMIN' then
        return true;
      end if;
    end if;
  end if;

  return false;
end;
$$;

create or replace function public.app_doc_notification_reaches_viewer(
  p_data jsonb
) returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  r text := lower(trim(coalesce(public.jwt_role(), '')));
  uname text := lower(trim(coalesce(public.jwt_username(), '')));
  sid text := public.jwt_school_id();
  recip text := lower(trim(coalesce(p_data ->> 'recipientRole', '')));
  staff_role text := lower(trim(coalesce(p_data ->> 'recipientStaffRole', '')));
  ntype text := lower(trim(coalesce(p_data ->> 'type', '')));
  target_student text := upper(nullif(trim(coalesce(p_data ->> 'targetStudentId', '')), ''));
  target_class text := nullif(trim(coalesce(p_data ->> 'targetClassName', '')), '');
  staff_id text := nullif(trim(coalesce(p_data ->> 'recipientStaffId', '')), '');
  has_user_target boolean;
  addressed boolean;
  linked text[] := public.app_doc_notification_viewer_student_ids();
  teacher_classes text[] := public.jwt_teacher_class_names();
begin
  if r = '' or uname = '' then
    return false;
  end if;

  -- Missing JSON keys make `= 'array'` NULL; NULL OR false would skip
  -- the class / untargeted-message gates and leak the row.
  has_user_target :=
    length(trim(coalesce(p_data ->> 'recipientUsername', ''))) > 0
    or exists (
      select 1
      from jsonb_array_elements_text(
        coalesce(p_data -> 'recipientUsernames', '[]'::jsonb)
      ) as t(x)
      where trim(x) <> ''
    );

  if staff_role <> '' then
    if not (public.jwt_staff_roles() ? staff_role) then
      return false;
    end if;
  elsif recip <> '' and recip not in (r, r || 's', 'all') then
    return false;
  elsif recip = '' then
    return false;
  end if;

  if has_user_target then
    if not (
      lower(trim(coalesce(p_data ->> 'recipientUsername', ''))) = uname
      or exists (
        select 1
        from jsonb_array_elements_text(
          coalesce(p_data -> 'recipientUsernames', '[]'::jsonb)
        ) as t(x)
        where lower(trim(x)) = uname
      )
    ) then
      return false;
    end if;
  end if;

  if staff_id is not null
     and not public.app_doc_notification_staff_id_matches(staff_id) then
    return false;
  end if;

  addressed := has_user_target or staff_id is not null;

  if r in ('parent', 'student') then
    if target_student is not null then
      return public.app_doc_notification_student_ids_match(target_student, linked);
    end if;
    if addressed then
      -- Person-addressed family notices skip class/child fan-out.
      null;
    else
      if r = 'student' and cardinality(linked) = 0 then
        return false;
      end if;
      if ntype in (
        'grade', 'fee', 'bus', 'qrscan', 'dailyactivity', 'dailyactivityseen',
        'general', 'materialpurchase'
      ) then
        return false;
      end if;
      if target_class is not null then
        if public.app_doc_class_matches_linked(sid, upper(target_class), linked) then
          null;
        elsif cardinality(public.jwt_linked_class_names()) > 0
          and public.class_name_aliases(target_class)
            && public.jwt_linked_class_names() then
          null;
        else
          return false;
        end if;
      elsif ntype not in ('announcement', 'calendar') then
        return false;
      end if;
    end if;
  elsif r = 'teacher' then
    if not addressed and target_class is not null then
      if coalesce(cardinality(teacher_classes), 0) = 0 then
        return false;
      end if;
      if not coalesce(
        public.class_name_aliases(target_class) && teacher_classes,
        false
      ) then
        return false;
      end if;
    end if;
  elsif r = 'driver' then
    if recip not in ('driver', 'drivers', 'all') and staff_role = '' then
      return false;
    end if;
  end if;

  if ntype = 'message'
     and not addressed
     and staff_role = ''
     and target_student is null
     and target_class is null then
    return false;
  end if;

  return true;
end;
$$;

create or replace function public.app_doc_parent_notification_visible(
  p_data jsonb
) returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.app_doc_notification_reaches_viewer(p_data);
$$;

grant execute on function public.app_doc_notification_viewer_student_ids()
  to authenticated, service_role;
grant execute on function public.app_doc_notification_student_ids_match(text, text[])
  to authenticated, service_role;
grant execute on function public.app_doc_notification_staff_id_matches(text)
  to authenticated, service_role;
grant execute on function public.app_doc_notification_reaches_viewer(jsonb)
  to authenticated, service_role;
grant execute on function public.app_doc_parent_notification_visible(jsonb)
  to authenticated, service_role;

drop policy if exists app_documents_select_school on public.app_documents;
create policy app_documents_select_school on public.app_documents
  for select to authenticated
  using (
    public.app_doc_readable(collection, doc_id, school_id, data)
    and public.app_doc_driver_may_read(collection, doc_id, school_id, data)
    and (
      collection is distinct from 'app_notifications'
      or public.jwt_role() = 'admin'
      or public.app_doc_notification_reaches_viewer(data)
    )
  );
