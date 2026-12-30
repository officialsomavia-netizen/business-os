create or replace function public.cancel_claimed_reminder_job(p_job_id bigint)
returns void
language plpgsql
security definer
set search_path=public,pg_temp
as $$
begin
 update public.reminder_jobs set status='cancelled',locked_at=null,last_error=null
 where id=p_job_id and status='processing';
 if not found then raise exception 'REMINDER_JOB_NOT_PROCESSING' using errcode='P0001'; end if;
end;
$$;
revoke all on function public.cancel_claimed_reminder_job(bigint) from public,authenticated;
grant execute on function public.cancel_claimed_reminder_job(bigint) to service_role;
