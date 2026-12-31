-- PostgreSQL integration tests for tenant isolation and trusted booking commands.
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

insert into public.services(id,tenant_id,name,price_amount,price_type,duration_minutes,is_protein) values
 ('20000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','Protein',1000,'starting_at',180,true),
 ('20000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000001','Cut',20,'fixed',60,false),
 ('20000000-0000-0000-0000-000000000003','10000000-0000-0000-0000-000000000002','Beta cut',20,'fixed',60,false),
 ('20000000-0000-0000-0000-000000000004','10000000-0000-0000-0000-000000000001','Tefran',50,'fixed',60,false);

insert into public.staff(id,tenant_id,display_name) values
 ('30000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','Staff A'),
 ('30000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000001','Staff B'),
 ('30000000-0000-0000-0000-000000000004','10000000-0000-0000-0000-000000000001','Staff C'),
 ('30000000-0000-0000-0000-000000000005','10000000-0000-0000-0000-000000000001','Inactive staff'),
 ('30000000-0000-0000-0000-000000000006','10000000-0000-0000-0000-000000000001','Staff D'),
 ('30000000-0000-0000-0000-000000000003','10000000-0000-0000-0000-000000000002','Staff Beta');
update public.staff set is_active=false where id='30000000-0000-0000-0000-000000000005';
insert into public.staff_skills(tenant_id,staff_id,service_id) values
 ('10000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000004');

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
declare n integer; msg text; first_booking uuid; second_booking uuid; cancelled_booking uuid;
begin
  select count(*) into n from public.tenants;
  if n <> 1 then raise exception 'RLS_TENANT_READ_ISOLATION_FAILED: %', n; end if;
  select count(*) into n from public.customers;
  if n <> 1 then raise exception 'RLS_CUSTOMER_READ_ISOLATION_FAILED: %', n; end if;

  begin
    insert into public.customers(tenant_id,full_name)
    values ('10000000-0000-0000-0000-000000000002','Cross-tenant write');
    raise exception 'RLS_CROSS_TENANT_WRITE_WAS_ALLOWED';
  exception when sqlstate '42501' then null;
  end;

  -- Authenticated clients cannot bypass validated booking RPCs with direct table writes.
  begin
    insert into public.appointments(tenant_id,customer_id,service_id,staff_id,starts_at,ends_at,status,price_amount)
    values ('10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000001',
      '2027-01-10 12:00+00','2027-01-10 13:00+00','confirmed',999);
    raise exception 'DIRECT_APPOINTMENT_WRITE_WAS_ALLOWED';
  exception when insufficient_privilege then null;
  end;

  -- Fixed price and ordinary duration are derived from the service record.
  first_booking := public.create_booking(
    '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000004',
    '2027-01-10 12:00+00');
  select count(*) into n from public.appointments
    where id=first_booking and price_amount=20 and ends_at='2027-01-10 13:00+00';
  if n <> 1 then raise exception 'SERVER_PRICE_OR_DURATION_DERIVATION_FAILED'; end if;

  -- Completion is explicit, permission-gated, and permanently audited.
  perform public.complete_booking(
    '10000000-0000-0000-0000-000000000001', first_booking
  );
  select count(*) into n from public.appointments
    where id=first_booking and status='completed';
  if n <> 1 then raise exception 'BOOKING_COMPLETION_STATUS_FAILED'; end if;
  select count(*) into n from public.audit_events
    where entity_id=first_booking and action='booking.completed';
  if n <> 1 then raise exception 'BOOKING_COMPLETION_AUDIT_MISSING'; end if;
  begin
    perform public.complete_booking(
      '10000000-0000-0000-0000-000000000001', first_booking
    );
    raise exception 'COMPLETED_BOOKING_WAS_COMPLETED_TWICE';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'BOOKING_NOT_COMPLETABLE' then raise; end if;
  end;

  -- Protein appointment: start-to-start gap applies salon-wide across employees.
  second_booking := public.create_booking(
    '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001',
    '2027-01-10 12:00+00',180,1200);
  begin
    perform public.create_booking(
      '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000002',
      '2027-01-10 17:59+00',180,1200);
    raise exception 'PROTEIN_GAP_CHECK_WAS_NOT_ENFORCED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'PROTEIN_START_GAP_VIOLATION' then raise; end if;
  end;

  -- Exactly six hours is allowed. (The protein duration may overlap the prior end.)
  second_booking := public.create_booking(
    '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000002',
    '2027-01-10 18:00+00',180,1200);

  -- Exact duration boundaries: 119 and 241 minutes are rejected; 120 and 240 are accepted.
  begin
    perform public.create_booking(
      '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001',
      '2027-01-17 12:00+00',119,1200);
    raise exception 'PROTEIN_119_MINUTES_WAS_ALLOWED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'PROTEIN_DURATION_INVALID' then raise; end if;
  end;
  perform public.create_booking(
    '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001',
    '2027-01-17 12:00+00',120,1200);
  begin
    perform public.create_booking(
      '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001',
      '2027-01-18 12:00+00',241,1200);
    raise exception 'PROTEIN_241_MINUTES_WAS_ALLOWED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'PROTEIN_DURATION_INVALID' then raise; end if;
  end;
  perform public.create_booking(
    '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001',
    '2027-01-18 12:00+00',240,1200);

  -- Reschedule is guarded by the same six-hour database invariant.
  begin
    perform public.reschedule_booking(
      '10000000-0000-0000-0000-000000000001',second_booking,'2027-01-10 17:59+00');
    raise exception 'PROTEIN_RESCHEDULE_CHECK_WAS_NOT_ENFORCED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'PROTEIN_START_GAP_VIOLATION' then raise; end if;
  end;

  -- Cancelled protein bookings no longer reserve the six-hour start window.
  cancelled_booking := public.create_booking(
    '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001',
    '2027-01-11 12:00+00',180,1200);
  perform public.cancel_booking('10000000-0000-0000-0000-000000000001',cancelled_booking,'test cancellation');
  perform public.create_booking(
    '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000002',
    '2027-01-11 17:59+00',180,1200);

  -- Capacity: two active clients already overlap, so a third is rejected.
  perform public.create_booking(
    '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000001',
    '2027-01-10 21:00+00');
  perform public.create_booking(
    '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000002',
    '2027-01-10 21:15+00');
  begin
    perform public.create_booking(
      '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000006',
      '2027-01-10 21:30+00');
    raise exception 'SALON_CAPACITY_CHECK_WAS_NOT_ENFORCED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'SALON_CAPACITY_EXCEEDED' then raise; end if;
  end;

  -- Explicitly assigned specialist only: other staff cannot take that service.
  begin
    perform public.create_booking(
      '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000004','30000000-0000-0000-0000-000000000002',
      '2027-01-10 16:00+00');
    raise exception 'STAFF_SKILL_CHECK_WAS_NOT_ENFORCED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'STAFF_NOT_QUALIFIED' then raise; end if;
  end;

  begin
    perform public.create_booking(
      '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000005',
      '2027-01-10 16:00+00');
    raise exception 'INACTIVE_STAFF_CHECK_WAS_NOT_ENFORCED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'STAFF_NOT_AVAILABLE' then raise; end if;
  end;

  -- Closed day and outside-hours checks.
  begin
    perform public.create_booking(
      '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000004',
      '2027-01-12 14:00+00');
    raise exception 'CLOSED_DAY_CHECK_WAS_NOT_ENFORCED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'BUSINESS_CLOSED' then raise; end if;
  end;

  begin
    perform public.create_booking(
      '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000004',
      '2027-01-10 22:30+00');
    raise exception 'OUTSIDE_HOURS_CHECK_WAS_NOT_ENFORCED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'OUTSIDE_OPENING_HOURS' then raise; end if;
  end;

  -- Fixed-price override and under-floor starting price are rejected.
  begin
    perform public.create_booking(
      '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000004',
      '2027-01-10 16:00+00',null,999);
    raise exception 'FIXED_PRICE_OVERRIDE_WAS_ALLOWED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'FIXED_PRICE_CANNOT_BE_OVERRIDDEN' then raise; end if;
  end;
  begin
    perform public.create_booking(
      '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000004',
      '2027-01-13 14:00+00',180,900);
    raise exception 'PRICE_FLOOR_CHECK_WAS_NOT_ENFORCED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'PRICE_BELOW_STARTING_AMOUNT' then raise; end if;
  end;

  -- A sole active owner cannot demote or suspend their own membership.
  begin
    update public.memberships set role='manager'
    where tenant_id='10000000-0000-0000-0000-000000000001'
      and user_id='00000000-0000-0000-0000-000000000001';
    raise exception 'LAST_OWNER_REMOVAL_WAS_ALLOWED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'TENANT_MUST_RETAIN_ACTIVE_OWNER' then raise; end if;
  end;

  -- Final active owner cannot be deleted or suspended.
  begin
    delete from public.memberships
    where tenant_id='10000000-0000-0000-0000-000000000001'
      and user_id='00000000-0000-0000-0000-000000000001';
    raise exception 'LAST_OWNER_DELETE_WAS_ALLOWED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'TENANT_MUST_RETAIN_ACTIVE_OWNER' then raise; end if;
  end;
  begin
    update public.memberships set status='suspended'
    where tenant_id='10000000-0000-0000-0000-000000000001'
      and user_id='00000000-0000-0000-0000-000000000001';
    raise exception 'LAST_OWNER_SUSPENSION_WAS_ALLOWED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'TENANT_MUST_RETAIN_ACTIVE_OWNER' then raise; end if;
  end;

  select count(*) into n from public.audit_events
    where tenant_id='10000000-0000-0000-0000-000000000001'
      and action in ('booking.created','booking.rescheduled','booking.cancelled');
  if n < 6 then raise exception 'BOOKING_AUDIT_EVENTS_MISSING: %',n; end if;
