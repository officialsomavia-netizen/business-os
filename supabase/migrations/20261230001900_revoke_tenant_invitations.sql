create or replace function public.revoke_tenant_invitation(p_tenant_id uuid,p_invitation_id uuid)
returns void
language plpgsql
security definer
set search_path=public,auth,pg_temp
as $$
declare invitation public.tenant_invitations%rowtype; actor uuid:=auth.uid();
begin
 if actor is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='42501'; end if;
 if not public.has_tenant_role(p_tenant_id,array['owner','manager']) then raise exception 'MANAGER_REQUIRED' using errcode='42501'; end if;
 select * into invitation from public.tenant_invitations
 where tenant_id=p_tenant_id and id=p_invitation_id for update;
 if not found then raise exception 'INVITATION_NOT_FOUND' using errcode='P0001'; end if;
 if invitation.accepted_at is not null then raise exception 'INVITATION_ALREADY_ACCEPTED' using errcode='P0001'; end if;
 if invitation.role='manager' and not public.has_tenant_role(p_tenant_id,array['owner']) then
  raise exception 'OWNER_REQUIRED_TO_REVOKE_MANAGER_INVITE' using errcode='42501';
 end if;
 delete from public.tenant_invitations where id=p_invitation_id;
 insert into public.audit_events(tenant_id,actor_user_id,action,entity_type,entity_id,metadata)
 values(p_tenant_id,actor,'membership.invitation_revoked','invitation',p_invitation_id,
  jsonb_build_object('email',invitation.email,'role',invitation.role));
end;
$$;
revoke all on function public.revoke_tenant_invitation(uuid,uuid) from public;
grant execute on function public.revoke_tenant_invitation(uuid,uuid) to authenticated;
