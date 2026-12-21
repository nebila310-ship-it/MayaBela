-- After Reset password, drivers often log in with phone while JWT
-- linkedDriverId is empty and loginUsername on the registry still holds
-- the original username. Admin passenger lists also store transportId as
-- either BUS-* or DRV-*. Widen the bus lookup and student match so the
-- signed-in driver still sees only their own assigned riders.

create or replace function public.app_doc_driver_bus_id()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select upper(nullif(trim(d.data ->> 'busId'), ''))
  from public.app_documents d
  where d.collection = 'driver_registry'
    and d.school_id is not null
    and upper(d.school_id) = public.jwt_school_id()
    and (
      (
        public.jwt_linked_driver_id() is not null
        and (
          d.doc_id = public.jwt_linked_driver_id()
          or upper(nullif(trim(d.data ->> 'driverId'), ''))
             = public.jwt_linked_driver_id()
        )
      )
      or (
        nullif(trim(public.jwt_username()), '') is not null
        and (
          lower(nullif(trim(d.data ->> 'loginUsername'), ''))
            = lower(nullif(trim(public.jwt_username()), ''))
          or lower(nullif(trim(d.data ->> 'phone'), ''))
            = lower(nullif(trim(public.jwt_username()), ''))
          or upper(nullif(trim(d.data ->> 'driverId'), ''))
            = upper(nullif(trim(public.jwt_username()), ''))
          or d.doc_id = upper(nullif(trim(public.jwt_username()), ''))
          or (
            length(regexp_replace(coalesce(d.data ->> 'phone', ''), E'\\D', '', 'g')) >= 9
            and length(regexp_replace(coalesce(public.jwt_username(), ''), E'\\D', '', 'g')) >= 9
            and right(regexp_replace(coalesce(d.data ->> 'phone', ''), E'\\D', '', 'g'), 9)
              = right(regexp_replace(coalesce(public.jwt_username(), ''), E'\\D', '', 'g'), 9)
          )
        )
      )
    )
  order by case
    when public.jwt_linked_driver_id() is not null
      and d.doc_id = public.jwt_linked_driver_id() then 0
    when public.jwt_linked_driver_id() is not null
      and upper(nullif(trim(d.data ->> 'driverId'), ''))
        = public.jwt_linked_driver_id() then 1
    else 2
  end
  limit 1;
$$;

-- Driver id for the signed-in account: JWT claim, else registry lookup
-- by username / phone (Reset password often logs in with the phone).
create or replace function public.app_doc_resolved_driver_id()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select coalesce(
    public.jwt_linked_driver_id(),
    (
      select upper(nullif(trim(coalesce(d.data ->> 'driverId', d.doc_id)), ''))
      from public.app_documents d
      where d.collection = 'driver_registry'
        and d.school_id is not null
        and upper(d.school_id) = public.jwt_school_id()
        and public.jwt_linked_driver_id() is null
        and nullif(trim(public.jwt_username()), '') is not null
        and (
          lower(nullif(trim(d.data ->> 'loginUsername'), ''))
            = lower(nullif(trim(public.jwt_username()), ''))
          or lower(nullif(trim(d.data ->> 'phone'), ''))
            = lower(nullif(trim(public.jwt_username()), ''))
          or upper(nullif(trim(d.data ->> 'driverId'), ''))
            = upper(nullif(trim(public.jwt_username()), ''))
          or d.doc_id = upper(nullif(trim(public.jwt_username()), ''))
          or (
            length(regexp_replace(coalesce(d.data ->> 'phone', ''), E'\\D', '', 'g')) >= 9
            and length(regexp_replace(coalesce(public.jwt_username(), ''), E'\\D', '', 'g')) >= 9
            and right(regexp_replace(coalesce(d.data ->> 'phone', ''), E'\\D', '', 'g'), 9)
              = right(regexp_replace(coalesce(public.jwt_username(), ''), E'\\D', '', 'g'), 9)
          )
        )
      order by case
        when lower(nullif(trim(d.data ->> 'loginUsername'), ''))
          = lower(nullif(trim(public.jwt_username()), '')) then 0
        else 1
      end
      limit 1
    )
  );
$$;

grant execute on function public.app_doc_resolved_driver_id()
  to authenticated, service_role;

create or replace function public.app_doc_driver_may_read(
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
  me text := public.app_doc_resolved_driver_id();
  bus text := public.app_doc_driver_bus_id();
  row_driver text;
  row_bus text;
begin
  if public.jwt_role() is distinct from 'driver' then
    return true;
  end if;

  if p_collection not in (
    'student_registry',
    'transport_scans',
    'transport_passenger_status',
    'bus_live_positions'
  ) then
    return true;
  end if;

  row_driver := upper(nullif(trim(coalesce(p_data ->> 'driverId', '')), ''));
  row_bus := upper(nullif(trim(coalesce(
    p_data ->> 'transportId',
    p_data ->> 'busId',
    ''
  )), ''));

  if p_collection = 'student_registry' then
    return (bus is not null and row_bus = bus)
        or (me is not null and row_driver = me)
        or (me is not null and row_bus = me)
        or (bus is not null and row_driver = bus);
  end if;

  if me is not null and row_driver = me then
    return true;
  end if;
  if bus is not null and row_bus = bus then
    return true;
  end if;
  return false;
end;
$$;
