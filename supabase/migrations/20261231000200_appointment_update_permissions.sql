-- Enforce appointment update permissions even inside SECURITY DEFINER RPCs.
-- Owners/managers may manage all bookings. Staff may only use the dedicated
-- completion command for a booking assigned to their linked staff profile.
create or replace function public.guard_appointment_update_permissions()
returns trigger
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare
  actor uuid := auth.uid();
  actor_role text;
  actor_staff_id uuid;
begin
  if actor is null then
    raise exception 'AUTHENTICATION_REQUIRED' using errcode = '42501';
  end if;

  select m.role, s.id
    into actor_role, actor_staff_id
  from public.memberships m
  left join public.staff s
    on s.tenant_id = m.tenant_id
   and s.membership_id = m.id
   and s.is_active = true
  where m.tenant_id = old.tenant_id
    and m.user_id = actor
    and m.status = 'active';

  if actor_role is null then
    raise exception 'TENANT_ACCESS_DENIED' using errcode = '42501';
  end if;

  if actor_role in ('owner','manager') then
    return new;
  end if;

  if actor_role = 'staff'
     and actor_staff_id = old.staff_id
     and new.tenant_id = old.tenant_id
     and new.customer_id = old.customer_id
     and new.service_id = old.service_id
     and new.staff_id = old.staff_id
     and new.starts_at = old.starts_at
     and new.ends_at = old.ends_at
     and new.price_amount = old.price_amount
     and new.price_note is not distinct from old.price_note
     and new.customer_note is not distinct from old.customer_note
     and new.status = 'completed'
     and old.status in ('pending','confirmed','in_progress') then
    return new;
  end if;

  raise exception 'STAFF_BOOKING_UPDATE_FORBIDDEN' using errcode = '42501';
end;
$$;

drop trigger if exists appointments_authorize_update on public.appointments;
create trigger appointments_authorize_update
before update on public.appointments
for each row execute function public.guard_appointment_update_permissions();
