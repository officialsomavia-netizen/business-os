-- PostgreSQL integration tests for tenant isolation and trusted booking commands.
\set ON_ERROR_STOP on

insert into auth.users(id,email) values
 ('00000000-0000-0000-0000-000000000001','owner@alpha.test'),
 ('00000000-0000-0000-0000-000000000002','owner@beta.test'),
 ('00000000-0000-0000-0000-000000000003','third@alpha.test'),
 ('00000000-0000-0000-0000-000000000004','invitee@alpha.test')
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
insert into public.business_faqs(tenant_id,question,answer,locale) values('10000000-0000-0000-0000-000000000001','What are your hours?','We are open according to the weekly schedule.','en');
insert into public.products(id,tenant_id,name,sku,cost_price,sale_price,stock_on_hand,low_stock_threshold) values
 ('60000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','Shampoo','SH-001',10,25,5,2);
insert into public.channel_connections(id,tenant_id,channel,display_name,external_account_id,credential_secret_name,status) values
 ('70000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','whatsapp','Test WhatsApp','phone-test','TEST_WA_TOKEN','active');
insert into public.conversations(id,tenant_id,customer_id,channel,channel_connection_id,subject) values
 ('50000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001','whatsapp','70000000-0000-0000-0000-000000000001','Alpha conversation'),
 ('50000000-0000-0000-0000-000000000002','10000000-0000-0000-0000-000000000002','40000000-0000-0000-0000-000000000002','manual',null,'Beta conversation');

set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';

do $$
declare n integer; msg text; first_booking uuid; second_booking uuid; cancelled_booking uuid; sale_id uuid; expense_id uuid; invitation_token text; invitation_id uuid; status_booking uuid;
begin
  select count(*) into n from public.tenants;
  if n <> 1 then raise exception 'RLS_TENANT_READ_ISOLATION_FAILED: %', n; end if;
  select count(*) into n from public.customers;
  select count(*) into n from public.business_faqs;
  if n <> 1 then raise exception 'TENANT_FAQ_READ_FAILED: %',n; end if;
  if n <> 1 then raise exception 'RLS_CUSTOMER_READ_ISOLATION_FAILED: %', n; end if;
  -- Sales calculate from catalog prices and update inventory atomically.
  sale_id := public.create_product_sale(
    '10000000-0000-0000-0000-000000000001',null,
    '[{"productId":"60000000-0000-0000-0000-000000000001","quantity":2}]'::jsonb,'cash','Test sale');
  select count(*) into n from public.sales where id=sale_id and total_amount=50;
  if n <> 1 then raise exception 'SALE_TOTAL_NOT_DERIVED_FROM_CATALOG'; end if;
  select count(*) into n from public.products
    where id='60000000-0000-0000-0000-000000000001' and stock_on_hand=3;
  if n <> 1 then raise exception 'SALE_DID_NOT_DECREMENT_STOCK'; end if;
  begin
    update public.products set stock_on_hand=99
    where id='60000000-0000-0000-0000-000000000001';
    raise exception 'DIRECT_STOCK_BALANCE_UPDATE_WAS_ALLOWED';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.record_stock_movement(
      '10000000-0000-0000-0000-000000000001',
      '60000000-0000-0000-0000-000000000001','usage',-4,'overdraw test',10);
    raise exception 'NEGATIVE_STOCK_WAS_ALLOWED';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'INSUFFICIENT_STOCK' then raise; end if;
  end;
  status_booking := public.create_booking(
    '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000004',
    '2027-01-11 16:00+00');
  perform public.set_appointment_status('10000000-0000-0000-0000-000000000001',status_booking,'confirmed',null);
  perform public.set_appointment_status('10000000-0000-0000-0000-000000000001',status_booking,'in_progress',null);
  perform public.set_appointment_status('10000000-0000-0000-0000-000000000001',status_booking,'completed','test completed');
  if not exists(select 1 from public.appointments where id=status_booking and status='completed') then
    raise exception 'APPOINTMENT_STATUS_LIFECYCLE_FAILED';
  end if;
  expense_id := public.record_expense(
    '10000000-0000-0000-0000-000000000001','supplies','Test expense',75,'cash',now(),null);
  select count(*) into n from public.expenses where id=expense_id and amount=75;
  if n <> 1 then raise exception 'EXPENSE_RECORD_FAILED'; end if;

  select count(*) into n from public.conversations;
  if n <> 1 then raise exception 'RLS_CONVERSATION_READ_ISOLATION_FAILED: %', n; end if;
  perform public.set_conversation_handoff(
    '10000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000001',
    true,
    (select id from public.memberships where tenant_id='10000000-0000-0000-0000-000000000001' and user_id=auth.uid())
  );
  select count(*) into n from public.conversations
    where id='50000000-0000-0000-0000-000000000001' and human_takeover=true;
  if n <> 1 then raise exception 'CONVERSATION_HANDOFF_FAILED'; end if;
  begin
    perform public.queue_ai_message(
      '10000000-0000-0000-0000-000000000001',
      '50000000-0000-0000-0000-000000000001','AI should not reply during takeover','ai-test-blocked');
    raise exception 'AI_MESSAGE_IGNORED_HUMAN_TAKEOVER';
  exception when sqlstate 'P0001' then
    get stacked diagnostics msg = message_text;
    if msg <> 'HUMAN_TAKEOVER_ACTIVE' then raise; end if;
  end;
  perform public.queue_staff_message(
    '10000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000001','Human reply','staff-message-1');
  perform public.set_conversation_handoff(
    '10000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000001',false,null);
  begin
    insert into public.messages(tenant_id,conversation_id,direction,sender_type,body)
    values ('10000000-0000-0000-0000-000000000001','50000000-0000-0000-0000-000000000001','outbound','staff','unauthorized direct write');
    raise exception 'DIRECT_MESSAGE_WRITE_WAS_ALLOWED';
  exception when insufficient_privilege then null;
  end;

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

  -- Protein appointment: start-to-start gap applies salon-wide across employees.
  second_booking := public.create_booking(
    '10000000-0000-0000-0000-000000000001','40000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001',
    '2027-01-10 12:00+00',180,1200);
  select count(*) into n from public.get_available_slots(
    '10000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002','2027-01-10',
    '30000000-0000-0000-0000-000000000004',null,30,first_booking
  ) where starts_at='2027-01-10 12:00+00';
  if n=0 then raise exception 'RESCHEDULE_AVAILABILITY_DID_NOT_EXCLUDE_CURRENT_BOOKING'; end if;
  select count(*) into n from public.get_available_slots(
    '10000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001','2027-01-10',null,180,30
  ) where starts_at='2027-01-10 18:00+00';
  if n=0 then raise exception 'SIX_HOUR_BOUNDARY_NOT_RETURNED_BY_AVAILABILITY'; end if;
  select count(*) into n from public.get_available_slots(
    '10000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000001','2027-01-10',null,180,30
  ) where starts_at='2027-01-10 17:30+00';
  if n<>0 then raise exception 'PROTEIN_GAP_SLOT_WRONGLY_RETURNED'; end if;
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

  select count(*) into n from public.reminder_jobs
    where tenant_id='10000000-0000-0000-0000-000000000001'
      and appointment_id=first_booking and reminder_type='appointment_4h' and status='queued';
  if n <> 1 then raise exception 'APPOINTMENT_REMINDER_NOT_ENQUEUED'; end if;
  select count(*) into n from public.reminder_jobs
    where tenant_id='10000000-0000-0000-0000-000000000001'
      and appointment_id=cancelled_booking and status='cancelled';
  if n <> 1 then raise exception 'CANCELLED_BOOKING_REMINDER_NOT_CANCELLED'; end if;

  select count(*) into n from public.audit_events
    where tenant_id='10000000-0000-0000-0000-000000000001'
      and action in ('booking.created','booking.rescheduled','booking.cancelled');
  if n < 6 then raise exception 'BOOKING_AUDIT_EVENTS_MISSING: %',n; end if;
  select invitation_id,invitation_token into invitation_id,invitation_token
    from public.create_tenant_invitation('10000000-0000-0000-0000-000000000001','invitee@alpha.test','staff');
  perform set_config('test.invitation_token',invitation_token,false);

