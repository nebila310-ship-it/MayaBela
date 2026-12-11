-- Child-named notices (daily activity, published grades, fees, bus pings)
-- stay on the family inbox unless that teacher was named by staff id,
-- username, or a staff-role desk (VP / section director). Classroom peers
-- must not see another teacher's child toast.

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

  addressed := has_user_target or staff_id is not null or staff_role <> '';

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
    if not addressed and ntype in (
      'grade', 'fee', 'bus', 'qrscan', 'dailyactivity', 'dailyactivityseen',
      'general', 'materialpurchase'
    ) then
      return false;
    end if;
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

grant execute on function public.app_doc_notification_reaches_viewer(jsonb)
  to authenticated, service_role;
