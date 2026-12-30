-- Enforce one customer record per tenant and WhatsApp E.164 phone.
create unique index customers_tenant_phone_unique on public.customers(tenant_id,phone_e164);

create or replace function public.ingest_whatsapp_message(
 p_tenant_id uuid,p_channel_connection_id uuid,p_provider_message_id text,
 p_sender_phone_e164 text,p_sender_name text,p_body text,p_content_type text,
 p_payload_hash text,p_received_at timestamptz default now()
)
returns table(conversation_id uuid,message_id uuid,was_duplicate boolean)
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare event_id bigint; customer_id uuid; conv_id uuid; msg_id uuid;
begin
 if auth.uid() is not null then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 if length(trim(coalesce(p_provider_message_id,'')))=0 or length(trim(coalesce(p_sender_phone_e164,'')))<8 then
  raise exception 'INVALID_WHATSAPP_MESSAGE' using errcode='22023';
 end if;
 insert into public.provider_events(tenant_id,channel,provider_event_id,event_type,payload_hash,status)
 values(p_tenant_id,'whatsapp',p_provider_message_id,'message',p_payload_hash,'processing')
 on conflict(tenant_id,channel,provider_event_id) do nothing
 returning id into event_id;
 if event_id is null then
  return query select null::uuid,null::uuid,true;
  return;
 end if;
 if not exists(select 1 from public.channel_connections
   where tenant_id=p_tenant_id and id=p_channel_connection_id and channel='whatsapp' and status='active') then
  raise exception 'WHATSAPP_CHANNEL_NOT_ACTIVE' using errcode='P0001';
 end if;

 insert into public.customers(tenant_id,full_name,phone_e164,marketing_consent)
 values(p_tenant_id,coalesce(nullif(trim(p_sender_name),''),p_sender_phone_e164),p_sender_phone_e164,false)
 on conflict(tenant_id,phone_e164) do update
  set full_name=case when public.customers.full_name=p_sender_phone_e164 and excluded.full_name<>p_sender_phone_e164
                     then excluded.full_name else public.customers.full_name end,
      updated_at=now()
 returning id into customer_id;

 insert into public.conversations(tenant_id,customer_id,channel_connection_id,channel,external_thread_id,state,last_message_at)
 values(p_tenant_id,customer_id,p_channel_connection_id,'whatsapp',p_sender_phone_e164,'open',p_received_at)
 on conflict(tenant_id,channel,external_thread_id) where external_thread_id is not null
 do update set last_message_at=greatest(coalesce(public.conversations.last_message_at,excluded.last_message_at),excluded.last_message_at),
               state=case when public.conversations.state in ('resolved','archived') then 'open' else public.conversations.state end,
               updated_at=now()
 returning id into conv_id;

 insert into public.messages(tenant_id,conversation_id,direction,sender_type,body,content_type,delivery_status,provider_message_id,idempotency_key,created_at)
 values(p_tenant_id,conv_id,'inbound','customer',p_body,p_content_type,'received',p_provider_message_id,'whatsapp:'||p_provider_message_id,p_received_at)
 returning id into msg_id;

 update public.provider_events set status='processed',processed_at=now() where id=event_id;
 return query select conv_id,msg_id,false;
end;
$$;

create or replace function public.update_message_delivery_status(
 p_tenant_id uuid,p_provider_message_id text,p_status text
)
returns boolean
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare normalized text;
begin
 if auth.uid() is not null then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 normalized:=case p_status when 'sent' then 'sent' when 'delivered' then 'delivered' when 'read' then 'read' when 'failed' then 'failed' else null end;
 if normalized is null then return false; end if;
 update public.messages set delivery_status=normalized
 where tenant_id=p_tenant_id and provider_message_id=p_provider_message_id and direction='outbound';
 return found;
end;
$$;

revoke all on function public.ingest_whatsapp_message(uuid,uuid,text,text,text,text,text,text,timestamptz) from public,authenticated;
revoke all on function public.update_message_delivery_status(uuid,text,text) from public,authenticated;
grant execute on function public.ingest_whatsapp_message(uuid,uuid,text,text,text,text,text,text,timestamptz) to service_role;
grant execute on function public.update_message_delivery_status(uuid,text,text) to service_role;
