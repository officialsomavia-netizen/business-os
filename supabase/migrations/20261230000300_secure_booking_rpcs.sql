-- Trusted booking commands. Clients cannot write appointment rows directly.
-- All booking inputs are revalidated here; the trigger remains the final invariant guard.

create or replace function public.create_booking(
  p_tenant_id uuid,
  p_customer_id uuid,
  p_service_id uuid,
  p_staff_id uuid,
  p_starts_at timestamptz,
  p_protein_duration_minutes integer default null,
  p_price_quote numeric default null,
  p_customer_note text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare
  actor uuid := auth.uid();
  svc public.services%rowtype;
  tenant_timezone text;
  duration integer;
  final_price numeric(12,2);
  booking_id uuid;
begin
  if actor is null then
    raise exception 'AUTHENTICATION_REQUIRED' using errcode = '42501';
  end if;
  if not public.has_tenant_access(p_tenant_id) then
    raise exception 'TENANT_ACCESS_DENIED' using errcode = '42501';
  end if;

  select * into svc from public.services
  where tenant_id = p_tenant_id and id = p_service_id and is_active;
  if not found then
    raise exception 'SERVICE_NOT_AVAILABLE' using errcode = 'P0001';
  end if;

  if svc.is_protein then
    if p_protein_duration_minutes is null
       or p_protein_duration_minutes not between 120 and 240 then
      raise exception 'PROTEIN_DURATION_INVALID' using errcode = 'P0001';
    end if;
    duration := p_protein_duration_minutes;
  else
    if p_protein_duration_minutes is not null then
      raise exception 'DURATION_OVERRIDE_NOT_ALLOWED' using errcode = 'P0001';
    end if;
    duration := svc.duration_minutes;
  end if;

  if svc.price_type = 'fixed' then
    if p_price_quote is not null then
      raise exception 'FIXED_PRICE_CANNOT_BE_OVERRIDDEN' using errcode = 'P0001';
    end if;
    final_price := svc.price_amount;
  else
    if p_price_quote is null or p_price_quote < 0 then
      raise exception 'PRICE_QUOTE_REQUIRED' using errcode = 'P0001';
    end if;
    if svc.price_type = 'starting_at' and p_price_quote < svc.price_amount then
      raise exception 'PRICE_BELOW_STARTING_AMOUNT' using errcode = 'P0001';
    end if;
    if not public.has_tenant_role(p_tenant_id, array['owner','manager']) then
      raise exception 'PRICE_OVERRIDE_REQUIRES_MANAGER' using errcode = '42501';
    end if;
    final_price := p_price_quote;
  end if;

  insert into public.appointments(
    tenant_id, customer_id, service_id, staff_id, starts_at, ends_at,
    status, price_amount, created_by, customer_note
  ) values (
    p_tenant_id, p_customer_id, p_service_id, p_staff_id, p_starts_at,
    p_starts_at + make_interval(mins => duration),
    'pending', final_price, actor, p_customer_note
  ) returning id into booking_id;

  insert into public.audit_events(
    tenant_id, actor_user_id, action, entity_type, entity_id, metadata
  ) values (
    p_tenant_id, actor, 'booking.created', 'appointment', booking_id,
    jsonb_build_object('service_id', p_service_id, 'staff_id', p_staff_id,
                       'starts_at', p_starts_at, 'duration_minutes', duration,
                       'price_amount', final_price)
  );
  return booking_id;
end;
$$;

create or replace function public.reschedule_booking(
  p_tenant_id uuid,
  p_appointment_id uuid,
  p_new_starts_at timestamptz,
  p_new_staff_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare
  actor uuid := auth.uid();
  booking public.appointments%rowtype;
  next_staff uuid;
begin
  if actor is null then
    raise exception 'AUTHENTICATION_REQUIRED' using errcode = '42501';
  end if;
  if not public.has_tenant_access(p_tenant_id) then
    raise exception 'TENANT_ACCESS_DENIED' using errcode = '42501';
  end if;

  select * into booking from public.appointments
  where tenant_id = p_tenant_id and id = p_appointment_id
  for update;
  if not found then
    raise exception 'BOOKING_NOT_FOUND' using errcode = 'P0001';
  end if;
  if booking.status in ('cancelled','completed','no_show') then
    raise exception 'BOOKING_NOT_RESCHEDULABLE' using errcode = 'P0001';
  end if;

  next_staff := coalesce(p_new_staff_id, booking.staff_id);
  update public.appointments
  set starts_at = p_new_starts_at,
      ends_at = p_new_starts_at + (booking.ends_at - booking.starts_at),
      staff_id = next_staff,
      updated_at = now()
  where tenant_id = p_tenant_id and id = p_appointment_id;

  insert into public.audit_events(
    tenant_id, actor_user_id, action, entity_type, entity_id, metadata
  ) values (
    p_tenant_id, actor, 'booking.rescheduled', 'appointment', p_appointment_id,
    jsonb_build_object('old_starts_at', booking.starts_at,
                       'new_starts_at', p_new_starts_at,
                       'old_staff_id', booking.staff_id,
                       'new_staff_id', next_staff)
  );
  return p_appointment_id;
end;
$$;

create or replace function public.cancel_booking(
  p_tenant_id uuid,
  p_appointment_id uuid,
  p_reason text default null
)
returns uuid
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare
  actor uuid := auth.uid();
  booking public.appointments%rowtype;
begin
  if actor is null then
    raise exception 'AUTHENTICATION_REQUIRED' using errcode = '42501';
  end if;
  if not public.has_tenant_access(p_tenant_id) then
    raise exception 'TENANT_ACCESS_DENIED' using errcode = '42501';
  end if;

  select * into booking from public.appointments
  where tenant_id = p_tenant_id and id = p_appointment_id
  for update;
  if not found then
    raise exception 'BOOKING_NOT_FOUND' using errcode = 'P0001';
  end if;
  if booking.status in ('cancelled','completed','no_show') then
    raise exception 'BOOKING_NOT_CANCELLABLE' using errcode = 'P0001';
  end if;

  update public.appointments
  set status = 'cancelled', updated_at = now()
  where tenant_id = p_tenant_id and id = p_appointment_id;

  insert into public.audit_events(
    tenant_id, actor_user_id, action, entity_type, entity_id, reason, metadata
  ) values (
    p_tenant_id, actor, 'booking.cancelled', 'appointment', p_appointment_id,
    nullif(trim(p_reason), ''),
    jsonb_build_object('previous_status', booking.status)
  );
  return p_appointment_id;
end;
$$;

-- Ordinary services always use their configured duration. Protein is the only
-- service allowed a bounded duration selected by the trusted booking command.
create or replace function public.validate_appointment_booking()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
declare
  target_service public.services%rowtype;
  salon_capacity integer;
  overlapping_count integer;
  salon_timezone text;
  local_start timestamp;
  local_end timestamp;
  day_num integer;
  opening public.business_hours%rowtype;
begin
  if new.status not in ('pending','confirmed','in_progress') then
    return new;
  end if;

  perform pg_advisory_xact_lock(hashtextextended(new.tenant_id::text, 0));

  select * into target_service from public.services
  where tenant_id = new.tenant_id and id = new.service_id and is_active = true;
  if not found then
    raise exception 'SERVICE_NOT_AVAILABLE' using errcode = 'P0001';
  end if;

  if not target_service.is_protein
     and new.ends_at <> new.starts_at + make_interval(mins => target_service.duration_minutes) then
    raise exception 'SERVICE_DURATION_MISMATCH' using errcode = 'P0001';
  end if;

  if not exists (
    select 1 from public.staff
    where tenant_id = new.tenant_id and id = new.staff_id and is_active = true
  ) then
    raise exception 'STAFF_NOT_AVAILABLE' using errcode = 'P0001';
  end if;

  if exists (
    select 1 from public.staff_skills
    where tenant_id = new.tenant_id and service_id = new.service_id
  ) and not exists (
    select 1 from public.staff_skills
    where tenant_id = new.tenant_id and service_id = new.service_id and staff_id = new.staff_id
  ) then
    raise exception 'STAFF_NOT_QUALIFIED' using errcode = 'P0001';
  end if;

  select timezone into salon_timezone from public.tenants where id = new.tenant_id;
  local_start := new.starts_at at time zone coalesce(salon_timezone, 'Africa/Casablanca');
  local_end := new.ends_at at time zone coalesce(salon_timezone, 'Africa/Casablanca');
  day_num := extract(dow from local_start)::integer;

  select * into opening from public.business_hours
  where tenant_id = new.tenant_id and weekday = day_num;
  if not found then
    raise exception 'BUSINESS_HOURS_NOT_CONFIGURED' using errcode = 'P0001';
  end if;
  if opening.is_closed then
    raise exception 'BUSINESS_CLOSED' using errcode = 'P0001';
  end if;
  if local_start::date <> local_end::date
     or local_start::time < opening.opens_at
     or local_end::time > opening.closes_at then
    raise exception 'OUTSIDE_OPENING_HOURS' using errcode = 'P0001';
  end if;

  if target_service.is_protein then
    if extract(epoch from (new.ends_at - new.starts_at)) not between 7200 and 14400 then
      raise exception 'PROTEIN_DURATION_INVALID' using errcode = 'P0001';
    end if;
    if exists (
      select 1 from public.appointments a
      join public.services s on s.tenant_id = a.tenant_id and s.id = a.service_id
      where a.tenant_id = new.tenant_id and a.id is distinct from new.id
        and a.status in ('pending','confirmed','in_progress')
        and s.is_protein = true
        and abs(extract(epoch from (a.starts_at - new.starts_at))) < 21600
    ) then
      raise exception 'PROTEIN_START_GAP_VIOLATION' using errcode = 'P0001';
    end if;
  end if;

  if exists (
    select 1 from public.appointments a
    where a.tenant_id = new.tenant_id and a.id is distinct from new.id
      and a.staff_id = new.staff_id
      and a.status in ('pending','confirmed','in_progress')
      and a.starts_at < new.ends_at and a.ends_at > new.starts_at
  ) then
    raise exception 'STAFF_TIME_CONFLICT' using errcode = 'P0001';
  end if;

  select max_concurrent_clients into salon_capacity
  from public.tenants where id = new.tenant_id;
  select count(*) into overlapping_count from public.appointments a
  where a.tenant_id = new.tenant_id and a.id is distinct from new.id
    and a.status in ('pending','confirmed','in_progress')
    and a.starts_at < new.ends_at and a.ends_at > new.starts_at;
  if overlapping_count >= coalesce(salon_capacity, 1) then
    raise exception 'SALON_CAPACITY_EXCEEDED' using errcode = 'P0001';
  end if;

  return new;
end;
$$;

-- RLS is still enabled, but clients must use the validated RPC surface.
revoke insert, update, delete on public.appointments from authenticated;
revoke insert on public.audit_events from authenticated;
revoke all on function public.create_booking(uuid, uuid, uuid, uuid, timestamptz, integer, numeric, text) from public;
revoke all on function public.reschedule_booking(uuid, uuid, timestamptz, uuid) from public;
revoke all on function public.cancel_booking(uuid, uuid, text) from public;
grant execute on function public.create_booking(uuid, uuid, uuid, uuid, timestamptz, integer, numeric, text) to authenticated;
grant execute on function public.reschedule_booking(uuid, uuid, timestamptz, uuid) to authenticated;
grant execute on function public.cancel_booking(uuid, uuid, text) to authenticated;
