-- Business OS initial relational core. Apply with Supabase CLI migrations.
-- All timestamps are timestamptz; store UTC instants and render in tenant timezone.

create extension if not exists pgcrypto;

create table public.tenants (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 2 and 120),
  slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{1,62}$'),
  timezone text not null default 'Africa/Casablanca',
  max_concurrent_clients integer not null default 2 check (max_concurrent_clients between 1 and 20),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.memberships (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null check (role in ('owner','manager','staff')),
  status text not null default 'active' check (status in ('invited','active','suspended')),
  created_at timestamptz not null default now(),
  unique (tenant_id, user_id),
  unique (tenant_id, id)
);

create table public.services (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  name text not null check (length(trim(name)) between 1 and 120),
  description text,
  price_amount numeric(12,2) not null default 0 check (price_amount >= 0),
  price_type text not null default 'fixed' check (price_type in ('fixed','starting_at','quote')),
  duration_minutes integer not null default 60 check (duration_minutes between 5 and 720),
  is_protein boolean not null default false,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (tenant_id, id),
  check (not is_protein or duration_minutes between 120 and 240)
);

create table public.staff (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  display_name text not null check (length(trim(display_name)) between 1 and 120),
  membership_id uuid,
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (tenant_id, id),
  unique (tenant_id, membership_id),
  foreign key (tenant_id, membership_id)
    references public.memberships(tenant_id, id) on delete restrict
);

create table public.staff_skills (
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  staff_id uuid not null,
  service_id uuid not null,
  created_at timestamptz not null default now(),
  primary key (tenant_id, staff_id, service_id),
  foreign key (tenant_id, staff_id) references public.staff(tenant_id, id) on delete cascade,
  foreign key (tenant_id, service_id) references public.services(tenant_id, id) on delete cascade
);

create table public.customers (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  full_name text not null check (length(trim(full_name)) between 1 and 160),
  phone_e164 text,
  email text,
  notes text,
  marketing_consent boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (tenant_id, id)
);
create index customers_tenant_phone_idx on public.customers(tenant_id, phone_e164);

create table public.appointments (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  customer_id uuid not null,
  service_id uuid not null,
  staff_id uuid not null,
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  status text not null default 'pending'
    check (status in ('pending','confirmed','in_progress','completed','cancelled','no_show')),
  price_amount numeric(12,2) not null check (price_amount >= 0),
  price_note text,
  customer_note text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (tenant_id, id),
  foreign key (tenant_id, customer_id) references public.customers(tenant_id, id),
  foreign key (tenant_id, service_id) references public.services(tenant_id, id),
  foreign key (tenant_id, staff_id) references public.staff(tenant_id, id),
  check (ends_at > starts_at)
);
create index appointments_tenant_start_idx on public.appointments(tenant_id, starts_at);
create index appointments_staff_time_idx on public.appointments(tenant_id, staff_id, starts_at, ends_at)
  where status in ('pending','confirmed','in_progress');

create table public.audit_events (
  id bigint generated always as identity primary key,
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  actor_user_id uuid references auth.users(id) on delete set null,
  action text not null check (length(action) between 1 and 120),
  entity_type text not null check (length(entity_type) between 1 and 80),
  entity_id uuid,
  reason text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);
create index audit_events_tenant_created_idx on public.audit_events(tenant_id, created_at desc);

-- SECURITY DEFINER helpers are owned by the migration role and use a fixed search_path.
create or replace function public.has_tenant_access(target_tenant uuid)
returns boolean
language sql stable security definer
set search_path = public, auth, pg_temp
as $$
  select exists (
    select 1 from public.memberships m
    where m.tenant_id = target_tenant
      and m.user_id = auth.uid()
      and m.status = 'active'
  );
$$;

create or replace function public.has_tenant_role(target_tenant uuid, allowed_roles text[])
returns boolean
language sql stable security definer
set search_path = public, auth, pg_temp
as $$
  select exists (
    select 1 from public.memberships m
    where m.tenant_id = target_tenant
      and m.user_id = auth.uid()
      and m.status = 'active'
      and m.role = any(allowed_roles)
  );
$$;

-- Serialize booking writes per tenant, then validate overlap and the salon-wide protein invariant.
create or replace function public.validate_appointment_booking()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
declare
  target_service public.services%rowtype;
  salon_capacity integer;
  overlapping_count integer;