end $$;

-- A different email cannot redeem an invitation; the invited identity can.
reset role;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
do $$
declare msg text;
begin
  begin
    perform public.accept_tenant_invitation(current_setting('test.invitation_token'));
    raise exception 'INVITATION_EMAIL_MISMATCH_WAS_ALLOWED';
  exception when sqlstate '42501' then
    get stacked diagnostics msg = message_text;
    if msg <> 'INVITATION_EMAIL_MISMATCH' then raise; end if;
  end;
end $$;
reset role;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000004';
do $$
declare created_membership_id uuid; msg text;
begin
  created_membership_id:=public.accept_tenant_invitation(current_setting('test.invitation_token'));
  if not exists(select 1 from public.memberships where id=created_membership_id and role='staff' and status='active') then
    raise exception 'INVITATION_ACCEPTANCE_FAILED';
  end if;
  if not exists(select 1 from public.staff where public.staff.membership_id=created_membership_id and tenant_id='10000000-0000-0000-0000-000000000001') then
    raise exception 'STAFF_PROFILE_NOT_CREATED_ON_ACCEPTANCE';
  end if;
  begin
    perform public.set_appointment_status(
      '10000000-0000-0000-0000-000000000001',
      (select id from public.appointments where tenant_id='10000000-0000-0000-0000-000000000001' and starts_at='2027-01-11 16:00+00'),
      'confirmed',null);
    raise exception 'STAFF_WAS_ALLOWED_TO_CHANGE_APPOINTMENT_STATUS';
  exception when sqlstate '42501' then
    get stacked diagnostics msg = message_text;
    if msg <> 'MANAGER_REQUIRED' then raise; end if;
  end;
