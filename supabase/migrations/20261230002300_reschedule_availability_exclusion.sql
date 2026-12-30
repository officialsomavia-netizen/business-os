-- Authoritative availability query shared by the calendar and AI tools.
drop function public.get_available_slots(uuid,uuid,date,uuid,integer,integer);
create function public.get_available_slots(
 p_tenant_id uuid,p_service_id uuid,p_date date,p_staff_id uuid default null,
 p_protein_duration_minutes integer default null,p_interval_minutes integer default 30,
 p_exclude_appointment_id uuid default null
)
returns table(starts_at timestamptz,ends_at timestamptz,staff_id uuid,staff_name text)
language plpgsql
stable
security definer
set search_path=public,auth,pg_temp
as $$
declare svc public.services%rowtype; opening public.business_hours%rowtype;
 salon_timezone text; duration integer; salon_capacity integer;
 local_open timestamptz; local_close timestamptz;
begin
 if auth.uid() is not null then
  if not public.has_tenant_access(p_tenant_id) then raise exception 'TENANT_ACCESS_DENIED' using errcode='42501'; end if;
 elsif coalesce(current_setting('request.jwt.claim.role',true),'')<>'service_role' then
  raise exception 'TENANT_ACCESS_DENIED' using errcode='42501';
 end if;
 if p_interval_minutes is null or p_interval_minutes not between 5 and 120 then raise exception 'INVALID_SLOT_INTERVAL' using errcode='22023'; end if;
 select * into svc from public.services where tenant_id=p_tenant_id and id=p_service_id and is_active;
 if not found then raise exception 'SERVICE_NOT_AVAILABLE' using errcode='P0001'; end if;
 if svc.is_protein then
  if p_protein_duration_minutes is null or p_protein_duration_minutes not between 120 and 240 then raise exception 'PROTEIN_DURATION_INVALID' using errcode='P0001'; end if;
  duration:=p_protein_duration_minutes;
 else
  if p_protein_duration_minutes is not null then raise exception 'DURATION_OVERRIDE_NOT_ALLOWED' using errcode='P0001'; end if;
  duration:=svc.duration_minutes;
 end if;
 select timezone,max_concurrent_clients into salon_timezone,salon_capacity
 from public.tenants where id=p_tenant_id;
 select * into opening from public.business_hours
 where tenant_id=p_tenant_id and weekday=extract(dow from p_date)::integer;
 if not found then raise exception 'BUSINESS_HOURS_NOT_CONFIGURED' using errcode='P0001'; end if;
 if opening.is_closed then return; end if;
 local_open:=(p_date+opening.opens_at) at time zone coalesce(salon_timezone,'Africa/Casablanca');
 local_close:=(p_date+opening.closes_at) at time zone coalesce(salon_timezone,'Africa/Casablanca');

 return query
 select slots.slot,slots.slot+make_interval(mins=>duration),st.id,st.display_name
 from generate_series(local_open,local_close-make_interval(mins=>duration),make_interval(mins=>p_interval_minutes)) as slots(slot)
 cross join public.staff st
 where st.tenant_id=p_tenant_id and st.is_active
   and (p_staff_id is null or st.id=p_staff_id)
   and (
     not exists(select 1 from public.staff_skills sk where sk.tenant_id=p_tenant_id and sk.service_id=p_service_id)
     or exists(select 1 from public.staff_skills sk where sk.tenant_id=p_tenant_id and sk.service_id=p_service_id and sk.staff_id=st.id)
   )
   and slots.slot>now()
   and not exists(
     select 1 from public.appointments a
     where a.tenant_id=p_tenant_id and a.id is distinct from p_exclude_appointment_id and a.staff_id=st.id
       and a.status in ('pending','confirmed','in_progress')
       and a.starts_at<slots.slot+make_interval(mins=>duration)
       and a.ends_at>slots.slot
   )
   and (
     select count(*) from public.appointments a
     where a.tenant_id=p_tenant_id and a.id is distinct from p_exclude_appointment_id and a.status in ('pending','confirmed','in_progress')
       and a.starts_at<slots.slot+make_interval(mins=>duration)
       and a.ends_at>slots.slot
   )<coalesce(salon_capacity,1)
   and (
     not svc.is_protein or not exists(
       select 1 from public.appointments a
       join public.services ps on ps.tenant_id=a.tenant_id and ps.id=a.service_id
       where a.tenant_id=p_tenant_id and a.id is distinct from p_exclude_appointment_id and a.status in ('pending','confirmed','in_progress')
         and ps.is_protein and abs(extract(epoch from(a.starts_at-slots.slot)))<21600
     )
   )
 order by slots.slot,st.display_name;
end;
$$;
revoke all on function public.get_available_slots(uuid,uuid,date,uuid,integer,integer,uuid) from public;
grant execute on function public.get_available_slots(uuid,uuid,date,uuid,integer,integer,uuid) to authenticated,service_role;
