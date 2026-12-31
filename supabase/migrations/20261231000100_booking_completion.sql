-- Explicit appointment completion command.
-- Staff may complete only appointments assigned to their linked staff profile.
-- Owners and managers may complete any appointment in their tenant.

create or replace function public.complete_booking(
  p_tenant_id uuid,
  p_appointment_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare
  actor uuid := auth.uid();
  booking public.appointments%rowtype;
  actor_role text;
  actor_staff_id uuid;
begin
  if actor is null then
    raise exception 'AUTHENTICATION_REQUIRED' using errcode = '42501';
  end if;

  select role into actor_role
  from public.memberships
  where tenant_id = p_tenant_id
    and user_id = actor
    and status = 'active';

  if actor_role is null then
    raise exception 'TENANT_ACCESS_DENIED' using errcode = '42501';
  end if;

  select * into booking
  from public.appointments
  where tenant_id = p_tenant_id and id = p_appointment_id
  for update;

  if not found then
    raise exception 'BOOKING_NOT_FOUND' using errcode = 'P0001';
  end if;

  if booking.status not in ('pending','confirmed','in_progress') then
    raise exception 'BOOKING_NOT_COMPLETABLE' using errcode = 'P0001';
  end if;

  if actor_role = 'staff' then
    select id into actor_staff_id
    from public.staff
    where tenant_id = p_tenant_id
      and membership_id = (
        select id from public.memberships
        where tenant_id = p_tenant_id and user_id = actor and status = 'active'
      )
      and is_active = true;

    if actor_staff_id is null or actor_staff_id <> booking.staff_id then
      raise exception 'STAFF_CAN_ONLY_COMPLETE_ASSIGNED_BOOKINGS' using errcode = '42501';
    end if;
  elsif actor_role not in ('owner','manager') then
    raise exception 'ROLE_CANNOT_COMPLETE_BOOKINGS' using errcode = '42501';
  end if;

  update public.appointments
  set status = 'completed', updated_at = now()
  where tenant_id = p_tenant_id and id = p_appointment_id;

  insert into public.audit_events(
    tenant_id, actor_user_id, action, entity_type, entity_id, metadata
  ) values (
    p_tenant_id, actor, 'booking.completed', 'appointment', p_appointment_id,
    jsonb_build_object('previous_status', booking.status, 'staff_id', booking.staff_id)
  );

  return p_appointment_id;
end;
$$;

revoke all on function public.complete_booking(uuid, uuid) from public;
grant execute on function public.complete_booking(uuid, uuid) to authenticated;
