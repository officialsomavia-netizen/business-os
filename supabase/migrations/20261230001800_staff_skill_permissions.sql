alter table public.staff_skills enable row level security;
alter table public.staff_skills force row level security;
drop policy if exists staff_skills_member_read on public.staff_skills;
drop policy if exists staff_skills_manager_write on public.staff_skills;
create policy staff_skills_member_read on public.staff_skills
for select to authenticated using(public.has_tenant_access(tenant_id));
create policy staff_skills_manager_write on public.staff_skills
for all to authenticated using(public.has_tenant_role(tenant_id,array['owner','manager']))
with check(public.has_tenant_role(tenant_id,array['owner','manager']));
grant select,insert,delete on public.staff_skills to authenticated;
