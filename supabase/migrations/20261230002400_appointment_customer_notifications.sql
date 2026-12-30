create or replace function public.notify_customer_about_appointment()
returns trigger
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare event_kind text; conv public.conversations%rowtype; tenant_name text; zone text; service_name text; staff_name text; local_start text; body_text text; msg_id uuid;
begin
 if current_setting('app.skip_appointment_notice',true)='true' then return new; end if;
 if tg_op<>'UPDATE' then return new; end if;
 if old.status is distinct from new.status and new.status='confirmed' then event_kind:='confirmed';
 elsif old.status is distinct from new.status and new.status='cancelled' then event_kind:='cancelled';
 elsif old.starts_at is distinct from new.starts_at or old.staff_id is distinct from new.staff_id then event_kind:='rescheduled';
 else return new;
 end if;

 select c.* into conv from public.conversations c
 join public.channel_connections cc on cc.tenant_id=c.tenant_id and cc.id=c.channel_connection_id
 where c.tenant_id=new.tenant_id and c.customer_id=new.customer_id
   and c.channel='whatsapp' and cc.status='active'
 order by c.last_message_at desc nulls last,c.created_at desc limit 1;
 if conv.id is null then return new; end if;

 select t.name,t.timezone,s.name,st.display_name
 into tenant_name,zone,service_name,staff_name
 from public.tenants t
 join public.services s on s.tenant_id=new.tenant_id and s.id=new.service_id
 join public.staff st on st.tenant_id=new.tenant_id and st.id=new.staff_id
 where t.id=new.tenant_id;
 local_start:=to_char(new.starts_at at time zone coalesce(zone,'Africa/Casablanca'),'YYYY-MM-DD HH24:MI');
 if event_kind='confirmed' then
  body_text:='تم تأكيد موعدك في '||tenant_name||' لخدمة '||service_name||' يوم '||local_start||'.';
 elsif event_kind='cancelled' then
  body_text:='تم إلغاء موعدك في '||tenant_name||' لخدمة '||service_name||'. إذا بغيتي موعد جديد تواصل معانا.';
 else
  body_text:='تم تغيير موعدك في '||tenant_name||' لخدمة '||service_name||' إلى '||local_start||'.';
 end if;
 insert into public.messages(tenant_id,conversation_id,direction,sender_type,body,content_type,delivery_status,idempotency_key)
 values(new.tenant_id,conv.id,'outbound','system',body_text,'text','queued',
   'appointment-notice:'||new.id::text||':'||event_kind||':'||extract(epoch from now())::bigint::text)
 returning id into msg_id;
 insert into public.outbound_message_jobs(tenant_id,message_id,status,available_at)
 values(new.tenant_id,msg_id,'queued',now())
 on conflict(tenant_id,message_id) do nothing;
 return new;
end;
$$;

create trigger appointments_customer_notice
after update of status,starts_at on public.appointments
for each row execute function public.notify_customer_about_appointment();

-- AI replies directly in the active conversation; avoid sending a duplicate system notice.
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
 select * into booking from public.appointments where tenant_id=p_tenant_id and id=p_appointment_id and customer_id=conversation.customer_id for update;
 if not found then raise exception 'BOOKING_NOT_FOUND_FOR_CUSTOMER' using errcode='P0001'; end if;
 if booking.status in ('cancelled','completed','no_show') then raise exception 'BOOKING_NOT_CANCELLABLE' using errcode='P0001'; end if;
 perform set_config('app.skip_appointment_notice','true',true);
 update public.appointments set status='cancelled',updated_at=now() where tenant_id=p_tenant_id and id=p_appointment_id;
 insert into public.audit_events(tenant_id,actor_user_id,action,entity_type,entity_id,reason,metadata)
 values(p_tenant_id,null,'booking.cancelled_by_ai','appointment',p_appointment_id,nullif(trim(p_reason),''),
  jsonb_build_object('conversation_id',p_conversation_id));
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
 if conversation.state in ('resolved','archived') then raise exception 'CONVERSATION_NOT_ACTIVE' using errcode='P0001'; end if;
 select * into booking from public.appointments where tenant_id=p_tenant_id and id=p_appointment_id and customer_id=conversation.customer_id for update;
 if not found then raise exception 'BOOKING_NOT_FOUND_FOR_CUSTOMER' using errcode='P0001'; end if;
 if booking.status in ('cancelled','completed','no_show') then raise exception 'BOOKING_NOT_RESCHEDULABLE' using errcode='P0001'; end if;
 duration_seconds:=extract(epoch from(booking.ends_at-booking.starts_at));
 perform set_config('app.skip_appointment_notice','true',true);
 update public.appointments set starts_at=p_new_starts_at,ends_at=p_new_starts_at+make_interval(secs=>duration_seconds::integer),
   staff_id=p_new_staff_id,updated_at=now() where tenant_id=p_tenant_id and id=p_appointment_id;
 insert into public.audit_events(tenant_id,actor_user_id,action,entity_type,entity_id,metadata)
 values(p_tenant_id,null,'booking.rescheduled_by_ai','appointment',p_appointment_id,
  jsonb_build_object('conversation_id',p_conversation_id,'old_starts_at',booking.starts_at,'new_starts_at',p_new_starts_at,'old_staff_id',booking.staff_id,'new_staff_id',p_new_staff_id));
 return p_appointment_id;
end;
$$;
