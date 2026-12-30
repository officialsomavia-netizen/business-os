-- Server-side AI run idempotency and conversation-bound booking command.
create table public.ai_conversation_runs (
  id bigint generated always as identity primary key,
  tenant_id uuid not null,
  conversation_id uuid not null,
  inbound_message_id uuid not null,
  status text not null default 'processing' check(status in ('processing','completed','failed')),
  attempts integer not null default 1,
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  last_error text,
  unique(tenant_id,inbound_message_id),
  foreign key(tenant_id,conversation_id) references public.conversations(tenant_id,id) on delete cascade,
  foreign key(tenant_id,inbound_message_id) references public.messages(tenant_id,id) on delete cascade
);
alter table public.ai_conversation_runs enable row level security;
alter table public.ai_conversation_runs force row level security;
-- No authenticated policies: orchestration is server-to-server only.

create or replace function public.create_booking_from_conversation(
 p_tenant_id uuid,p_conversation_id uuid,p_service_id uuid,p_staff_id uuid,
 p_starts_at timestamptz,p_protein_duration_minutes integer default null
)
returns uuid
language plpgsql
security definer
set search_path=public,auth,pg_temp
as $$
declare conversation public.conversations%rowtype; svc public.services%rowtype;
 duration integer; booking_id uuid;
begin
 if auth.uid() is not null then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 select * into conversation from public.conversations
 where tenant_id=p_tenant_id and id=p_conversation_id for update;
 if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0001'; end if;
 if conversation.human_takeover then raise exception 'HUMAN_TAKEOVER_ACTIVE' using errcode='P0001'; end if;
 if conversation.state in ('resolved','archived') then raise exception 'CONVERSATION_NOT_ACTIVE' using errcode='P0001'; end if;

 select * into svc from public.services
 where tenant_id=p_tenant_id and id=p_service_id and is_active;
 if not found then raise exception 'SERVICE_NOT_AVAILABLE' using errcode='P0001'; end if;
 if svc.price_type<>'fixed' then raise exception 'HUMAN_PRICE_CONFIRMATION_REQUIRED' using errcode='P0001'; end if;
 if svc.is_protein then
   if p_protein_duration_minutes is null or p_protein_duration_minutes not between 120 and 240 then
     raise exception 'PROTEIN_DURATION_INVALID' using errcode='P0001';
   end if;
   duration:=p_protein_duration_minutes;
 else
   if p_protein_duration_minutes is not null then raise exception 'DURATION_OVERRIDE_NOT_ALLOWED' using errcode='P0001'; end if;
   duration:=svc.duration_minutes;
 end if;

 insert into public.appointments(tenant_id,customer_id,service_id,staff_id,starts_at,ends_at,status,price_amount,created_by,customer_note)
 values(p_tenant_id,conversation.customer_id,p_service_id,p_staff_id,p_starts_at,
   p_starts_at+make_interval(mins=>duration),'pending',svc.price_amount,null,'Booked by AI receptionist')
 returning id into booking_id;
 insert into public.audit_events(tenant_id,actor_user_id,action,entity_type,entity_id,metadata)
 values(p_tenant_id,null,'booking.created_by_ai','appointment',booking_id,
   jsonb_build_object('conversation_id',p_conversation_id,'service_id',p_service_id,'staff_id',p_staff_id,'starts_at',p_starts_at));
 return booking_id;
end;
$$;
revoke all on function public.create_booking_from_conversation(uuid,uuid,uuid,uuid,timestamptz,integer) from public,authenticated;
grant execute on function public.create_booking_from_conversation(uuid,uuid,uuid,uuid,timestamptz,integer) to service_role;
