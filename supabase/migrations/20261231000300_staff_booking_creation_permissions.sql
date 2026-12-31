-- Staff may create bookings only for their own linked staff profile.
create or replace function public.guard_appointment_insert_permissions()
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
  where m.tenant_id = new.tenant_id
    and m.user_id = actor
    and m.status = 'active';

  if actor_role is null then
    raise exception 'TENANT_ACCESS_DENIED' using errcode = '42501';
  end if;

  if actor_role in ('owner','manager') then
    return new;
  end if;

  if actor_role = 'staff' and actor_staff_id = new.staff_id then
    return new;
  end if;

  raise exception 'STAFF_CAN_ONLY_CREATE_OWN_BOOKINGS' using errcode = '42501';
end;
$$;

drop trigger if exists appointments_authorize_insert on public.appointments;
create trigger appointments_authorize_insert
before insert on public.appointments
for each row execute function public.guard_appointment_insert_permissions();
