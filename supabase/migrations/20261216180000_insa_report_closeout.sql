-- Close the remaining INSA read gaps that a policy can close.
-- Authenticator seeds are copied off the client-readable document.
-- Parent-link rows are the school admin and the parent on that row.
-- A student reads a paid learning material only after an approved purchase.
-- The temporary-password template and the parent-link medical flag leave
-- the general document and live in admin-only rows.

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

  if p_collection in ('school_portal_secrets', 'parent_link_health_flags') then
    return role = 'admin';
  end if;

  if p_collection = 'parent_link_requests' then
    if role = 'admin' then
      return true;
    end if;
    if role = 'parent' then
      return uname <> ''
        and lower(trim(coalesce(p_data ->> 'parentUsername', ''))) = uname;
    end if;
    return false;
  end if;

  if p_collection = 'learning_materials' and role = 'student' then
    if coalesce(p_data ->> 'isFree', 'true') <> 'false' then
      return true;
    end if;
    return exists (
      select 1
      from public.app_documents purchase
      where purchase.collection = 'material_purchase_requests'
        and purchase.school_id = p_school_id
        and lower(coalesce(purchase.data ->> 'status', '')) = 'approved'
        and lower(trim(coalesce(purchase.data ->> 'materialId', '')))
          = lower(trim(coalesce(p_data ->> 'id', p_doc_id)))
        and upper(trim(coalesce(purchase.data ->> 'studentId', '')))
          = public.jwt_linked_student_id()
    );
  end if;

  return true;
end;
$$;


revoke all on function public.app_doc_vapt_select_allowed(text, text, text, jsonb)
  from public, anon;
grant execute on function public.app_doc_vapt_select_allowed(text, text, text, jsonb)
  to authenticated, service_role;

create table if not exists public.mfa_secret_store (
  school_id text not null,
  doc_id text not null,
  secret text,
  recovery_code_hashes jsonb,
  primary key (school_id, doc_id)
);
revoke all on public.mfa_secret_store from public, anon, authenticated;
grant all on public.mfa_secret_store to service_role;

create or replace function public.app_documents_vapt_field_split()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
declare
  template text;
  portal jsonb;
begin
  if tg_op = 'DELETE' then
    return old;
  end if;

  if new.collection = 'school_registry' then
    template := nullif(trim(coalesce(new.data #>> '{studentPortal,tempPasswordTemplate}', '')), '');
    if template is not null then
      insert into public.app_documents (collection, doc_id, school_id, data)
      values (
        'school_portal_secrets',
        new.doc_id,
        new.school_id,
        jsonb_build_object('tempPasswordTemplate', template)
      )
      on conflict (collection, school_id, doc_id) do update
        set data = excluded.data, updated_at = clock_timestamp();
      portal := coalesce(new.data -> 'studentPortal', '{}'::jsonb) - 'tempPasswordTemplate';
      new.data := jsonb_set(new.data, '{studentPortal}', portal, true);
    end if;
  end if;

  if new.collection = 'parent_link_requests' and new.data ? 'hasMedicalCondition' then
    insert into public.app_documents (collection, doc_id, school_id, data)
    values (
      'parent_link_health_flags',
      new.doc_id,
      new.school_id,
      jsonb_build_object(
        'hasMedicalCondition', new.data -> 'hasMedicalCondition',
        'studentId', new.data -> 'studentId'
      )
    )
    on conflict (collection, school_id, doc_id) do update
      set data = excluded.data, updated_at = clock_timestamp();
    new.data := new.data - 'hasMedicalCondition';
  end if;

  if new.collection = 'mfa_enrollments'
     and (new.data ? 'secret' or new.data ? 'recoveryCodeHashes') then
    insert into public.mfa_secret_store (school_id, doc_id, secret, recovery_code_hashes)
    values (
      new.school_id,
      new.doc_id,
      nullif(new.data ->> 'secret', ''),
      new.data -> 'recoveryCodeHashes'
    )
    on conflict (school_id, doc_id) do update
      set secret = coalesce(excluded.secret, public.mfa_secret_store.secret),
          recovery_code_hashes = coalesce(
            excluded.recovery_code_hashes,
            public.mfa_secret_store.recovery_code_hashes
          );
    new.data := new.data - 'secret' - 'recoveryCodeHashes';
  end if;

  return new;
end;
$$;

drop trigger if exists app_documents_aaa_1_vapt_field_split on public.app_documents;
create trigger app_documents_aaa_1_vapt_field_split
  before insert or update on public.app_documents
  for each row
  execute function public.app_documents_vapt_field_split();

update public.app_documents
set updated_at = clock_timestamp()
where collection = 'school_registry'
  and coalesce(data #>> '{studentPortal,tempPasswordTemplate}', '') <> '';

update public.app_documents
set updated_at = clock_timestamp()
where collection = 'parent_link_requests'
  and data ? 'hasMedicalCondition';

update public.app_documents
set updated_at = clock_timestamp()
where collection = 'mfa_enrollments'
  and (data ? 'secret' or data ? 'recoveryCodeHashes');
