create or replace function public.handoff_conversation_from_ai(p_tenant_id uuid,p_conversation_id uuid)
returns uuid
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare owner_membership uuid; updated_id uuid;
begin
 if auth.uid() is not null then raise exception 'SERVICE_ROLE_REQUIRED' using errcode='42501'; end if;
 select id into owner_membership from public.memberships
 where tenant_id=p_tenant_id and role='owner' and status='active'
 order by created_at limit 1;
 if owner_membership is null then raise exception 'ACTIVE_OWNER_NOT_FOUND' using errcode='P0001'; end if;
 update public.conversations set human_takeover=true,assigned_membership_id=owner_membership,updated_at=now()
 where tenant_id=p_tenant_id and id=p_conversation_id and state not in ('resolved','archived')
 returning id into updated_id;
 if updated_id is null then raise exception 'CONVERSATION_NOT_ACTIVE' using errcode='P0001'; end if;
 insert into public.audit_events(tenant_id,actor_user_id,action,entity_type,entity_id,metadata)
 values(p_tenant_id,null,'conversation.handoff_requested_by_ai','conversation',p_conversation_id,
   jsonb_build_object('assigned_membership_id',owner_membership));
 return updated_id;
end;
$$;
revoke all on function public.handoff_conversation_from_ai(uuid,uuid) from public,authenticated;
grant execute on function public.handoff_conversation_from_ai(uuid,uuid) to service_role;
