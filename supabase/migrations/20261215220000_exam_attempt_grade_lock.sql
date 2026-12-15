-- HIBIR: Mass assignment of grading fields on exam attempts.
-- A student JWT could upsert status, pointsAwarded, scoredBy, and
-- pushedToMarkbook on their sitting. The registry function stripped
-- some of those fields, but a direct PostgREST write did not.
-- Students may still save their own attempt. The score is taken from
-- the question bank, and a submitted or scored row stays as stored.

create or replace function public.app_doc_client_may_write(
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
  kind text := coalesce(auth.jwt() ->> 'role', '');
  app_role text := public.jwt_role();
  sid text := public.jwt_school_id();
  driver_id text := public.jwt_linked_driver_id();
begin
  if kind <> 'authenticated' then
    return false;
  end if;
  if public.is_server_only_collection(p_collection) then
    return false;
  end if;
  if sid is null or sid = '' or app_role is null or app_role = '' then
    return false;
  end if;
  if p_school_id is null or upper(p_school_id) <> sid then
    return false;
  end if;

  if p_collection = 'user_preferences' then
    return public.app_doc_self_user_prefs(p_doc_id, p_data);
  end if;

  if p_collection = 'user_presence' then
    return app_role in ('admin', 'teacher', 'parent', 'student', 'driver');
  end if;

  if app_role = 'admin' then
    return true;
  end if;

  if app_role = 'teacher' then
    -- The write guard already decides these (status machine, own account,
    -- audit insert). Do not hide that decision behind a second allow-list.
    if p_collection in (
      'school_audit_log',
      'app_auth_accounts',
      'purchase_requests',
      'issue_requests',
      'transfer_requests',
      'buses',
      'material_purchase_requests'
    ) then
      return true;
    end if;
    return public.app_doc_teacher_may_write(
      p_collection, p_doc_id, p_school_id, p_data
    );
  end if;

  if app_role = 'parent' then
    if p_collection = 'parent_link_requests' then
      return public.app_doc_username_is_self(p_data ->> 'parentUsername');
    end if;
    if p_collection = 'conversations' then
      return public.app_doc_parent_conversation_visible(p_doc_id, p_data);
    end if;
    if p_collection = 'fcm_tokens' then
      return public.app_doc_self_fcm_token(p_doc_id, p_data);
    end if;
    if p_collection = 'app_notifications' then
      return public.app_doc_username_is_self(p_data ->> 'recipientUsername')
          or exists (
            select 1
            from jsonb_array_elements_text(
              coalesce(p_data -> 'recipientUsernames', '[]'::jsonb)
            ) as t(x)
            where public.app_doc_username_is_self(t.x)
          )
          or (
            nullif(trim(coalesce(p_data ->> 'targetStudentId', '')), '') is not null
            and public.app_doc_notification_student_ids_match(
              p_data ->> 'targetStudentId',
              public.jwt_linked_student_ids()
            )
            and public.app_doc_parent_notification_visible(p_data)
          );
    end if;
    if p_collection = 'parents' then
      return public.app_doc_username_is_self(p_doc_id)
          or (
            (
              public.app_doc_username_is_self(p_data ->> 'username')
              or public.app_doc_username_is_self(p_data ->> 'parentUsername')
            )
            and (
              public.app_doc_username_is_self(p_doc_id)
              or lower(trim(coalesce(p_doc_id, '')))
                 = lower(trim(coalesce(p_data ->> 'id', '')))
            )
          );
    end if;
    if p_collection = 'material_purchase_requests' then
      return true;
    end if;
    if p_collection = 'mfa_enrollments' then
      return public.app_doc_username_is_self(p_data ->> 'username');
    end if;
    return false;
  end if;

  if app_role = 'student' then
    if p_collection = 'exam_attempts' then
      return public.app_doc_notification_student_ids_match(
        coalesce(p_data ->> 'studentId', ''),
        public.app_doc_notification_viewer_student_ids()
          || array[upper(nullif(trim(coalesce(public.jwt_username(), '')), ''))]
      );
    end if;
    if p_collection = 'conversations' then
      return public.app_doc_readable(
        p_collection, p_doc_id, p_school_id, p_data
      );
    end if;
    if p_collection = 'homework' then
      return true;
    end if;
    if p_collection = 'fcm_tokens' then
      return public.app_doc_self_fcm_token(p_doc_id, p_data);
    end if;
    if p_collection = 'app_notifications' then
      return public.app_doc_username_is_self(p_data ->> 'recipientUsername')
          or exists (
            select 1
            from jsonb_array_elements_text(
              coalesce(p_data -> 'recipientUsernames', '[]'::jsonb)
            ) as t(x)
            where public.app_doc_username_is_self(t.x)
          );
    end if;
    if p_collection = 'material_purchase_requests' then
      return true;
    end if;
    if p_collection = 'mfa_enrollments' then
      return public.app_doc_username_is_self(p_data ->> 'username');
    end if;
    return false;
  end if;

  if app_role = 'driver' then
    if p_collection = 'fcm_tokens' then
      return public.app_doc_self_fcm_token(p_doc_id, p_data);
    end if;
    if p_collection = 'conversations' then
      return exists (
        select 1
        from jsonb_array_elements(
          coalesce(p_data -> 'messages', '[]'::jsonb)
        ) as m(value)
        where public.app_doc_username_is_self(m.value ->> 'senderUsername')
      )
      or (
        driver_id is not null
        and driver_id <> ''
        and upper(trim(coalesce(p_data ->> 'staffParticipantId', ''))) in (
          driver_id, 'DRIVER:' || driver_id
        )
      );
    end if;
    if p_collection = 'app_notifications' then
      return public.app_doc_username_is_self(p_data ->> 'recipientUsername')
          or (
            nullif(trim(coalesce(p_data ->> 'recipientStaffId', '')), '') is not null
            and public.app_doc_notification_staff_id_matches(
              p_data ->> 'recipientStaffId'
            )
            and public.app_doc_notification_reaches_viewer(p_data)
          );
    end if;
    if p_collection in (
      'transport_scans',
      'transport_passenger_status',
      'bus_live_positions'
    ) then
      return true;
    end if;
    if p_collection = 'qr_scans' then
      return driver_id is not null
         and driver_id <> ''
         and upper(trim(coalesce(p_data ->> 'driverId', ''))) = driver_id;
    end if;
    if p_collection = 'drivers' then
      return driver_id is not null
         and driver_id <> ''
         and (
           upper(trim(coalesce(p_doc_id, ''))) = driver_id
           or upper(trim(coalesce(p_data ->> 'driverId', ''))) = driver_id
         );
    end if;
    return false;
  end if;

  return false;
end;
$$;

revoke all on function public.app_doc_client_may_write(text, text, text, jsonb)
  from public, anon;
grant execute on function public.app_doc_client_may_write(text, text, text, jsonb)
  to authenticated, service_role;

create or replace function public.app_documents_write_guard()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  jwt_kind text := coalesce(auth.jwt() ->> 'role', '');
  app_role text;
  uname text;
  old_role_key text;
  new_role_key text;
  old_staff_roles jsonb;
  new_staff_roles jsonb;
  staff_roles_changed boolean;
  old_claims_version integer;
  perm_ok boolean;
  approve_perm text;
  fulfil_ok boolean;
  old_status text;
  new_status text;
  req_kind text;
begin
  if jwt_kind <> 'authenticated' then
    return new;
  end if;

  app_role := public.jwt_role();
  uname := public.jwt_username();

  if new.collection = 'user_preferences' then
    if not public.app_doc_self_user_prefs(new.doc_id, new.data) then
      perform public.app_doc_deny();
    end if;
    new.data := new.data
      - 'password' - 'passwordHash' - 'pin' - 'pinHash'
      - 'jwt' - 'accessToken' - 'refreshToken' - 'rememberMePassword'
      - 'token' - 'platform_owner_pin_hash' - 'login_saved_entries';
    return new;
  end if;

  if new.collection = 'school_audit_log' then
    if tg_op = 'INSERT' and app_role in ('admin', 'teacher') then
      return new;
    end if;
    perform public.app_doc_deny();
  end if;

  if new.collection = 'app_auth_accounts' then
    new.data := new.data - 'password' - 'passwordHash';
    new_role_key := coalesce(new.data ->> 'roleKey', '');
    if tg_op = 'UPDATE' then
      old_role_key := coalesce(old.data ->> 'roleKey', '');
      old_staff_roles := coalesce(old.data -> 'staffRoles', '[]'::jsonb);
      old_claims_version :=
        coalesce(nullif(old.data ->> 'claimsVersion', '')::integer, 0);
    else
      old_role_key := '';
      old_staff_roles := '[]'::jsonb;
      old_claims_version := 0;
    end if;

    if new.data ? 'staffRoles' then
      new_staff_roles := coalesce(new.data -> 'staffRoles', '[]'::jsonb);
    else
      new_staff_roles := old_staff_roles;
      new.data := jsonb_set(new.data, '{staffRoles}', old_staff_roles, true);
    end if;

    staff_roles_changed := new_staff_roles is distinct from old_staff_roles;

    if staff_roles_changed then
      if new.doc_id = uname
         or not (
           app_role = 'admin'
           or (public.jwt_has_permission('assign_roles')
               and public.jwt_claims_fresh())
         )
      then
        new.data := jsonb_set(new.data, '{staffRoles}', old_staff_roles, true);
        staff_roles_changed := false;
      elsif new_staff_roles ? 'full_access'
            and not (old_staff_roles ? 'full_access')
            and app_role <> 'admin'
      then
        new.data := jsonb_set(new.data, '{staffRoles}', old_staff_roles, true);
        staff_roles_changed := false;
      end if;
    end if;

    if staff_roles_changed then
      new.data := jsonb_set(
        new.data, '{claimsVersion}',
        to_jsonb(old_claims_version + 1), true
      );
    else
      new.data := jsonb_set(
        new.data, '{claimsVersion}',
        to_jsonb(old_claims_version), true
      );
    end if;

    if app_role = 'admin' then
      return new;
    end if;

    if app_role = 'teacher' then
      if new_role_key in ('parent', 'student', 'driver')
         and (tg_op = 'INSERT' or old_role_key in ('parent', 'student', 'driver')) then
        return new;
      end if;
      if new_role_key = 'teacher'
         and (tg_op = 'INSERT' or old_role_key = 'teacher')
         and public.jwt_has_permission('manage_staff_accounts')
         and public.jwt_claims_fresh() then
        return new;
      end if;
      if new.doc_id = uname and tg_op = 'UPDATE' and new_role_key = old_role_key then
        return new;
      end if;
      perform public.app_doc_deny();
    end if;

    if new.doc_id = uname
       and new_role_key = app_role
       and (tg_op = 'INSERT' or new_role_key = old_role_key) then
      return new;
    end if;
    perform public.app_doc_deny();
  end if;

  if new.collection in ('purchase_requests', 'issue_requests') then
    if new.collection = 'purchase_requests' then
      perm_ok := app_role = 'admin'
        or (public.jwt_claims_fresh() and (
              public.jwt_has_permission('create_purchase_requests')
              or public.jwt_has_permission('approve_purchase_requests')
              or public.jwt_has_permission('enter_purchased_items')
              or public.jwt_has_permission('receive_stock')));
      approve_perm := 'approve_purchase_requests';
      fulfil_ok := public.jwt_has_permission('receive_stock')
        or public.jwt_has_permission('enter_purchased_items');
    else
      perm_ok := app_role = 'admin'
        or (public.jwt_claims_fresh() and (
              public.jwt_has_permission('create_issue_requests')
              or public.jwt_has_permission('approve_issue_requests')
              or public.jwt_has_permission('issue_stock')));
      approve_perm := 'approve_issue_requests';
      fulfil_ok := public.jwt_has_permission('issue_stock');
    end if;

    if not perm_ok then
      perform public.app_doc_deny();
    end if;

    new_status := lower(coalesce(new.data ->> 'status', 'pending'));

    if tg_op = 'UPDATE' then
      old_status := lower(coalesce(old.data ->> 'status', 'pending'));

      if public.approval_status_rank(new_status)
         < public.approval_status_rank(old_status) then
        perform public.app_doc_deny();
      end if;

      if new_status in ('approved', 'rejected')
         and old_status not in ('pending', new_status) then
        perform public.app_doc_deny();
      end if;
      if new_status in ('received', 'issued')
         and old_status not in ('approved', new_status) then
        perform public.app_doc_deny();
      end if;

      if old_status = 'pending'
         and new_status in ('approved', 'rejected')
         and app_role <> 'admin' then
        if not public.jwt_has_permission(approve_perm) then
          perform public.app_doc_deny();
        end if;
        if lower(coalesce(new.data ->> 'requestedBy', '')) = uname
           and not public.school_setting_bool(new.school_id, 'allowSelfApproval') then
          perform public.app_doc_deny();
        end if;
        new.data := jsonb_set(new.data, '{approvedBy}', to_jsonb(uname), true);
      end if;

      if old_status = 'approved'
         and new_status in ('received', 'issued')
         and app_role <> 'admin'
         and not fulfil_ok then
        perform public.app_doc_deny();
      end if;

      if app_role <> 'admin'
         and old_status <> 'pending'
         and old.data ? 'approvedBy' then
        new.data := jsonb_set(
          new.data, '{approvedBy}', old.data -> 'approvedBy', true
        );
      end if;
    else
      if app_role <> 'admin'
         and new_status <> 'pending'
         and not exists (
           select 1 from public.app_documents d
           where d.collection = new.collection
             and d.doc_id = new.doc_id
             and d.school_id = new.school_id
         ) then
        new.data := jsonb_set(new.data, '{status}', '"pending"'::jsonb, true);
      end if;
    end if;

    return new;
  end if;

  if new.collection = 'transfer_requests' then
    perm_ok := app_role = 'admin'
      or (public.jwt_claims_fresh() and (
            public.jwt_has_permission('create_transfers')
            or public.jwt_has_permission('approve_transfers')));
    if not perm_ok then
      perform public.app_doc_deny();
    end if;

    new_status := lower(coalesce(new.data ->> 'status', 'pending'));
    req_kind := lower(coalesce(new.data ->> 'kind', 'internal'));

    if tg_op = 'UPDATE' then
      old_status := lower(coalesce(old.data ->> 'status', 'pending'));

      if public.approval_status_rank(new_status)
         < public.approval_status_rank(old_status) then
        perform public.app_doc_deny();
      end if;
      if new_status in ('approved', 'rejected')
         and old_status not in ('pending', new_status) then
        perform public.app_doc_deny();
      end if;

      if old_status = 'pending'
         and new_status in ('approved', 'rejected') then
        if req_kind = 'external' and app_role <> 'admin' then
          perform public.app_doc_deny();
        end if;
        if req_kind <> 'external'
           and app_role <> 'admin'
           and not public.jwt_has_permission('approve_transfers') then
          perform public.app_doc_deny();
        end if;
        if app_role <> 'admin'
           and lower(coalesce(new.data ->> 'requestedBy', '')) = uname
           and not public.school_setting_bool(new.school_id, 'allowSelfApproval') then
          perform public.app_doc_deny();
        end if;
        new.data := jsonb_set(new.data, '{approvedBy}', to_jsonb(uname), true);
      end if;

      if app_role <> 'admin'
         and old_status <> 'pending'
         and old.data ? 'approvedBy' then
        new.data := jsonb_set(
          new.data, '{approvedBy}', old.data -> 'approvedBy', true
        );
      end if;
    else
      if app_role <> 'admin'
         and new_status <> 'pending'
         and not exists (
           select 1 from public.app_documents d
           where d.collection = new.collection
             and d.doc_id = new.doc_id
             and d.school_id = new.school_id
         ) then
        new.data := jsonb_set(new.data, '{status}', '"pending"'::jsonb, true);
      end if;
    end if;

    return new;
  end if;

  if new.collection = 'buses' then
    if app_role = 'admin'
       or (public.jwt_claims_fresh()
           and public.jwt_has_permission('manage_buses')) then
      return new;
    end if;
    perform public.app_doc_deny();
  end if;

  if new.collection = 'material_purchase_requests' then
    new_status := coalesce(new.data ->> 'status', 'pendingParentApproval');
    if app_role in ('admin', 'teacher') then
      if app_role = 'teacher'
         and not public.app_doc_teacher_may_write(
           new.collection, new.doc_id, new.school_id, new.data
         )
      then
        perform public.app_doc_deny();
      end if;
      return new;
    end if;
    if app_role in ('parent', 'student') then
      if tg_op = 'INSERT' and new_status = 'approved' then
        new.data := jsonb_set(
          new.data, '{status}', '"pendingParentApproval"'::jsonb, true
        );
      end if;
      if tg_op = 'UPDATE' then
        old_status := coalesce(old.data ->> 'status', 'pendingParentApproval');
        if old_status <> 'approved' and new_status = 'approved' then
          perform public.app_doc_deny();
        end if;
      end if;
      return new;
    end if;
    perform public.app_doc_deny();
  end if;

  if app_role = 'admin' then
    return new;
  end if;

  if app_role = 'teacher' then
    if not public.app_doc_teacher_may_write(
         new.collection, new.doc_id, new.school_id, new.data
       )
    then
      perform public.app_doc_deny();
    end if;
    if tg_op = 'UPDATE'
       and not public.app_doc_teacher_may_write(
         old.collection, old.doc_id, old.school_id, old.data
       )
    then
      perform public.app_doc_deny();
    end if;
    return new;
  end if;

  if app_role = 'driver' then
    if new.collection in (
      'conversations', 'fcm_tokens', 'app_notifications',
      'transport_scans', 'transport_passenger_status', 'bus_live_positions',
      'qr_scans', 'drivers'
    ) then
      return new;
    end if;
    perform public.app_doc_deny();
  end if;

  if app_role = 'parent' then
    if new.collection = 'parent_link_requests' then
      if lower(trim(coalesce(new.data ->> 'parentUsername', '')))
           <> lower(trim(coalesce(uname, '')))
      then
        perform public.app_doc_deny();
      end if;
      if tg_op = 'INSERT' then
        new.data := jsonb_set(new.data, '{status}', '"pending"'::jsonb, true);
        new.data := new.data - 'reviewedBy' - 'reviewedAt';
      else
        new.data := jsonb_set(
          new.data,
          '{status}',
          to_jsonb(coalesce(old.data ->> 'status', 'pending')),
          true
        );
        if old.data ? 'reviewedBy' then
          new.data := jsonb_set(
            new.data, '{reviewedBy}', old.data -> 'reviewedBy', true
          );
        else
          new.data := new.data - 'reviewedBy';
        end if;
        if old.data ? 'reviewedAt' then
          new.data := jsonb_set(
            new.data, '{reviewedAt}', old.data -> 'reviewedAt', true
          );
        else
          new.data := new.data - 'reviewedAt';
        end if;
      end if;
      return new;
    end if;

    if new.collection = 'conversations' then
      if not public.app_doc_parent_conversation_visible(new.doc_id, new.data) then
        perform public.app_doc_deny();
      end if;
      if tg_op = 'UPDATE'
         and not public.app_doc_parent_conversation_visible(old.doc_id, old.data)
      then
        perform public.app_doc_deny();
      end if;
      return new;
    end if;

    if new.collection = 'fcm_tokens' then
      if not public.app_doc_self_fcm_token(new.doc_id, new.data) then
        perform public.app_doc_deny();
      end if;
      return new;
    end if;

    if new.collection = 'app_notifications' then
      if not public.app_doc_parent_notification_visible(new.data) then
        perform public.app_doc_deny();
      end if;
      return new;
    end if;

    if new.collection = 'parents' then
      return new;
    end if;

    if new.collection = 'material_purchase_requests' then
      return new;
    end if;

    perform public.app_doc_deny();
  end if;

  if app_role = 'student' then
    if new.collection = 'exam_attempts' then
      if not public.app_doc_client_may_write(
        new.collection, new.doc_id, new.school_id, new.data
      ) then
        perform public.app_doc_deny();
      end if;
      return new;
    end if;

    if new.collection in (
      'conversations', 'homework', 'fcm_tokens', 'app_notifications',
      'material_purchase_requests'
    ) then
      if new.collection = 'fcm_tokens'
         and not public.app_doc_self_fcm_token(new.doc_id, new.data)
      then
        perform public.app_doc_deny();
      end if;
      return new;
    end if;
    perform public.app_doc_deny();
  end if;

  perform public.app_doc_deny();
  return new;
end;
$$;


-- A student save keeps the sitting (their choice and text). The score,
-- scorer, and markbook flag come from the question bank or from the row
-- already stored. A direct PostgREST upsert cannot stamp those fields.
create or replace function public.app_doc_lock_exam_attempt_grades(
  p_new jsonb,
  p_old jsonb
) returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  result jsonb;
  paper_id text;
  school text;
  paper jsonb;
  qid text;
  q jsonb;
  client_answers jsonb;
  client_answer jsonb;
  rebuilt jsonb := '[]'::jsonb;
  answer jsonb;
  all_auto boolean := true;
  has_question boolean := false;
  max_points numeric := 0;
  pts numeric;
  awarded numeric;
  choice text;
  correct text;
  qtype text;
  want_status text;
  submitting boolean;
  points_text text;
begin
  if p_old is not null
     and lower(trim(coalesce(p_old ->> 'status', ''))) in ('submitted', 'scored')
  then
    return p_old;
  end if;

  result := coalesce(p_new, '{}'::jsonb);
  if p_old is not null then
    result := result || jsonb_build_object(
      'id', coalesce(p_old ->> 'id', result ->> 'id'),
      'paperId', coalesce(p_old ->> 'paperId', result ->> 'paperId'),
      'schoolId', coalesce(p_old ->> 'schoolId', result ->> 'schoolId'),
      'studentId', coalesce(p_old ->> 'studentId', result ->> 'studentId'),
      'studentName', coalesce(p_old ->> 'studentName', result ->> 'studentName'),
      'className', coalesce(p_old ->> 'className', result ->> 'className'),
      'startedAt', coalesce(p_old ->> 'startedAt', result ->> 'startedAt')
    );
  end if;

  result := result
    - 'awardedPoints' - 'percent' - 'grade' - 'marks' - 'score'
    - 'totalScore' - 'pointsAwarded' - 'scoredBy' - 'scoredAt';
  result := result || jsonb_build_object('pushedToMarkbook', false);

  paper_id := nullif(trim(coalesce(result ->> 'paperId', '')), '');
  school := upper(nullif(trim(coalesce(result ->> 'schoolId', '')), ''));
  paper := null;
  if paper_id is not null and school is not null then
    select d.data into paper
    from public.app_documents d
    where d.collection = 'exam_papers'
      and upper(d.school_id) = school
      and d.doc_id = paper_id
    limit 1;
  end if;

  client_answers := coalesce(result -> 'answers', '[]'::jsonb);
  if jsonb_typeof(client_answers) is distinct from 'array' then
    client_answers := '[]'::jsonb;
  end if;

  want_status := lower(trim(coalesce(result ->> 'status', '')));
  submitting := want_status in ('submitted', 'scored');

  if paper is null
     or jsonb_typeof(paper -> 'questionIds') is distinct from 'array'
     or jsonb_array_length(paper -> 'questionIds') = 0
  then
    for client_answer in select value from jsonb_array_elements(client_answers)
    loop
      answer := jsonb_strip_nulls(jsonb_build_object(
        'questionId', client_answer ->> 'questionId',
        'choiceId', client_answer -> 'choiceId',
        'text', client_answer -> 'text'
      ));
      rebuilt := rebuilt || jsonb_build_array(answer);
    end loop;
    result := jsonb_set(result, '{answers}', rebuilt, true);
    result := (result - 'scoredBy' - 'scoredAt')
      || jsonb_build_object('status', 'inProgress', 'maxPoints', 0);
    return result;
  end if;

  for qid in
    select value
    from jsonb_array_elements_text(paper -> 'questionIds') as t(value)
  loop
    has_question := true;
    q := null;
    select d.data into q
    from public.app_documents d
    where d.collection = 'exam_questions'
      and upper(d.school_id) = school
      and d.doc_id = qid
    limit 1;

    client_answer := (
      select v.value
      from jsonb_array_elements(client_answers) as v(value)
      where coalesce(v.value ->> 'questionId', '') = qid
      limit 1
    );

    answer := jsonb_strip_nulls(jsonb_build_object(
      'questionId', qid,
      'choiceId', client_answer -> 'choiceId',
      'text', client_answer -> 'text'
    ));

    if q is null then
      all_auto := false;
      rebuilt := rebuilt || jsonb_build_array(answer);
      continue;
    end if;

    points_text := coalesce(q ->> 'points', '');
    if points_text ~ '^-?[0-9]+([.][0-9]+)?$' then
      pts := points_text::numeric;
    else
      pts := 1;
    end if;
    if pts < 0 then
      pts := 0;
    end if;
    max_points := max_points + pts;

    qtype := lower(trim(coalesce(q ->> 'type', '')));
    correct := nullif(trim(coalesce(q ->> 'correctChoiceId', '')), '');
    if submitting and qtype = 'mcq' and correct is not null then
      choice := nullif(trim(coalesce(client_answer ->> 'choiceId', '')), '');
      awarded := case
        when choice is not null and choice = correct then pts
        else 0
      end;
      answer := answer || jsonb_build_object('pointsAwarded', awarded);
    elsif not (qtype = 'mcq' and correct is not null) then
      all_auto := false;
    end if;

    rebuilt := rebuilt || jsonb_build_array(answer);
  end loop;

  result := jsonb_set(result, '{answers}', rebuilt, true);
  result := result || jsonb_build_object('maxPoints', max_points);

  if not submitting or not has_question or not all_auto then
    if submitting then
      result := result || jsonb_build_object('status', 'submitted');
      if nullif(trim(coalesce(result ->> 'submittedAt', '')), '') is null then
        result := result || jsonb_build_object(
          'submittedAt', to_jsonb(clock_timestamp())
        );
      end if;
    else
      result := (result - 'submittedAt')
        || jsonb_build_object('status', 'inProgress');
    end if;
    return result;
  end if;

  if nullif(trim(coalesce(result ->> 'submittedAt', '')), '') is null then
    result := result || jsonb_build_object(
      'submittedAt', to_jsonb(clock_timestamp())
    );
  end if;
  result := result || jsonb_build_object(
    'status', 'scored',
    'scoredBy', 'auto',
    'scoredAt', result -> 'submittedAt'
  );
  return result;
end;
$$;

revoke all on function public.app_doc_lock_exam_attempt_grades(jsonb, jsonb)
  from public, anon;
grant execute on function public.app_doc_lock_exam_attempt_grades(jsonb, jsonb)
  to authenticated, service_role;

create or replace function public.app_documents_exam_attempt_grades()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.collection is distinct from 'exam_attempts' then
    return new;
  end if;
  if coalesce(auth.jwt() ->> 'role', '') <> 'authenticated' then
    return new;
  end if;
  if public.jwt_role() is distinct from 'student' then
    return new;
  end if;
  if coalesce(new.data ->> 'schoolId', '') = '' then
    new.data := new.data || jsonb_build_object('schoolId', new.school_id);
  end if;
  if tg_op = 'UPDATE' then
    new.data := public.app_doc_lock_exam_attempt_grades(new.data, old.data);
  else
    new.data := public.app_doc_lock_exam_attempt_grades(new.data, null);
  end if;
  return new;
end;
$$;

drop trigger if exists app_documents_zzz_exam_attempt_grades on public.app_documents;
create trigger app_documents_zzz_exam_attempt_grades
  before insert or update on public.app_documents
  for each row
  execute function public.app_documents_exam_attempt_grades();
