alter table public.ai_conversation_runs add column locked_at timestamptz;
update public.ai_conversation_runs set locked_at=started_at where status='processing';

create or replace function public.claim_ai_conversation_runs(p_limit integer default 20)
returns setof public.ai_conversation_runs
language plpgsql
security definer
set search_path=public,pg_temp
as $$
begin
 return query
 with candidates as(
  select id from public.ai_conversation_runs
  where (status='failed' and attempts<8 and finished_at<=now()+make_interval(secs=>-least(3600,30*(2^least(attempts,7))::integer)))
     or (status='processing' and locked_at<now()-interval '5 minutes')
  order by started_at,id
  for update skip locked
  limit least(greatest(coalesce(p_limit,20),1),100)
 )
 update public.ai_conversation_runs r
 set status='processing',attempts=r.attempts+1,started_at=now(),locked_at=now(),last_error=null
 from candidates c where r.id=c.id
 returning r.*;
end;
$$;
revoke all on function public.claim_ai_conversation_runs(integer) from public,authenticated;
grant execute on function public.claim_ai_conversation_runs(integer) to service_role;
