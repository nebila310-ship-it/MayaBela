-- HIBIR: Broken Access Control – improper authorization on the PostgREST
-- API. Insert and update policies only checked "signed in, this school".
-- app_doc_teacher_may_write then ended with return true, so any teacher
-- JWT could write collections the app never offered them. Parent, student,
-- and driver branches allowed a whole collection instead of their own rows.
--
-- The write decision now lives in app_doc_client_may_write. Row security
-- and a BEFORE trigger both call it. Everyday class work, module editors,
-- and own-row heartbeats stay allowed. Unknown collections are refused.

create or replace function public.app_doc_username_is_self(raw text)
returns boolean
language sql
stable
as $$
  select public.app_login_keys_match(raw, public.jwt_username());
$$;

create or replace function public.app_doc_academic_editor()
returns boolean
language sql
stable
as $$
  select public.jwt_staff_roles() ? 'full_access'
      or public.jwt_staff_roles() ? 'principal'
      or public.jwt_staff_roles() ? 'vice_president'
      or public.jwt_staff_roles() ? 'vice_principal'
      or public.jwt_staff_roles() ? 'section_director'
      or public.jwt_staff_roles() ? 'department_head'
      or public.jwt_staff_roles() ? 'academic_admin'
      or public.jwt_has_permission('manage_subjects')
      or public.jwt_has_permission('manage_classes')
      or public.jwt_has_permission('approve_grades');
$$;

grant execute on function public.app_doc_username_is_self(text)
  to authenticated, service_role;
grant execute on function public.app_doc_academic_editor()
  to authenticated, service_role;