end $$;

reset role;

-- A staff member is linked to one staff profile. Staff may complete only
-- their own assigned booking; they may not cancel or reschedule bookings.
insert into public.memberships(tenant_id,user_id,role)
values ('10000000-0000-0000-0000-000000000001',
        '00000000-0000-0000-0000-000000000003','staff');
update public.staff
set membership_id = (
  select id from public.memberships
  where tenant_id='10000000-0000-0000-0000-000000000001'
    and user_id='00000000-0000-0000-0000-000000000003'
)
where id='30000000-0000-0000-0000-000000000001';

-- Staff can work with customer records but cannot delete customer history.
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
do $customerperm$
declare affected integer;
begin
  delete from public.customers
  where id='40000000-0000-0000-0000-000000000001';
  get diagnostics affected = row_count;
  if affected <> 0 then raise exception 'STAFF_CUSTOMER_DELETE_WAS_ALLOWED'; end if;
end $customerperm$;
reset role;

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
do $stafftest$
declare assigned_booking uuid; other_booking uuid; msg text;
begin
  assigned_booking := public.create_booking(
    '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000001',
    '2027-01-25 12:00+00');
  other_booking := public.create_booking(
    '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000002',
    '2027-01-25 12:00+00');
  perform set_config('test.assigned_booking',assigned_booking::text,false);
  perform set_config('test.other_booking',other_booking::text,false);
