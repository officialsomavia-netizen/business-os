-- Omnichannel conversation core and durable background work.
create table public.channel_connections (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  channel text not null check (channel in ('whatsapp','instagram','web','manual')),
  display_name text not null check (length(trim(display_name)) between 1 and 120),
  external_account_id text,
  credential_secret_name text,
  status text not null default 'disabled' check (status in ('disabled','pending','active','error')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (tenant_id,id),
  unique (tenant_id,channel,external_account_id)
);

create table public.conversations (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  customer_id uuid not null,
  channel_connection_id uuid,
  channel text not null check (channel in ('whatsapp','instagram','web','manual')),
  external_thread_id text,
  state text not null default 'open' check (state in ('open','waiting','resolved','archived')),
  human_takeover boolean not null default false,
  assigned_membership_id uuid,
  subject text,
  last_message_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (tenant_id,id),
  foreign key (tenant_id,customer_id) references public.customers(tenant_id,id),
  foreign key (tenant_id,channel_connection_id) references public.channel_connections(tenant_id,id),
  foreign key (tenant_id,assigned_membership_id) references public.memberships(tenant_id,id)
);
create index conversations_tenant_activity_idx on public.conversations(tenant_id,last_message_at desc);
create unique index conversations_external_thread_uq on public.conversations(tenant_id,channel,external_thread_id)
  where external_thread_id is not null;

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  tenant_id uuid not null,
  conversation_id uuid not null,
  direction text not null check (direction in ('inbound','outbound','internal')),
  sender_type text not null check (sender_type in ('customer','staff','ai','system')),
  actor_user_id uuid references auth.users(id) on delete set null,
  body text,
  content_type text not null default 'text' check (content_type in ('text','image','audio','video','document','template','event')),
  delivery_status text not null default 'received' check (delivery_status in ('received','queued','sent','delivered','read','failed')),
  provider_message_id text,
  idempotency_key text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  unique (tenant_id,id),
  foreign key (tenant_id,conversation_id) references public.conversations(tenant_id,id) on delete cascade
);
create index messages_conversation_timeline_idx on public.messages(tenant_id,conversation_id,created_at);
create unique index messages_provider_id_uq on public.messages(tenant_id,provider_message_id)
  where provider_message_id is not null;
create unique index messages_idempotency_uq on public.messages(tenant_id,idempotency_key)
  where idempotency_key is not null;

create table public.outbound_message_jobs (
  id bigint generated always as identity primary key,
  tenant_id uuid not null,
  message_id uuid not null,
  status text not null default 'queued' check (status in ('queued','processing','sent','failed','dead_letter')),
  attempts integer not null default 0 check (attempts >= 0),
  available_at timestamptz not null default now(),
  locked_at timestamptz,
  last_error text,
  created_at timestamptz not null default now(),
  unique (tenant_id,message_id),
  foreign key (tenant_id,message_id) references public.messages(tenant_id,id) on delete cascade
);
create index outbound_jobs_ready_idx on public.outbound_message_jobs(available_at,id)
  where status in ('queued','failed');

create table public.reminder_jobs (
  id bigint generated always as identity primary key,
  tenant_id uuid not null,
  appointment_id uuid not null,
  reminder_type text not null default 'appointment_4h' check (reminder_type in ('appointment_4h','appointment_24h','custom')),
  due_at timestamptz not null,
  status text not null default 'queued' check (status in ('queued','processing','sent','cancelled','failed','dead_letter')),
  attempts integer not null default 0 check (attempts >= 0),
  locked_at timestamptz,
  sent_at timestamptz,
  last_error text,
  created_at timestamptz not null default now(),
  unique (tenant_id,appointment_id,reminder_type),
  foreign key (tenant_id,appointment_id) references public.appointments(tenant_id,id) on delete cascade
);
create index reminder_jobs_ready_idx on public.reminder_jobs(due_at,id)
  where status in ('queued','failed');

create table public.provider_events (
  id bigint generated always as identity primary key,
  tenant_id uuid not null references public.tenants(id) on delete cascade,
  channel text not null check (channel in ('whatsapp','instagram','web')),
  provider_event_id text not null,
  event_type text not null,
  payload_hash text not null,
  status text not null default 'received' check (status in ('received','processing','processed','failed')),
  attempts integer not null default 0,
  received_at timestamptz not null default now(),
  processed_at timestamptz,
  last_error text,
  unique (tenant_id,channel,provider_event_id)
);

alter table public.channel_connections enable row level security;
alter table public.conversations enable row level security;
alter table public.messages enable row level security;
alter table public.outbound_message_jobs enable row level security;
alter table public.reminder_jobs enable row level security;
alter table public.provider_events enable row level security;

alter table public.channel_connections force row level security;
alter table public.conversations force row level security;
alter table public.messages force row level security;
alter table public.outbound_message_jobs force row level security;
alter table public.reminder_jobs force row level security;
alter table public.provider_events force row level security;

