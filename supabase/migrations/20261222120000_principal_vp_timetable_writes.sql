-- Principal and Vice Principal may write every class timetable.
-- Homeroom teachers still save only assigned-class rows via
-- app_doc_teacher_class_readable.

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
       or public.jwt_staff_roles() ? 'principal'
       or public.jwt_staff_roles() ? 'vice_president'
       or public.jwt_staff_roles() ? 'vice_principal'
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
