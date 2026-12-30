-- Secure, tenant-scoped invitation links. Only token hashes are stored.
create table public.tenant_invitations (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  email text not null check(length(trim(email)) between 3 and 254),
  role text not null check(role in ('manager','staff')),
  token_hash text not null unique,
  invited_by uuid not null references auth.users(id),
  expires_at timestamptz not null,
  accepted_at timestamptz,
  accepted_by uuid references auth.users(id),
  created_at timestamptz not null default now(),
  unique(tenant_id,id)
);
create index tenant_invitations_pending_idx on public.tenant_invitations(tenant_id,expires_at)
where accepted_at is null;

alter table public.tenant_invitations enable row level security;
alter table public.tenant_invitations force row level security;
create policy invitations_manager_read on public.tenant_invitations
for select to authenticated using(public.has_tenant_role(tenant_id,array['owner','manager']));
grant select on public.tenant_invitations to authenticated;

create or replace function public.create_tenant_invitation(p_tenant_id uuid,p_email text,p_role text)
returns table(invitation_id uuid,invitation_token text,expires_at timestamptz)
language plpgsql
security definer
set search_path=public,auth,pg_temp
as $$
declare actor uuid:=auth.uid(); raw_token text; token_digest text; normalized_email text; new_id uuid; expiry timestamptz;
begin
 if actor is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='42501'; end if;
 if not public.has_tenant_role(p_tenant_id,array['owner','manager']) then raise exception 'MANAGER_REQUIRED' using errcode='42501'; end if;
 if p_role not in ('manager','staff') then raise exception 'INVITATION_ROLE_INVALID' using errcode='22023'; end if;
 if p_role='manager' and not public.has_tenant_role(p_tenant_id,array['owner']) then raise exception 'OWNER_REQUIRED_FOR_MANAGER_INVITE' using errcode='42501'; end if;
 normalized_email:=lower(trim(coalesce(p_email,'')));
 if normalized_email !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' then raise exception 'INVITATION_EMAIL_INVALID' using errcode='22023'; end if;
 if exists(select 1 from public.memberships m join auth.users u on u.id=m.user_id
   where m.tenant_id=p_tenant_id and lower(u.email)=normalized_email and m.status='active') then
   raise exception 'USER_ALREADY_MEMBER' using errcode='P0001';
 end if;
 if exists(select 1 from public.tenant_invitations i where i.tenant_id=p_tenant_id and i.email=normalized_email
   and i.accepted_at is null and i.expires_at>now()) then raise exception 'INVITATION_ALREADY_PENDING' using errcode='P0001'; end if;
 raw_token:=encode(gen_random_bytes(32),'hex');
 token_digest:=encode(digest(raw_token,'sha256'),'hex');
 expiry:=now()+interval '7 days';
 insert into public.tenant_invitations(tenant_id,email,role,token_hash,invited_by,expires_at)
 values(p_tenant_id,normalized_email,p_role,token_digest,actor,expiry) returning id into new_id;
 insert into public.audit_events(tenant_id,actor_user_id,action,entity_type,entity_id,metadata)
 values(p_tenant_id,actor,'membership.invitation_created','invitation',new_id,jsonb_build_object('email',normalized_email,'role',p_role,'expires_at',expiry));
 return query select new_id,raw_token,expiry;
end;
$$;

create or replace function public.accept_tenant_invitation(p_token text)
returns uuid
language plpgsql
security definer
set search_path=public,auth,pg_temp
as $$
declare actor uuid:=auth.uid(); actor_email text; invitation public.tenant_invitations%rowtype; membership_id uuid;
begin
 if actor is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='42501'; end if;
 select lower(email) into actor_email from auth.users where id=actor;
 if actor_email is null then raise exception 'AUTH_EMAIL_REQUIRED' using errcode='42501'; end if;
 select * into invitation from public.tenant_invitations
 where token_hash=encode(digest(coalesce(p_token,''),'sha256'),'hex')
 for update;
 if not found then raise exception 'INVITATION_INVALID' using errcode='P0001'; end if;
 if invitation.accepted_at is not null then raise exception 'INVITATION_ALREADY_USED' using errcode='P0001'; end if;
 if invitation.expires_at<=now() then raise exception 'INVITATION_EXPIRED' using errcode='P0001'; end if;
 if invitation.email<>actor_email then raise exception 'INVITATION_EMAIL_MISMATCH' using errcode='42501'; end if;
 insert into public.memberships(tenant_id,user_id,role,status)
 values(invitation.tenant_id,actor,invitation.role,'active')
 returning id into membership_id;
 if invitation.role='staff' then
  insert into public.staff(tenant_id,membership_id,display_name)
  values(invitation.tenant_id,membership_id,coalesce(nullif(split_part(actor_email,'@',1),''),'Staff member'));
 end if;
 update public.tenant_invitations set accepted_at=now(),accepted_by=actor where id=invitation.id;
 insert into public.audit_events(tenant_id,actor_user_id,action,entity_type,entity_id,metadata)
 values(invitation.tenant_id,actor,'membership.invitation_accepted','membership',membership_id,
   jsonb_build_object('role',invitation.role));
 return membership_id;
end;
$$;

revoke all on function public.create_tenant_invitation(uuid,text,text) from public;
revoke all on function public.accept_tenant_invitation(text) from public;
grant execute on function public.create_tenant_invitation(uuid,text,text) to authenticated;
grant execute on function public.accept_tenant_invitation(text) to authenticated;
