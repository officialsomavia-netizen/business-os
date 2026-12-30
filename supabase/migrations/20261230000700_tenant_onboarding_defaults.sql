-- First-run tenant setup: provide editable default business hours, never hard-code a pilot tenant.
create or replace function public.create_tenant_for_current_user(p_name text,p_slug text)
returns uuid
language plpgsql
security definer
set search_path=public,auth,pg_temp
as $$
declare new_tenant_id uuid;
begin
  if auth.uid() is null then raise exception 'AUTHENTICATION_REQUIRED' using errcode='42501'; end if;
  if length(trim(coalesce(p_name,''))) not between 2 and 120 then
    raise exception 'INVALID_TENANT_NAME' using errcode='22023';
  end if;
  if p_slug !~ '^[a-z0-9][a-z0-9-]{1,62}$' then
    raise exception 'INVALID_TENANT_SLUG' using errcode='22023';
  end if;
  insert into public.tenants(name,slug) values(trim(p_name),p_slug) returning id into new_tenant_id;
  insert into public.memberships(tenant_id,user_id,role,status)
    values(new_tenant_id,auth.uid(),'owner','active');
  -- Initial schedule is a configurable template. The owner must review their weekly closure day.
  insert into public.business_hours(tenant_id,weekday,opens_at,closes_at,is_closed)
    select new_tenant_id,day,'12:00'::time,'23:00'::time,false from generate_series(0,6) as day;
  return new_tenant_id;
end;
$$;
revoke all on function public.create_tenant_for_current_user(text,text) from public;
grant execute on function public.create_tenant_for_current_user(text,text) to authenticated;