begin
  if new.status not in ('pending','confirmed','in_progress') then
    return new;
  end if;

  perform pg_advisory_xact_lock(hashtextextended(new.tenant_id::text, 0));

  select * into target_service
  from public.services
  where tenant_id = new.tenant_id and id = new.service_id and is_active = true;

  if not found then
    raise exception 'SERVICE_NOT_AVAILABLE' using errcode = 'P0001';
  end if;

  if target_service.is_protein then
    if extract(epoch from (new.ends_at - new.starts_at)) not between 7200 and 14400 then
      raise exception 'PROTEIN_DURATION_INVALID' using errcode = 'P0001';
    end if;

    if exists (
      select 1
      from public.appointments a
      join public.services s
        on s.tenant_id = a.tenant_id and s.id = a.service_id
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

create trigger appointments_validate_booking
before insert or update of tenant_id, customer_id, service_id, staff_id, starts_at, ends_at, status
on public.appointments
for each row execute function public.validate_appointment_booking();

create or replace function public.prevent_audit_mutation()
returns trigger
language plpgsql
set search_path = public, pg_temp
as $$
begin
  raise exception 'AUDIT_EVENTS_ARE_APPEND_ONLY' using errcode = 'P0001';
end;
$$;
create trigger audit_events_immutable
before update or delete on public.audit_events
for each row execute function public.prevent_audit_mutation();

-- Tenant isolation: membership is checked server-side from auth.uid(), never a client tenant claim.
alter table public.tenants enable row level security;
alter table public.memberships enable row level security;
alter table public.services enable row level security;
alter table public.staff enable row level security;
alter table public.staff_skills enable row level security;
alter table public.customers enable row level security;
alter table public.appointments enable row level security;
alter table public.audit_events enable row level security;

alter table public.tenants force row level security;
alter table public.memberships force row level security;
alter table public.services force row level security;
alter table public.staff force row level security;
alter table public.staff_skills force row level security;
alter table public.customers force row level security;
alter table public.appointments force row level security;
alter table public.audit_events force row level security;

create policy tenants_member_read on public.tenants
for select to authenticated using (public.has_tenant_access(id));
create policy tenants_owner_update on public.tenants
for update to authenticated using (public.has_tenant_role(id, array['owner']))
with check (public.has_tenant_role(id, array['owner']));

create policy memberships_member_read on public.memberships
for select to authenticated using (public.has_tenant_access(tenant_id));
create policy memberships_owner_manage on public.memberships
for all to authenticated using (public.has_tenant_role(tenant_id, array['owner']))
with check (public.has_tenant_role(tenant_id, array['owner']));

create policy services_member_read on public.services
for select to authenticated using (public.has_tenant_access(tenant_id));
create policy services_manager_write on public.services
for all to authenticated using (public.has_tenant_role(tenant_id, array['owner','manager']))
with check (public.has_tenant_role(tenant_id, array['owner','manager']));

create policy staff_member_read on public.staff
for select to authenticated using (public.has_tenant_access(tenant_id));
create policy staff_manager_write on public.staff
for all to authenticated using (public.has_tenant_role(tenant_id, array['owner','manager']))
with check (public.has_tenant_role(tenant_id, array['owner','manager']));

create policy staff_skills_member_read on public.staff_skills
for select to authenticated using (public.has_tenant_access(tenant_id));
create policy staff_skills_manager_write on public.staff_skills
for all to authenticated using (public.has_tenant_role(tenant_id, array['owner','manager']))
with check (public.has_tenant_role(tenant_id, array['owner','manager']));

create policy customers_member_access on public.customers
for all to authenticated using (public.has_tenant_access(tenant_id))
with check (public.has_tenant_access(tenant_id));

create policy appointments_member_access on public.appointments
for all to authenticated using (public.has_tenant_access(tenant_id))
with check (public.has_tenant_access(tenant_id));

create policy audit_member_read on public.audit_events
for select to authenticated using (public.has_tenant_access(tenant_id));
create policy audit_member_insert on public.audit_events
for insert to authenticated with check (
  public.has_tenant_access(tenant_id)
  and (actor_user_id is null or actor_user_id = auth.uid())
);

-- Supabase client roles need explicit table privileges in addition to RLS policies.
grant usage on schema public to authenticated;
grant select, update on public.tenants to authenticated;
grant select, insert, update, delete on public.memberships, public.services, public.staff,
  public.staff_skills, public.customers, public.appointments to authenticated;
grant select, insert on public.audit_events to authenticated;
grant usage, select on sequence public.audit_events_id_seq to authenticated;
grant execute on function public.has_tenant_access(uuid) to authenticated;
grant execute on function public.has_tenant_role(uuid, text[]) to authenticated;

-- Safe first-tenant bootstrap: the caller can only create a tenant for their own Auth identity.
create or replace function public.create_tenant_for_current_user(p_name text, p_slug text)
returns uuid
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare new_tenant_id uuid;
begin
  if auth.uid() is null then
    raise exception 'AUTHENTICATION_REQUIRED' using errcode = '42501';
  end if;
  if length(trim(coalesce(p_name, ''))) not between 2 and 120 then
    raise exception 'INVALID_TENANT_NAME' using errcode = '22023';
  end if;
  if p_slug !~ '^[a-z0-9][a-z0-9-]{1,62}$' then
    raise exception 'INVALID_TENANT_SLUG' using errcode = '22023';
  end if;

  insert into public.tenants(name, slug)
  values (trim(p_name), p_slug)
  returning id into new_tenant_id;

  insert into public.memberships(tenant_id, user_id, role, status)
  values (new_tenant_id, auth.uid(), 'owner', 'active');

  return new_tenant_id;
end;
$$;
revoke all on function public.create_tenant_for_current_user(text, text) from public;
grant execute on function public.create_tenant_for_current_user(text, text) to authenticated;
