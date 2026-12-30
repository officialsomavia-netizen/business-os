-- Integration checks for the initial PostgreSQL migration.
-- The CI workflow creates a disposable auth.users table and auth.uid() shim.
\set ON_ERROR_STOP on

insert into auth.users(id) values
 ('00000000-0000-0000-0000-000000000001'),
 ('00000000-0000-0000-0000-000000000002'),
 ('00000000-0000-0000-0000-000000000003')
on conflict do nothing;

insert into public.tenants(id,name,slug,max_concurrent_clients) values
 ('10000000-0000-0000-0000-000000000001','Salon Alpha','salon-alpha',2),
 ('10000000-0000-0000-0000-000000000002','Salon Beta','salon-beta',2);

insert into public.memberships(tenant_id,user_id,role) values
 ('10000000-0000-0000-0000-000000000001','00000000-0000-0000-0000-000000000001','owner'),
 ('10000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000002','owner');

insert into public.services(id,tenant_id,name,duration_minutes,is_protein) values
 ('20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','Protein',180,true),
 ('20000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000001','Cut',60,false),
 ('20000000-0000-0000-0000-000000000003','10000000-0000-0000-0000-000000000002','Beta cut',60,false);

insert into public.staff(id,tenant_id,display_name) values
 ('30000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','Staff A'),
 ('30000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000001','Staff B'),
 ('30000000-0000-0000-0000-000000000004','10000000-0000-0000-0000-000000000001','Staff C'),
 ('30000000-0000-0000-0000-000000000003','10000000-0000-0000-0000-000000000002','Staff Beta');

insert into public.business_hours(tenant_id,weekday,opens_at,closes_at,is_closed) values
 ('10000000-0000-0000-0000-000000000001',0,'12:00','23:00',false),
 ('10000000-0000-0000-0000-000000000001',1,'12:00','23:00',false),
 ('10000000-0000-0000-0000-000000000001',2,null,null,true);

insert into public.customers(id,tenant_id,full_name) values
 ('40000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','Customer Alpha'),
 ('40000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000002','Customer Beta');

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';

do $$
declare n integer; msg text;
begin
  select count(*) into n from public.tenants;
  if n <> 1 then raise exception 'RLS_TENANT_READ_ISOLATION_FAILED: %', n; end if;

  select count(*) into n from public.customers;
  if n <> 1 then raise exception 'RLS_CUSTOMER_READ_ISOLATION_FAILED: %', n; end if;

  begin
    insert into public.customers(tenant_id,full_name)
    values ('10000000-0000-0000-0000-000000000002','Cross-tenant write');
    raise exception 'RLS_CROSS_TENANT_WRITE_WAS_ALLOWED';
  exception when sqlstate '42501' then
    null;
  end;

  insert into public.appointments(
    tenant_id,customer_id,service_id,staff_id,starts_at,ends_at,status,price_amount
  ) values (
    '10000000-0000-0000-0000-000000000001',
    '40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000001',
    '2027-01-10 12:00:00+00','2027-01-10 15:00:00+00','confirmed',1000
  );

  -- Protein appointments are six hours start-to-start across staff.
  begin
    insert into public.appointments(
      tenant_id,customer_id,service_id,staff_id,starts_at,ends_at,status,price_amount
    ) values (
      '10000000-0000-0000-0000-000000000001',
      '40000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000001',
      '30000000-0000-0000-0000-000000000002',
      '2027-01-10 17:59:00+00','2027-01-10 20:59:00+00','confirmed',1000
    );
    raise exception 'PROTEIN_GAP_CHECK_WAS_NOT_ENFORCED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'PROTEIN_START_GAP_VIOLATION' then raise; end if;
  end;

  -- Exactly six hours is allowed.
  insert into public.appointments(
    tenant_id,customer_id,service_id,staff_id,starts_at,ends_at,status,price_amount
  ) values (
    '10000000-0000-0000-0000-000000000001',
    '40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001',
    '30000000-0000-0000-0000-000000000002',
    '2027-01-10 18:00:00+00','2027-01-10 21:00:00+00','confirmed',1000
  );

  -- A reschedule is validated by the same database guard.
  begin
    update public.appointments set starts_at = '2027-01-10 17:59:00+00', ends_at = '2027-01-10 20:59:00+00'
    where tenant_id = '10000000-0000-0000-0000-000000000001' and starts_at = '2027-01-10 18:00:00+00';
    raise exception 'PROTEIN_RESCHEDULE_CHECK_WAS_NOT_ENFORCED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'PROTEIN_START_GAP_VIOLATION' then raise; end if;
  end;


  -- Ordinary service overlap is not subject to the protein rule, but staff and salon capacity still apply.
  insert into public.appointments(
    tenant_id,customer_id,service_id,staff_id,starts_at,ends_at,status,price_amount
  ) values (
    '10000000-0000-0000-0000-000000000001',
    '40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002',
    '30000000-0000-0000-0000-000000000002',
    '2027-01-10 12:30:00+00','2027-01-10 13:30:00+00','confirmed',20
  );

  begin
    insert into public.appointments(
      tenant_id,customer_id,service_id,staff_id,starts_at,ends_at,status,price_amount
    ) values (
      '10000000-0000-0000-0000-000000000001',
      '40000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000002',
      '30000000-0000-0000-0000-000000000004',
      '2027-01-10 12:45:00+00','2027-01-10 13:45:00+00','confirmed',20
    );
    raise exception 'SALON_CAPACITY_CHECK_WAS_NOT_ENFORCED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'SALON_CAPACITY_EXCEEDED' then raise; end if;
  end;
  -- Cancelled protein bookings do not block a later start.
  insert into public.appointments(tenant_id,customer_id,service_id,staff_id,starts_at,ends_at,status,price_amount)
  values ('10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','2027-01-11 12:00:00+00','2027-01-11 15:00:00+00','confirmed',1000);
  update public.appointments set status = 'cancelled' where tenant_id = '10000000-0000-0000-0000-000000000001' and starts_at = '2027-01-11 12:00:00+00';
  insert into public.appointments(tenant_id,customer_id,service_id,staff_id,starts_at,ends_at,status,price_amount)
  values ('10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000002','2027-01-11 17:59:00+00','2027-01-11 20:59:00+00','confirmed',1000);

  -- Configured closed days reject appointments.
  begin
    insert into public.appointments(tenant_id,customer_id,service_id,staff_id,starts_at,ends_at,status,price_amount)
    values ('10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000004','2027-01-12 14:00:00+00','2027-01-12 15:00:00+00','confirmed',20);
    raise exception 'CLOSED_DAY_CHECK_WAS_NOT_ENFORCED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'BUSINESS_CLOSED' then raise; end if;
  end;

end $$;

reset role;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
do $$
declare new_id uuid; owner_count integer;
begin
  new_id := public.create_tenant_for_current_user('New Pilot Salon','new-pilot-salon');
  select count(*) into owner_count from public.memberships
    where tenant_id = new_id and user_id = auth.uid() and role = 'owner' and status = 'active';
  if owner_count <> 1 then raise exception 'TENANT_BOOTSTRAP_OWNER_MEMBERSHIP_FAILED'; end if;
end $$;
reset role;
select 'phase1_schema_tests_passed' as result;
