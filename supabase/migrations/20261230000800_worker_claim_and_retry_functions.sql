-- Durable worker primitives: leases, SKIP LOCKED claims, bounded retries and dead-letter states.
create or replace function public.claim_outbound_message_jobs(p_limit integer default 20)
returns setof public.outbound_message_jobs
language plpgsql
security definer
set search_path=public,pg_temp
as $$
begin
  return query
  with candidates as (
    select id from public.outbound_message_jobs
    where (status in ('queued','failed') and available_at<=now())
       or (status='processing' and locked_at<now()-interval '5 minutes')
    order by available_at,id
    for update skip locked
    limit least(greatest(coalesce(p_limit,20),1),100)
  )
  update public.outbound_message_jobs j
  set status='processing',attempts=j.attempts+1,locked_at=now(),last_error=null
  from candidates c where j.id=c.id
  returning j.*;
end;
$$;

create or replace function public.complete_outbound_message_job(p_job_id bigint,p_provider_message_id text)
returns void
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare job public.outbound_message_jobs%rowtype;
begin
  select * into job from public.outbound_message_jobs where id=p_job_id for update;
  if not found then raise exception 'OUTBOUND_JOB_NOT_FOUND' using errcode='P0001'; end if;
  update public.messages set delivery_status='sent',provider_message_id=nullif(p_provider_message_id,'')
  where tenant_id=job.tenant_id and id=job.message_id;
  update public.outbound_message_jobs set status='sent',locked_at=null,last_error=null where id=p_job_id;
end;
$$;

create or replace function public.fail_outbound_message_job(p_job_id bigint,p_error text)
returns void
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare job public.outbound_message_jobs%rowtype; next_status text;
begin
  select * into job from public.outbound_message_jobs where id=p_job_id for update;
  if not found then raise exception 'OUTBOUND_JOB_NOT_FOUND' using errcode='P0001'; end if;
  next_status:=case when job.attempts>=8 then 'dead_letter' else 'failed' end;
  update public.outbound_message_jobs
  set status=next_status,locked_at=null,last_error=left(coalesce(p_error,'unknown delivery error'),1000),
      available_at=now()+make_interval(secs=>least(3600,30*(2^least(job.attempts,7))::integer))
  where id=p_job_id;
  update public.messages set delivery_status='failed'
  where tenant_id=job.tenant_id and id=job.message_id;
end;
$$;

create or replace function public.claim_due_reminder_jobs(p_limit integer default 50)
returns setof public.reminder_jobs
language plpgsql
security definer
set search_path=public,pg_temp
as $$
begin
  return query
  with candidates as (
    select id from public.reminder_jobs
    where (status in ('queued','failed') and due_at<=now())
       or (status='processing' and locked_at<now()-interval '5 minutes')
    order by due_at,id
    for update skip locked
    limit least(greatest(coalesce(p_limit,50),1),200)
  )
  update public.reminder_jobs j
  set status='processing',attempts=j.attempts+1,locked_at=now(),last_error=null
  from candidates c where j.id=c.id
  returning j.*;
end;
$$;

create or replace function public.complete_reminder_job(p_job_id bigint)
returns void
language plpgsql
security definer
set search_path=public,pg_temp
as $$
begin
  update public.reminder_jobs set status='sent',sent_at=now(),locked_at=null,last_error=null
  where id=p_job_id and status='processing';
  if not found then raise exception 'REMINDER_JOB_NOT_PROCESSING' using errcode='P0001'; end if;
end;
$$;

create or replace function public.fail_reminder_job(p_job_id bigint,p_error text)
returns void
language plpgsql
security definer
set search_path=public,pg_temp
as $$
declare job public.reminder_jobs%rowtype; next_status text;
begin
  select * into job from public.reminder_jobs where id=p_job_id for update;
  if not found then raise exception 'REMINDER_JOB_NOT_FOUND' using errcode='P0001'; end if;
  next_status:=case when job.attempts>=8 then 'dead_letter' else 'failed' end;
  update public.reminder_jobs
  set status=next_status,locked_at=null,last_error=left(coalesce(p_error,'unknown reminder error'),1000),
      due_at=now()+make_interval(secs=>least(3600,30*(2^least(job.attempts,7))::integer))
  where id=p_job_id;
end;
$$;

revoke all on function public.claim_outbound_message_jobs(integer) from public,authenticated;
revoke all on function public.complete_outbound_message_job(bigint,text) from public,authenticated;
revoke all on function public.fail_outbound_message_job(bigint,text) from public,authenticated;
revoke all on function public.claim_due_reminder_jobs(integer) from public,authenticated;
revoke all on function public.complete_reminder_job(bigint) from public,authenticated;
revoke all on function public.fail_reminder_job(bigint,text) from public,authenticated;
grant execute on function public.claim_outbound_message_jobs(integer) to service_role;
grant execute on function public.complete_outbound_message_job(bigint,text) to service_role;
grant execute on function public.fail_outbound_message_job(bigint,text) to service_role;
grant execute on function public.claim_due_reminder_jobs(integer) to service_role;
grant execute on function public.complete_reminder_job(bigint) to service_role;
grant execute on function public.fail_reminder_job(bigint,text) to service_role;
