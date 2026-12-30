create table public.business_faqs(
 id uuid primary key default gen_random_uuid(),
 tenant_id uuid not null references public.tenants(id) on delete cascade,
 question text not null check(length(trim(question)) between 3 and 500),
 answer text not null check(length(trim(answer)) between 2 and 2000),
 locale text not null default 'auto' check(locale in ('auto','darija','ar','fr','en')),
 keywords text[] not null default '{}',
 is_active boolean not null default true,
 created_by uuid references auth.users(id) on delete set null,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(tenant_id,id),
 unique(tenant_id,question)
);
alter table public.business_faqs enable row level security;
alter table public.business_faqs force row level security;
create policy business_faq_member_read on public.business_faqs for select to authenticated using(public.has_tenant_access(tenant_id));
create policy business_faq_manager_write on public.business_faqs for all to authenticated using(public.has_tenant_role(tenant_id,array['owner','manager'])) with check(public.has_tenant_role(tenant_id,array['owner','manager']));
grant select,insert,update,delete on public.business_faqs to authenticated;
create index business_faq_active_idx on public.business_faqs(tenant_id,is_active);
