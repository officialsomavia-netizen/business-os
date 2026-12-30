-- Business hours and staff qualification checks for appointment writes.
create table public.business_hours (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  weekday smallint not null check (weekday between 0 and 6),
  opens_at time,
  closes_at time,
  is_closed boolean not null default false,
  unique (tenant_id, weekday),
  check (
    (is_closed and opens_at is null and closes_at is null)
    or
    (not is_closed and opens_at is not null and closes_at is not null and opens_at < closes_at)
  )
);

alter table public.business_hours enable row level security;
alter table public.business_hours force row level security;
create policy business_hours_member_read on public.business_hours
for select to authenticated using (public.has_tenant_access(tenant_id));
create policy business_hours_manager_write on public.business_hours
for all to authenticated using (public.has_tenant_role(tenant_id, array['owner','manager']))
with check (public.has_tenant_role(tenant_id, array['owner','manager']));
grant select, insert, update, delete on public.business_hours to authenticated;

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

  -- Serialize every active booking write for a tenant. This protects capacity and protein rules
  -- against two concurrent requests observing the same pre-insert state.
  perform pg_advisory_xact_lock(hashtextextended(new.tenant_id::text, 0));

  select * into target_service
  from public.services
  where tenant_id = new.tenant_id and id = new.service_id and is_active = true;
  if not found then
    raise exception 'SERVICE_NOT_AVAILABLE' using errcode = 'P0001';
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
    where tenant_id = new.tenant_id
      and service_id = new.service_id
      and staff_id = new.staff_id
  ) then
    raise exception 'STAFF_NOT_QUALIFIED' using errcode = 'P0001';
  end if;

  select timezone into salon_timezone
  from public.tenants where id = new.tenant_id;
  local_start := new.starts_at at time zone coalesce(salon_timezone, 'Africa/Casablanca');
  local_end := new.ends_at at time zone coalesce(salon_timezone, 'Africa/Casablanca');
  day_num := extract(dow from local_start)::integer;

  select * into opening
  from public.business_hours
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
      select 1
      from public.appointments a
      join public.services s on s.tenant_id = a.tenant_id and s.id = a.service_id
      where a.tenant_id = new.tenant_id
        and a.id is distinct from new.id
        and a.status in ('pending','confirmed','in_progress')
        and s.is_protein = true
        and abs(extract(epoch from (a.starts_at - new.starts_at))) < 21600
    ) then
      raise exception 'PROTEIN_START_GAP_VIOLATION' using errcode = 'P0001';
    end if;
  end if;

  if exists (
    select 1 from public.appointments a
    where a.tenant_id = new.tenant_id
      and a.id is distinct from new.id
      and a.staff_id = new.staff_id
      and a.status in ('pending','confirmed','in_progress')
      and a.starts_at < new.ends_at
      and a.ends_at > new.starts_at
  ) then
    raise exception 'STAFF_TIME_CONFLICT' using errcode = 'P0001';
  end if;

  select max_concurrent_clients into salon_capacity
  from public.tenants where id = new.tenant_id;

  select count(*) into overlapping_count
  from public.appointments a
  where a.tenant_id = new.tenant_id
    and a.id is distinct from new.id
    and a.status in ('pending','confirmed','in_progress')
    and a.starts_at < new.ends_at
    and a.ends_at > new.starts_at;

  if overlapping_count >= coalesce(salon_capacity, 1) then
    raise exception 'SALON_CAPACITY_EXCEEDED' using errcode = 'P0001';
  end if;

  return new;
end;
$$;
