create or replace function public.set_appointment_status(
 p_tenant_id uuid,p_appointment_id uuid,p_new_status text,p_reason text default null
)
returns uuid
language plpgsql
security definer
set search_path=public,auth,pg_temp
as $$
declare actor uuid:=auth.uid(); booking public.appointments%rowtype;
begin
 if actor is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='42501'; end if;
 if not public.has_tenant_role(p_tenant_id,array['owner','manager']) then raise exception 'MANAGER_REQUIRED' using errcode='42501'; end if;
 if p_new_status not in ('confirmed','in_progress','completed','cancelled','no_show') then raise exception 'INVALID_APPOINTMENT_STATUS' using errcode='22023'; end if;
 select * into booking from public.appointments where tenant_id=p_tenant_id and id=p_appointment_id for update;
 if not found then raise exception 'BOOKING_NOT_FOUND' using errcode='P0001'; end if;
 if booking.status in ('completed','cancelled','no_show') then raise exception 'BOOKING_ALREADY_TERMINAL' using errcode='P0001'; end if;
 if booking.status='pending' and p_new_status not in ('confirmed','cancelled') then raise exception 'INVALID_STATUS_TRANSITION' using errcode='P0001'; end if;
 if booking.status='in_progress' and p_new_status not in ('completed','cancelled') then raise exception 'INVALID_STATUS_TRANSITION' using errcode='P0001'; end if;
 if booking.status='confirmed' and p_new_status not in ('in_progress','completed','cancelled','no_show') then raise exception 'INVALID_STATUS_TRANSITION' using errcode='P0001'; end if;
 update public.appointments set status=p_new_status,updated_at=now()
 where tenant_id=p_tenant_id and id=p_appointment_id;
 insert into public.audit_events(tenant_id,actor_user_id,action,entity_type,entity_id,reason,metadata)
 values(p_tenant_id,actor,'booking.status_changed','appointment',p_appointment_id,
  nullif(trim(p_reason),''),jsonb_build_object('old_status',booking.status,'new_status',p_new_status));
 return p_appointment_id;
end;
$$;
revoke all on function public.set_appointment_status(uuid,uuid,text,text) from public;
grant execute on function public.set_appointment_status(uuid,uuid,text,text) to authenticated;
