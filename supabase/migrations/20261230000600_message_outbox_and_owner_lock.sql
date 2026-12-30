-- Serialize tenant ownership lifecycle changes to prevent concurrent last-owner removal.
create or replace function public.prevent_last_active_owner_removal()
returns trigger
language plpgsql
security definer
set search_path = public,pg_temp
as $$
declare remaining_owners integer;
begin
  if tg_op='DELETE' then
    if old.role='owner' and old.status='active' then
      perform pg_advisory_xact_lock(hashtextextended(old.tenant_id::text,1));
      select count(*) into remaining_owners from public.memberships
      where tenant_id=old.tenant_id and role='owner' and status='active' and id<>old.id;
      if remaining_owners=0 then raise exception 'TENANT_MUST_RETAIN_ACTIVE_OWNER' using errcode='P0001'; end if;
    end if;
    return old;
  end if;
  if old.role='owner' and old.status='active'
    and (new.tenant_id is distinct from old.tenant_id or new.role<>'owner' or new.status<>'active') then
    perform pg_advisory_xact_lock(hashtextextended(old.tenant_id::text,1));
    select count(*) into remaining_owners from public.memberships
    where tenant_id=old.tenant_id and role='owner' and status='active' and id<>old.id;
    if remaining_owners=0 then raise exception 'TENANT_MUST_RETAIN_ACTIVE_OWNER' using errcode='P0001'; end if;
  end if;
  return new;
end;
$$;

create or replace function public.queue_staff_message(
  p_tenant_id uuid,p_conversation_id uuid,p_body text,p_idempotency_key text
)
returns uuid
language plpgsql
security definer
set search_path=public,auth,pg_temp
as $$
declare actor uuid:=auth.uid(); message_id uuid; conversation public.conversations%rowtype;
begin
  if actor is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='42501'; end if;
  if not public.has_tenant_access(p_tenant_id) then raise exception 'TENANT_ACCESS_DENIED' using errcode='42501'; end if;
  if length(trim(coalesce(p_body,''))) not between 1 and 4000 then raise exception 'INVALID_MESSAGE_BODY' using errcode='22023'; end if;
  select * into conversation from public.conversations
    where tenant_id=p_tenant_id and id=p_conversation_id for update;
  if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0001'; end if;
  if not conversation.human_takeover then raise exception 'HUMAN_TAKEOVER_NOT_ACTIVE' using errcode='P0001'; end if;
  if conversation.assigned_membership_id is not null and not exists(
    select 1 from public.memberships m
    where m.id=conversation.assigned_membership_id and m.tenant_id=p_tenant_id
      and m.user_id=actor and m.status='active'
  ) then raise exception 'CONVERSATION_ASSIGNED_TO_ANOTHER_MEMBER' using errcode='42501'; end if;
  if length(coalesce(p_idempotency_key,'')) not between 8 and 128 then
    raise exception 'MESSAGE_IDEMPOTENCY_KEY_REQUIRED' using errcode='22023';
  end if;
  insert into public.messages(tenant_id,conversation_id,direction,sender_type,actor_user_id,body,delivery_status,idempotency_key)
  values(p_tenant_id,p_conversation_id,'outbound','staff',actor,trim(p_body),'queued',p_idempotency_key)
  on conflict (tenant_id,idempotency_key) where idempotency_key is not null do nothing
  returning id into message_id;
  if message_id is null then
    select id into message_id from public.messages where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key;
    return message_id;
  end if;
  insert into public.outbound_message_jobs(tenant_id,message_id) values(p_tenant_id,message_id);
  update public.conversations set last_message_at=now(),updated_at=now() where tenant_id=p_tenant_id and id=p_conversation_id;
  insert into public.audit_events(tenant_id,actor_user_id,action,entity_type,entity_id)
  values(p_tenant_id,actor,'message.staff_queued','message',message_id);
  return message_id;
end;
$$;

create or replace function public.queue_ai_message(
  p_tenant_id uuid,p_conversation_id uuid,p_body text,p_idempotency_key text
)
returns uuid
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare message_id uuid; conversation public.conversations%rowtype;
begin
  if length(trim(coalesce(p_body,''))) not between 1 and 4000 then raise exception 'INVALID_MESSAGE_BODY' using errcode='22023'; end if;
  select * into conversation from public.conversations
    where tenant_id=p_tenant_id and id=p_conversation_id for update;
  if not found then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0001'; end if;
  if conversation.human_takeover then raise exception 'HUMAN_TAKEOVER_ACTIVE' using errcode='P0001'; end if;
  if auth.uid() is not null then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
  if conversation.state in ('resolved','archived') then raise exception 'CONVERSATION_NOT_ACTIVE' using errcode='P0001'; end if;
  if length(coalesce(p_idempotency_key,'')) not between 8 and 128 then
    raise exception 'MESSAGE_IDEMPOTENCY_KEY_REQUIRED' using errcode='22023';
  end if;
  insert into public.messages(tenant_id,conversation_id,direction,sender_type,body,delivery_status,idempotency_key)
  values(p_tenant_id,p_conversation_id,'outbound','ai',trim(p_body),'queued',p_idempotency_key)
  on conflict (tenant_id,idempotency_key) where idempotency_key is not null do nothing
  returning id into message_id;
  if message_id is null then
    select id into message_id from public.messages where tenant_id=p_tenant_id and idempotency_key=p_idempotency_key;
    return message_id;
  end if;
  insert into public.outbound_message_jobs(tenant_id,message_id) values(p_tenant_id,message_id);
  update public.conversations set last_message_at=now(),updated_at=now() where tenant_id=p_tenant_id and id=p_conversation_id;
  return message_id;
end;
$$;

revoke all on function public.queue_staff_message(uuid,uuid,text,text) from public;
revoke all on function public.queue_ai_message(uuid,uuid,text,text) from public;
grant execute on function public.queue_staff_message(uuid,uuid,text,text) to authenticated;
-- The server-side AI orchestration must use the service role; never expose it to browsers.
grant execute on function public.queue_ai_message(uuid,uuid,text,text) to service_role,authenticated;