end $stafftest$;

reset role;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
do $stafftest$
declare assigned_booking uuid; other_booking uuid; msg text;
begin
  assigned_booking := current_setting('test.assigned_booking')::uuid;
  other_booking := current_setting('test.other_booking')::uuid;

  begin
    perform public.create_booking(
      '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
      '20000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000002',
      '2027-01-26 12:00+00');
    raise exception 'STAFF_CREATED_BOOKING_FOR_ANOTHER_EMPLOYEE';
  exception when sqlstate '42501' then
    get stacked diagnostics msg = message_text;
    if msg <> 'STAFF_CAN_ONLY_CREATE_OWN_BOOKINGS' then raise; end if;
  end;

  begin
    perform public.cancel_booking(
      '10000000-0000-0000-0000-000000000001',assigned_booking,'staff cancel');
    raise exception 'STAFF_CANCEL_WAS_ALLOWED';
  exception when sqlstate '42501' then
    get stacked diagnostics msg = message_text;
    if msg <> 'STAFF_BOOKING_UPDATE_FORBIDDEN' then raise; end if;
  end;

  begin
    perform public.reschedule_booking(
      '10000000-0000-0000-0000-000000000001',assigned_booking,'2027-01-25 13:00+00');
    raise exception 'STAFF_RESCHEDULE_WAS_ALLOWED';
  exception when sqlstate '42501' then
    get stacked diagnostics msg = message_text;
    if msg <> 'STAFF_BOOKING_UPDATE_FORBIDDEN' then raise; end if;
  end;

  perform public.complete_booking(
    '10000000-0000-0000-0000-000000000001',assigned_booking);

  begin
    perform public.complete_booking(
      '10000000-0000-0000-0000-000000000001',other_booking);
    raise exception 'STAFF_COMPLETED_UNASSIGNED_BOOKING';
  exception when sqlstate '42501' then
    get stacked diagnostics msg = message_text;
    if msg <> 'STAFF_CAN_ONLY_COMPLETE_ASSIGNED_BOOKINGS' then raise; end if;
  end;
end $stafftest$;

reset role;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
do $stafftest$
declare new_id uuid; owner_count integer;
begin
  new_id := public.create_tenant_for_current_user('New Pilot Salon','new-pilot-salon');
  select count(*) into owner_count from public.memberships
    where tenant_id = new_id and user_id = auth.uid() and role = 'owner' and status = 'active';
  if owner_count <> 1 then raise exception 'TENANT_BOOTSTRAP_OWNER_MEMBERSHIP_FAILED'; end if;
end $stafftest$;
reset role;
select 'phase1_schema_tests_passed' as result;