create or replace function public.app_doc_teacher_may_write(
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
begin
  if p_collection in ('school_registry', 'platform_audit_log') then
    return false;
  end if;

  if p_collection in ('ict_devices', 'ict_weekly_reviews') then
    return public.jwt_has_permission('manage_digital_ops')
        or public.jwt_staff_roles() ? 'staffs'
        or public.jwt_staff_roles() ? 'full_access'
        or public.jwt_staff_roles() ? 'principal'
        or public.jwt_staff_roles() ? 'human_resource'
        or public.jwt_staff_roles() ? 'vice_president';
  end if;

  if p_collection = 'safeguarding_cases' then
    if public.jwt_staff_roles() ? 'student_affairs'
       or public.jwt_staff_roles() ? 'vice_president'
       or public.jwt_staff_roles() ? 'principal'
       or public.jwt_staff_roles() ? 'full_access'
    then
      return true;
    end if;
    return false;
  end if;

  if p_collection in (
    'health_records',
    'counseling_records',
    'iep_plans',
    'college_guidance',
    'student_documents',
    'medication_stock',
    'sel_observations',
    'extracurricular_clubs',
    'club_memberships',
    'scholarships',
    'grievances',
    'internships',
    'dosa_meetings',
    'leadership_tasks'
  ) then
    return public.jwt_staff_roles() ? 'student_affairs'
        or public.jwt_staff_roles() ? 'vice_president'
        or public.jwt_staff_roles() ? 'principal'
        or public.jwt_staff_roles() ? 'full_access'
        or public.jwt_has_permission('manage_students');
  end if;

  if p_collection = 'mfa_enrollments' then
    return public.app_doc_username_is_self(p_data ->> 'username');
  end if;

  if p_collection in ('privacy_consents', 'data_rights_requests') then
    return public.jwt_staff_roles() ? 'principal'
        or public.jwt_staff_roles() ? 'vice_president'
        or public.jwt_staff_roles() ? 'registrar'
        or public.jwt_staff_roles() ? 'full_access'
        or public.jwt_has_permission('manage_students')
        or public.jwt_has_permission('manage_school_settings')
        or public.app_doc_username_is_self(p_data ->> 'authorUsername');
  end if;

  if p_collection = 'school_backups' then
    return public.jwt_staff_roles() ? 'principal'
        or public.jwt_staff_roles() ? 'vice_president'
        or public.jwt_staff_roles() ? 'registrar'
        or public.jwt_staff_roles() ? 'staffs'
        or public.jwt_staff_roles() ? 'full_access'
        or public.jwt_has_permission('manage_school_settings')
        or public.jwt_has_permission('view_system_health')
        or public.jwt_has_permission('manage_digital_ops');
  end if;

  if p_collection in (
    'teaching_observations',
    'academic_audits',
    'qa_surveys',
    'qa_findings',
    'action_research'
  ) then
    return public.jwt_staff_roles() ? 'quality_assurance'
        or public.jwt_staff_roles() ? 'vice_president'
        or public.jwt_staff_roles() ? 'principal'
        or public.jwt_staff_roles() ? 'full_access'
        or public.jwt_has_permission('manage_qa_findings');
  end if;

  if p_collection in (
    'payroll_profiles',
    'payroll_runs',
    'employee_registry',
    'student_password_resets',
    'mfa_policies',
    'campus_cameras',
    'institution_records',
    'assets',
    'stock_transactions',
    'student_issued_items',
    'maintenance_reports',
    'inventory_items',
    'classroom_inventory',
    'suppliers'
  ) then
    return coalesce(public.app_doc_module_editor(p_collection), false);
  end if;

  -- Assigned-class work. See-all (principal, registrar, board, ...) writes
  -- every class. A classroom teacher does not.
  if p_collection in (
    'student_registry',
    'grade_reports',
    'fees',
    'discipline_cases',
    'leave_requests',
    'student_medical',
    'transport_passenger_status',
    'transport_scans',
    'attendance_sessions',
    'homework',
    'daily_activities',
    'parent_link_requests',
    'lesson_plans',
    'exam_attempts',
    'qr_scans'
  ) then
    if public.jwt_can_read_all_school_data() then
      return true;
    end if;
    return public.app_doc_teacher_class_readable(
      p_collection, p_doc_id, p_school_id, p_data
    );
  end if;

  -- Question bank and papers hold answer keys. See-all is not enough.
  if p_collection in ('exam_questions', 'exam_papers') then
    if public.app_doc_academic_editor() then
      return true;
    end if;
    return public.app_doc_teacher_class_readable(
      p_collection, p_doc_id, p_school_id, p_data
    );
  end if;

  if p_collection in (
    'app_announcements',
    'gallery_posts',
    'calendar_events'
  ) then
    if public.jwt_staff_roles() ? 'full_access'
       or public.jwt_has_permission('send_announcements')
    then
      return true;
    end if;
    return public.app_doc_teacher_class_readable(
      p_collection, p_doc_id, p_school_id, p_data
    );
  end if;

  if p_collection = 'learning_materials' then
    if public.jwt_staff_roles() ? 'full_access'
       or public.jwt_staff_roles() ? 'librarian'
       or public.jwt_has_permission('manage_learning_materials')
       or public.jwt_has_permission('manage_material_access')
    then
      return true;
    end if;
    return public.app_doc_teacher_class_readable(
      p_collection, p_doc_id, p_school_id, p_data
    );
  end if;

  if p_collection in ('library_copies', 'library_rentals', 'material_access') then
    return public.jwt_staff_roles() ? 'full_access'
        or public.jwt_staff_roles() ? 'librarian'
        or public.jwt_has_permission('manage_learning_materials')
        or public.jwt_has_permission('manage_material_access');
  end if;

  if p_collection = 'class_timetables' then
    if public.jwt_staff_roles() ? 'full_access'
       or public.jwt_has_permission('manage_timetables')
    then
      return true;
    end if;
    return public.app_doc_teacher_class_readable(
      p_collection, p_doc_id, p_school_id, p_data
    );
  end if;

  if p_collection = 'fcm_tokens' then
    return public.app_doc_self_fcm_token(p_doc_id, p_data);
  end if;

  -- Presence trigger rewrites doc_id to the signed-in username.
  if p_collection = 'user_presence' then
    return true;
  end if;

  -- Append-only. Updates are dropped by app_documents_sensitive_fields.
  if p_collection = 'grade_audit_log' then
    return true;
  end if;

  if p_collection = 'teacher_registry' then
    return public.jwt_staff_roles() ? 'full_access'
        or public.jwt_staff_roles() ? 'human_resource'
        or public.jwt_staff_roles() ? 'hr_admin'
        or public.jwt_has_permission('manage_staff_accounts')
        or public.jwt_has_permission('assign_teachers');
  end if;

  if p_collection = 'driver_registry' then
    return public.jwt_staff_roles() ? 'full_access'
        or public.jwt_staff_roles() ? 'transport_admin'
        or public.jwt_staff_roles() ? 'transport_head'
        or public.jwt_has_permission('manage_drivers')
        or public.jwt_has_permission('manage_buses');
  end if;

  if p_collection = 'admission_applications' then
    return public.jwt_staff_roles() ? 'full_access'
        or public.jwt_staff_roles() ? 'registrar'
        or public.jwt_staff_roles() ? 'student_affairs'
        or public.jwt_has_permission('manage_students');
  end if;

  if p_collection = 'parents' then
    return public.jwt_staff_roles() ? 'full_access'
        or public.jwt_staff_roles() ? 'registrar'
        or public.jwt_staff_roles() ? 'student_affairs'
        or public.jwt_has_permission('manage_parent_links')
        or public.jwt_has_permission('manage_students');
  end if;

  if p_collection = 'campus_rooms' then
    return public.jwt_staff_roles() ? 'full_access'
        or public.jwt_has_permission('manage_campuses')
        or public.jwt_has_permission('manage_school_settings');
  end if;

  if p_collection = 'golive_signoffs' then
    return public.jwt_staff_roles() ? 'full_access'
        or public.jwt_staff_roles() ? 'principal'
        or public.jwt_has_permission('manage_digital_ops')
        or public.jwt_has_permission('manage_school_settings');
  end if;

  if p_collection in (
    'curriculum_units',
    'lesson_plan_reviews',
    'academic_meetings'
  ) then
    if public.app_doc_academic_editor() then
      return true;
    end if;
    if p_collection = 'lesson_plan_reviews' then
      return public.app_doc_username_is_self(p_data ->> 'reviewerUsername')
          or public.app_doc_username_is_self(p_data ->> 'authorUsername');
    end if;
    return false;
  end if;

  if p_collection = 'teacher_evaluations' then
    if public.app_doc_academic_editor() then
      return true;
    end if;
    return public.app_doc_username_is_self(p_data ->> 'evaluatorUsername')
        or public.app_doc_username_is_self(p_data ->> 'teacherUsername');
  end if;

  if p_collection = 'curriculum_feedback' then
    if public.app_doc_academic_editor() then
      return true;
    end if;
    return public.app_doc_username_is_self(p_data ->> 'authorUsername');
  end if;

  if p_collection = 'support_requests' then
    return public.app_doc_username_is_self(p_data ->> 'authorUsername')
        or public.jwt_staff_roles() ? 'student_affairs'
        or public.jwt_staff_roles() ? 'vice_president'
        or public.jwt_staff_roles() ? 'principal'
        or public.jwt_staff_roles() ? 'full_access'
        or public.jwt_has_permission('manage_students');
  end if;

  if p_collection = 'qa_survey_responses' then
    if public.jwt_staff_roles() ? 'quality_assurance'
       or public.jwt_staff_roles() ? 'full_access'
       or public.jwt_has_permission('manage_qa_findings')
    then
      return true;
    end if;
    return public.app_doc_username_is_self(p_data ->> 'authorUsername');
  end if;

  if p_collection = 'conversations' then
    if lower(trim(coalesce(p_data ->> 'isBroadcast', ''))) in ('true', 't', '1') then
      return public.jwt_staff_roles() ? 'full_access'
          or public.jwt_has_permission('send_announcements');
    end if;
    return public.app_doc_readable(
      p_collection, p_doc_id, p_school_id, p_data
    );
  end if;

  if p_collection = 'app_notifications' then
    if public.jwt_staff_roles() ? 'full_access'
       or public.jwt_has_permission('send_announcements')
    then
      return true;
    end if;
    if public.app_doc_username_is_self(p_data ->> 'recipientUsername') then
      return true;
    end if;
    if exists (
      select 1
      from jsonb_array_elements_text(
        coalesce(p_data -> 'recipientUsernames', '[]'::jsonb)
      ) as t(x)
      where public.app_doc_username_is_self(t.x)
    ) then
      return true;
    end if;
    if public.class_name_aliases(
         coalesce(p_data ->> 'targetClassName', p_data ->> 'className', '')
       ) && public.jwt_teacher_class_names()
    then
      return true;
    end if;
    return public.app_doc_teacher_class_readable(
      p_collection, p_doc_id, p_school_id, p_data
    );
  end if;

  return false;
end;
$$;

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

create or replace function public.app_documents_client_authz()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if coalesce(auth.jwt() ->> 'role', '') <> 'authenticated' then
    return new;
  end if;
  if not public.app_doc_client_may_write(
    new.collection, new.doc_id, new.school_id, new.data
  ) then
    perform public.app_doc_deny();
  end if;
  if tg_op = 'UPDATE'
     and not public.app_doc_client_may_write(
       old.collection, old.doc_id, old.school_id, old.data
     )
  then
    perform public.app_doc_deny();
  end if;
  return new;
end;
$$;

drop trigger if exists app_documents_aaa_client_authz on public.app_documents;
create trigger app_documents_aaa_client_authz
  before insert or update on public.app_documents
  for each row
  execute function public.app_documents_client_authz();

drop policy if exists app_documents_insert_school on public.app_documents;
create policy app_documents_insert_school on public.app_documents
  for insert to authenticated
  with check (
    public.app_doc_client_may_write(collection, doc_id, school_id, data)
  );

drop policy if exists app_documents_update_school on public.app_documents;
create policy app_documents_update_school on public.app_documents
  for update to authenticated
  using (
    public.app_doc_client_may_write(collection, doc_id, school_id, data)
  )
  with check (
    public.app_doc_client_may_write(collection, doc_id, school_id, data)
  );

-- Upsert checks the SELECT policy on the new row. Own directory rows are
-- writable above, so they must be readable too.
drop policy if exists app_documents_select_own_profile on public.app_documents;
create policy app_documents_select_own_profile on public.app_documents
  for select to authenticated
  using (
    (
      collection = 'parents'
      and public.jwt_role() = 'parent'
      and (
        public.app_doc_username_is_self(doc_id)
        or (
          (
            public.app_doc_username_is_self(data ->> 'username')
            or public.app_doc_username_is_self(data ->> 'parentUsername')
          )
          and (
            public.app_doc_username_is_self(doc_id)
            or lower(trim(coalesce(doc_id, '')))
               = lower(trim(coalesce(data ->> 'id', '')))
          )
        )
      )
    )
    or (
      collection = 'drivers'
      and public.jwt_role() = 'driver'
      and public.jwt_linked_driver_id() is not null
      and public.jwt_linked_driver_id() <> ''
      and (
        upper(trim(coalesce(doc_id, ''))) = public.jwt_linked_driver_id()
        or upper(trim(coalesce(data ->> 'driverId', '')))
           = public.jwt_linked_driver_id()
      )
    )
  );
