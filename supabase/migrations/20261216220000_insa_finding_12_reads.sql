-- Finding 12. The tester read teacher_evaluations as a teacher and
-- academic_audits as a student and as a teacher. exam_questions for a
-- student is already closed by app_documents_insa_read_scope.
-- Additive only. Does not replace app_doc_readable.

drop policy if exists app_documents_insa_admin_reads on public.app_documents;
create policy app_documents_insa_admin_reads on public.app_documents
  as restrictive
  for select to authenticated
  using (
    (
      collection is distinct from 'teacher_evaluations'
      or coalesce(public.jwt_role(), '') = 'admin'
      or (
        coalesce(public.jwt_role(), '') = 'teacher'
        and (
          public.jwt_staff_roles() ? 'vice_president'
          or public.jwt_staff_roles() ? 'section_director'
          or public.jwt_staff_roles() ? 'full_access'
          or public.jwt_staff_roles() ? 'principal'
          or lower(trim(coalesce(data ->> 'evaluatorUsername', '')))
             = lower(trim(coalesce(public.jwt_username(), '')))
          or lower(trim(coalesce(data ->> 'teacherUsername', '')))
             = lower(trim(coalesce(public.jwt_username(), '')))
          or upper(trim(coalesce(data ->> 'teacherId', '')))
             = upper(trim(coalesce(public.jwt_username(), '')))
        )
      )
    )
    and (
      collection is distinct from 'academic_audits'
      or coalesce(public.jwt_role(), '') = 'admin'
      or (
        coalesce(public.jwt_role(), '') = 'teacher'
        and (
          public.jwt_staff_roles() ? 'quality_assurance'
          or public.jwt_staff_roles() ? 'vice_president'
          or public.jwt_staff_roles() ? 'principal'
          or public.jwt_staff_roles() ? 'full_access'
          or public.jwt_has_permission('manage_qa_findings')
        )
      )
    )
  );
