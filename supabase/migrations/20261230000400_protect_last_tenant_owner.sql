-- A tenant must never be left without an active owner.
create or replace function public.prevent_last_active_owner_removal()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  remaining_owners integer;
begin
  if tg_op = 'DELETE' then
    if old.role = 'owner' and old.status = 'active' then
      select count(*) into remaining_owners
      from public.memberships
      where tenant_id = old.tenant_id
        and role = 'owner' and status = 'active'
        and id <> old.id;
      if remaining_owners = 0 then
        raise exception 'TENANT_MUST_RETAIN_ACTIVE_OWNER' using errcode = 'P0001';
      end if;
    end if;
    return old;
  end if;

  if old.role = 'owner' and old.status = 'active'
     and (new.tenant_id is distinct from old.tenant_id
       or new.role <> 'owner'
       or new.status <> 'active') then
    select count(*) into remaining_owners
    from public.memberships
    where tenant_id = old.tenant_id
      and role = 'owner' and status = 'active'
      and id <> old.id;
    if remaining_owners = 0 then
      raise exception 'TENANT_MUST_RETAIN_ACTIVE_OWNER' using errcode = 'P0001';
    end if;
  end if;
  return new;
end;
$$;

create trigger memberships_protect_last_owner
before update or delete on public.memberships
for each row execute function public.prevent_last_active_owner_removal();
