create or replace function public.cancel_booking_from_conversation(
 p_tenant_id uuid,p_conversation_id uuid,p_appointment_id uuid,p_reason text default null
)
returns uuid
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare conversation public.conversations%rowtype; booking public.appointments%rowtype;
begin
 if auth.uid() is not null then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 select * into conversation from public.conversations where tenant_id=p_tenant_id and id=p_conversation_id for update;
 if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0001'; end if;
 if conversation.human_takeover then raise exception 'HUMAN_TAKEOVER_ACTIVE' using errcode='P0001'; end if;
 if conversation.state in ('resolved','archived') then raise exception 'CONVERSATION_NOT_ACTIVE' using errcode='P0001'; end if;
 if conversation.state in ('resolved','archived') then raise exception 'CONVERSATION_NOT_ACTIVE' using errcode='P0001'; end if;
 select * into booking from public.appointments
 where tenant_id=p_tenant_id and id=p_appointment_id and customer_id=conversation.customer_id for update;
 if not found then raise exception 'BOOKING_NOT_FOUND_FOR_CUSTOMER' using errcode='P0001'; end if;
 if booking.status in ('cancelled','completed','no_show') then raise exception 'BOOKING_NOT_CANCELLABLE' using errcode='P0001'; end if;
 update public.appointments set status='cancelled',updated_at=now()
 where tenant_id=p_tenant_id and id=p_appointment_id;
 insert into public.audit_events(tenant_id,actor_user_id,action,entity_type,entity_id,reason,metadata)
 values(p_tenant_id,null,'booking.cancelled_by_ai','appointment',p_appointment_id,
  nullif(trim(p_reason),''),jsonb_build_object('conversation_id',p_conversation_id));
 return p_appointment_id;
end;
$$;

create or replace function public.reschedule_booking_from_conversation(
 p_tenant_id uuid,p_conversation_id uuid,p_appointment_id uuid,p_new_starts_at timestamptz,p_new_staff_id uuid
)
returns uuid
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare conversation public.conversations%rowtype; booking public.appointments%rowtype; duration_seconds numeric;
begin
 if auth.uid() is not null then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 select * into conversation from public.conversations where tenant_id=p_tenant_id and id=p_conversation_id for update;
 if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0001'; end if;
 if conversation.human_takeover then raise exception 'HUMAN_TAKEOVER_ACTIVE' using errcode='P0001'; end if;
 select * into booking from public.appointments
 where tenant_id=p_tenant_id and id=p_appointment_id and customer_id=conversation.customer_id for update;
 if not found then raise exception 'BOOKING_NOT_FOUND_FOR_CUSTOMER' using errcode='P0001'; end if;
 if booking.status in ('cancelled','completed','no_show') then raise exception 'BOOKING_NOT_RESCHEDULABLE' using errcode='P0001'; end if;
 duration_seconds:=extract(epoch from(booking.ends_at-booking.starts_at));
 update public.appointments set starts_at=p_new_starts_at,
   ends_at=p_new_starts_at+make_interval(secs=>duration_seconds::integer),
   staff_id=p_new_staff_id,updated_at=now()
 where tenant_id=p_tenant_id and id=p_appointment_id;
 insert into public.audit_events(tenant_id,actor_user_id,action,entity_type,entity_id,metadata)
 values(p_tenant_id,null,'booking.rescheduled_by_ai','appointment',p_appointment_id,
  jsonb_build_object('conversation_id',p_conversation_id,'old_starts_at',booking.starts_at,'new_starts_at',p_new_starts_at,'old_staff_id',booking.staff_id,'new_staff_id',p_new_staff_id));
 return p_appointment_id;
end;
$$;

revoke all on function public.cancel_booking_from_conversation(uuid,uuid,uuid,text) from public,authenticated;
revoke all on function public.reschedule_booking_from_conversation(uuid,uuid,uuid,timestamptz,uuid) from public,authenticated;
grant execute on function public.cancel_booking_from_conversation(uuid,uuid,uuid,text) to service_role;
grant execute on function public.reschedule_booking_from_conversation(uuid,uuid,uuid,timestamptz,uuid) to service_role;