create policy channel_connections_member_read on public.channel_connections
for select to authenticated using (public.has_tenant_access(tenant_id));
create policy channel_connections_manager_write on public.channel_connections
for all to authenticated using (public.has_tenant_role(tenant_id,array['owner','manager']))
with check (public.has_tenant_role(tenant_id,array['owner','manager']));

create policy conversations_member_read on public.conversations
for select to authenticated using (public.has_tenant_access(tenant_id));
create policy messages_member_read on public.messages
for select to authenticated using (public.has_tenant_access(tenant_id));
create policy reminder_jobs_manager_read on public.reminder_jobs
for select to authenticated using (public.has_tenant_role(tenant_id,array['owner','manager']));
-- Job and provider-event tables have no authenticated policies: only trusted server workers may process them.

grant select,insert,update,delete on public.channel_connections to authenticated;
grant select on public.conversations,public.messages,public.reminder_jobs to authenticated;

create or replace function public.set_conversation_handoff(
  p_tenant_id uuid,
  p_conversation_id uuid,
  p_human_takeover boolean,
  p_assigned_membership_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public,auth,pg_temp
as $$
declare actor uuid := auth.uid(); updated_id uuid;
begin
  if actor is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='42501'; end if;
  if not public.has_tenant_access(p_tenant_id) then raise exception 'TENANT_ACCESS_DENIED' using errcode='42501'; end if;
  if p_human_takeover and not public.has_tenant_role(p_tenant_id,array['owner','manager','staff']) then
    raise exception 'HANDOFF_NOT_ALLOWED' using errcode='42501';
  end if;
  if not p_human_takeover and not public.has_tenant_role(p_tenant_id,array['owner','manager']) then
    raise exception 'OWNER_OR_MANAGER_REQUIRED_TO_RESUME_AI' using errcode='42501';
  end if;
  if p_assigned_membership_id is not null and not exists(
    select 1 from public.memberships m where m.tenant_id=p_tenant_id
      and m.id=p_assigned_membership_id and m.status='active'
  ) then raise exception 'ASSIGNEE_NOT_ACTIVE_IN_TENANT' using errcode='P0001'; end if;

  update public.conversations
  set human_takeover=p_human_takeover,
      assigned_membership_id=case when p_human_takeover then p_assigned_membership_id else null end,
      updated_at=now()
  where tenant_id=p_tenant_id and id=p_conversation_id
  returning id into updated_id;
  if updated_id is null then raise exception 'CONVERSATION_NOT_FOUND' using errcode='P0001'; end if;

  insert into public.audit_events(tenant_id,actor_user_id,action,entity_type,entity_id,metadata)
  values(p_tenant_id,actor,'conversation.handoff_changed','conversation',p_conversation_id,
    jsonb_build_object('human_takeover',p_human_takeover,'assigned_membership_id',p_assigned_membership_id));
  return updated_id;
end;
$$;
revoke all on function public.set_conversation_handoff(uuid,uuid,boolean,uuid) from public;
grant execute on function public.set_conversation_handoff(uuid,uuid,boolean,uuid) to authenticated;

-- Appointment reminders are generated and cancelled transactionally with appointment lifecycle.
create or replace function public.sync_appointment_reminder()
returns trigger
language plpgsql
security definer
set search_path = public,pg_temp
as $$
begin
  if tg_op='DELETE' then
    update public.reminder_jobs set status='cancelled'
    where tenant_id=old.tenant_id and appointment_id=old.id and status in ('queued','failed');
    return old;
  end if;

  if new.status in ('cancelled','completed','no_show') then
    update public.reminder_jobs set status='cancelled'
    where tenant_id=new.tenant_id and appointment_id=new.id and status in ('queued','failed');
  elsif new.status in ('pending','confirmed') then
    insert into public.reminder_jobs(tenant_id,appointment_id,reminder_type,due_at)
    values(new.tenant_id,new.id,'appointment_4h',greatest(now(),new.starts_at-interval '4 hours'))
    on conflict (tenant_id,appointment_id,reminder_type) do update
      set due_at=excluded.due_at,status='queued',locked_at=null,sent_at=null,last_error=null
      where public.reminder_jobs.status in ('queued','failed','cancelled')
         or (tg_op='UPDATE' and old.starts_at is distinct from new.starts_at);
  end if;
  return new;
end;
$$;
create trigger appointments_sync_reminder
after insert or update of starts_at,status on public.appointments
for each row execute function public.sync_appointment_reminder();

comment on table public.outbound_message_jobs is 'Durable outbox. Trusted workers claim and retry with provider idempotency.';
comment on table public.reminder_jobs is 'Durable reminder queue; worker must use provider idempotency and retry policy.';
comment on column public.channel_connections.credential_secret_name is 'Name/reference to a server-side secret; never store raw access tokens here.';
