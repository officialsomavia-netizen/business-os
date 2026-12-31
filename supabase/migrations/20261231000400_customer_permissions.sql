-- Customer records may be maintained by tenant members, but deletion is
-- restricted to owners and managers to reduce accidental loss of client history.
drop policy if exists customers_member_access on public.customers;

create policy customers_member_read on public.customers
for select to authenticated
using (public.has_tenant_access(tenant_id));

create policy customers_member_create on public.customers
for insert to authenticated
with check (public.has_tenant_access(tenant_id));

create policy customers_member_update on public.customers
for update to authenticated
using (public.has_tenant_access(tenant_id))
with check (public.has_tenant_access(tenant_id));

create policy customers_manager_delete on public.customers
for delete to authenticated
using (public.has_tenant_role(tenant_id, array['owner','manager']));