end $$;

-- Force one reminder due so the trusted worker claim/complete path is exercised.
reset role;
update public.reminder_jobs set due_at=now()
where appointment_id in (
  select id from public.appointments
  where tenant_id='10000000-0000-0000-0000-000000000001'
    and service_id='20000000-0000-0000-0000-000000000002'
    and starts_at='2027-01-10 12:00+00'
);
-- AI outbox access is restricted to the server-side service role.
set role service_role;
set request.jwt.claim.sub = '';
set request.jwt.claim.role = 'service_role';
do $$
declare conv_id uuid; msg_id uuid; duplicate_flag boolean; n integer;
begin
  select conversation_id,message_id,was_duplicate into conv_id,msg_id,duplicate_flag
  from public.ingest_whatsapp_message(
    '10000000-0000-0000-0000-000000000001',
    '70000000-0000-0000-0000-000000000001',
    'wamid.test.001','+212600000000','WhatsApp Client','Salam','text','payload-hash-test',now());
  if conv_id is null or msg_id is null or duplicate_flag then raise exception 'WHATSAPP_INGEST_FAILED'; end if;
  select was_duplicate into duplicate_flag from public.ingest_whatsapp_message(
    '10000000-0000-0000-0000-000000000001',
    '70000000-0000-0000-0000-000000000001',
    'wamid.test.001','+212600000000','WhatsApp Client','Salam','text','payload-hash-test',now());
  if not duplicate_flag then raise exception 'WHATSAPP_MESSAGE_NOT_DEDUPLICATED'; end if;
  select count(*) into n from public.messages where id=msg_id;
  if n<>1 then raise exception 'WHATSAPP_DUPLICATE_MESSAGE_CREATED'; end if;
end $$;
do $$
declare booking_id uuid;
begin
  booking_id:=public.create_booking_from_conversation(
    '10000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000001',
    '20000000-0000-0000-0000-000000000002',
    '30000000-0000-0000-0000-000000000004',
    '2027-01-11 14:00+00',null);
  if not exists(select 1 from public.appointments where id=booking_id and price_amount=20 and created_by is null) then
    raise exception 'AI_BOOKING_COMMAND_FAILED';
  end if;
  perform public.reschedule_booking_from_conversation(
    '10000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000001',booking_id,
    '2027-01-11 15:00+00','30000000-0000-0000-0000-000000000004');
  if not exists(select 1 from public.appointments where id=booking_id and starts_at='2027-01-11 15:00+00') then
    raise exception 'AI_RESCHEDULE_COMMAND_FAILED';
  end if;
  perform public.cancel_booking_from_conversation(
    '10000000-0000-0000-0000-000000000001',
    '50000000-0000-0000-0000-000000000001',booking_id,'customer test cancellation');
  if not exists(select 1 from public.appointments where id=booking_id and status='cancelled') then
    raise exception 'AI_CANCEL_COMMAND_FAILED';
  end if;
end $$;
select public.queue_ai_message(
  '10000000-0000-0000-0000-000000000001',
  '50000000-0000-0000-0000-000000000001','Automated reply','ai-message-1');
select public.queue_ai_message(
  '10000000-0000-0000-0000-000000000001',
  '50000000-0000-0000-0000-000000000001','Duplicate automated reply','ai-message-1');
do $worker$
declare outbound_job record; reminder_job record;
begin
  select * into outbound_job from public.claim_outbound_message_jobs(10) limit 1;
  if outbound_job.id is null then raise exception 'OUTBOUND_WORKER_CLAIM_FAILED'; end if;
  perform public.complete_outbound_message_job(outbound_job.id,'provider-msg-test');
  perform public.update_message_delivery_status(
    '10000000-0000-0000-0000-000000000001','provider-msg-test','delivered');
  select * into reminder_job from public.claim_due_reminder_jobs(10) limit 1;
  if reminder_job.id is null then raise exception 'REMINDER_WORKER_CLAIM_FAILED'; end if;
  perform public.complete_reminder_job(reminder_job.id);
end $worker$;
reset role;
do $$
declare n integer;
begin
  select count(*) into n from public.outbound_message_jobs
    where tenant_id='10000000-0000-0000-0000-000000000001';
  if n <> 4 then raise exception 'OUTBOUND_MESSAGE_JOBS_MISSING: %',n; end if;
end $$;

reset role;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
do $$
declare n integer;
begin
  select count(*) into n from public.messages
    where tenant_id='10000000-0000-0000-0000-000000000001';
  if n <> 5 then raise exception 'MESSAGE_IDEMPOTENCY_FAILED: %',n; end if;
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
  select count(*) into owner_count from public.business_hours where tenant_id=new_id;
  if owner_count <> 7 then raise exception 'TENANT_DEFAULT_BUSINESS_HOURS_MISSING: %',owner_count; end if;
end $$;
reset role;
select 'phase1_schema_tests_passed' as result;
