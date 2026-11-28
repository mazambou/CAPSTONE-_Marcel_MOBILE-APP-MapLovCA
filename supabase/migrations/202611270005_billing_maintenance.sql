-- Mission 2 only. No scheduler is installed or enabled by this migration.
-- The validated founding VIP promotion and its 1,000-account rule are untouched.
begin;

alter table private.google_play_purchases add column verification_attempts integer not null default 0;

create table private.platinum_benefit_policy (
  singleton boolean primary key default true check(singleton),
  unused_policy text not null default 'expire' check(unused_policy in ('expire','carry')),
  effective_from timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
insert into private.platinum_benefit_policy(singleton) values(true);
create table private.platinum_benefit_memberships (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  anchor_at timestamptz not null,
  covered_until timestamptz not null,
  next_cycle integer not null default 0 check(next_cycle>=0),
  next_due_at timestamptz not null,
  updated_at timestamptz not null default now()
);
create table private.platinum_monthly_allocations (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  subscription_id uuid references public.subscriptions(id) on delete set null,
  anchor_at timestamptz not null,
  cycle integer not null check(cycle>=0),
  starts_at timestamptz not null,
  ends_at timestamptz not null check(ends_at>starts_at),
  expires_at timestamptz,
  unused_policy text not null check(unused_policy in ('expire','carry')),
  boosts_remaining integer not null default 4 check(boosts_remaining between 0 and 4),
  super_likes_remaining integer not null default 30 check(super_likes_remaining between 0 and 30),
  created_at timestamptz not null default now(),
  unique(user_id,anchor_at,cycle)
);
create index platinum_benefits_expiry on private.platinum_monthly_allocations(user_id,expires_at);
alter table public.payment_entitlements alter column purchase_id drop not null;
alter table public.payment_entitlements add column platinum_allocation_id uuid
  references private.platinum_monthly_allocations(id) on delete cascade;
alter table public.payment_entitlements add constraint payment_entitlement_source
  check((purchase_id is not null) <> (platinum_allocation_id is not null));
create table private.platinum_boost_activations (
  user_id uuid not null references public.profiles(id) on delete cascade,
  request_id uuid not null,
  entitlement_id uuid not null references public.payment_entitlements(id) on delete cascade,
  primary key(user_id,request_id)
);

create table private.google_voided_scan (
  singleton boolean primary key default true check(singleton),
  watermark timestamptz,
  window_start timestamptz,
  window_end timestamptz,
  page_token text,
  lease_id uuid,
  lease_until timestamptz,
  last_success_at timestamptz,
  last_error_code text
);
insert into private.google_voided_scan(singleton) values(true);
create table private.google_voided_events (
  id text primary key,
  purchase_token text not null,
  order_id text not null,
  voided_at timestamptz not null,
  quantity integer check(quantity>0),
  state text not null default 'pending' check(state in ('pending','processed','review')),
  attempts integer not null default 0,
  next_attempt_at timestamptz not null default now(),
  last_error_code text,
  received_at timestamptz not null default now()
);
create index google_voided_retry on private.google_voided_events(state,next_attempt_at);
create table private.billing_job_runs (
  id uuid primary key default gen_random_uuid(),
  task text not null check(task in ('all','google','refunds','platinum')),
  started_at timestamptz not null default now(),
  finished_at timestamptz,
  state text not null default 'running' check(state in ('running','completed','failed')),
  result jsonb not null default '{}'
);
do $$ declare name text; begin
  foreach name in array array['platinum_benefit_policy','platinum_benefit_memberships',
    'platinum_monthly_allocations','platinum_boost_activations','google_voided_scan',
    'google_voided_events','billing_job_runs'] loop
    execute format('alter table private.%I enable row level security',name);
    execute format('revoke all on table private.%I from public,anon,authenticated,service_role',name);
  end loop;
end $$;

-- Only unused monthly units expire. Paid allocations and active Boosts are independent.
create function private.expire_platinum_benefits(owner_id uuid)
returns void language plpgsql security definer set search_path='' as $$
declare units bigint; live_platinum boolean;
begin
  perform pg_advisory_xact_lock(hashtextextended('maplov-entitlement:'||owner_id::text,0));
  perform 1 from public.user_consumable_balances where user_id=owner_id for update;
  select exists(select 1 from public.subscriptions s where s.user_id=owner_id and s.tier='platinum'
    and s.status in ('active','cancelled') and (s.is_current or s.provider in ('google','apple','stripe','paypal','flutterwave'))
    and coalesce(s.current_period_start,s.created_at)<=now() and (s.current_period_end is null or s.current_period_end>now()))
    into live_platinum;
  select coalesce(sum(super_likes_remaining),0) into units
  from private.platinum_monthly_allocations where user_id=owner_id
    and (expires_at<=now() or (unused_policy='expire' and not live_platinum));
  update private.platinum_monthly_allocations set super_likes_remaining=0,boosts_remaining=0
  where user_id=owner_id and (expires_at<=now() or (unused_policy='expire' and not live_platinum));
  update public.user_consumable_balances set super_likes_balance=greatest(0,super_likes_balance-units),updated_at=now()
  where user_id=owner_id and units>0;
end $$;
revoke all on function private.expire_platinum_benefits(uuid) from public,anon,authenticated,service_role;

create function public.allocate_platinum_monthly_benefits(limit_value integer default 100)
returns jsonb language plpgsql security definer set search_path='' set timezone='UTC' as $$
declare candidate record; membership private.platinum_benefit_memberships%rowtype;
  source public.subscriptions%rowtype; policy private.platinum_benefit_policy%rowtype;
  cycle_start timestamptz; cycle_end timestamptz; expiry timestamptz;
  new_id uuid; granted integer:=0; checked integer:=0; iterations integer;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  select * into policy from private.platinum_benefit_policy where singleton;
  -- No historical gifts before this feature's explicit effective date.
  for candidate in
    select distinct s.user_id,coalesce(m.next_due_at,policy.effective_from) as due
    from public.subscriptions s left join private.platinum_benefit_memberships m on m.user_id=s.user_id
    join public.profiles p on p.id=s.user_id and p.status='active'
    where s.tier='platinum' and s.status in ('active','cancelled')
      and (s.is_current or s.provider in ('google','apple','stripe','paypal','flutterwave'))
      and coalesce(s.current_period_start,s.created_at)<=now()
      and (s.current_period_end is null or s.current_period_end>now())
      and (m.next_due_at is null or m.next_due_at<=now() or m.covered_until<=now())
    order by due limit greatest(1,least(limit_value,500))
  loop
    perform pg_advisory_xact_lock(hashtextextended('maplov-entitlement:'||candidate.user_id::text,0));
    select * into source from public.subscriptions s where s.user_id=candidate.user_id
      and s.tier='platinum' and s.status in ('active','cancelled')
      and (s.is_current or s.provider in ('google','apple','stripe','paypal','flutterwave'))
      and coalesce(s.current_period_start,s.created_at)<=now()
      and (s.current_period_end is null or s.current_period_end>now())
      order by s.current_period_end desc nulls first,s.created_at limit 1 for update;
    if source.id is null then continue; end if;
    select * into membership from private.platinum_benefit_memberships where user_id=candidate.user_id for update;
    if membership.user_id is null then
      insert into private.platinum_benefit_memberships(user_id,anchor_at,covered_until,next_due_at)
      values(candidate.user_id,greatest(coalesce(source.current_period_start,source.created_at),policy.effective_from),
        coalesce(source.current_period_end,'infinity'),policy.effective_from)
      returning * into membership;
    elsif membership.covered_until<coalesce(source.current_period_start,source.created_at)
      and not exists(select 1 from private.platinum_monthly_allocations a
        where a.user_id=candidate.user_id and a.ends_at>coalesce(source.current_period_start,source.created_at)) then
      update private.platinum_benefit_memberships set anchor_at=greatest(coalesce(source.current_period_start,source.created_at),policy.effective_from),next_cycle=0
      where user_id=candidate.user_id returning * into membership;
    end if;
    checked:=checked+1; iterations:=0;
    loop
      cycle_start:=membership.anchor_at+make_interval(months=>membership.next_cycle);
      cycle_end:=membership.anchor_at+make_interval(months=>membership.next_cycle+1);
      exit when cycle_start>now() or cycle_start>=coalesce(source.current_period_end,'infinity') or iterations>=24;
      expiry:=case when policy.unused_policy='expire' then least(cycle_end,coalesce(source.current_period_end,'infinity')) else null end;
      if expiry is null or expiry>now() then
        new_id:=null;
        insert into private.platinum_monthly_allocations(user_id,subscription_id,anchor_at,cycle,starts_at,ends_at,expires_at,unused_policy)
        values(candidate.user_id,source.id,membership.anchor_at,membership.next_cycle,cycle_start,cycle_end,expiry,policy.unused_policy)
        on conflict(user_id,anchor_at,cycle) do nothing returning id into new_id;
        if new_id is not null then
          insert into public.user_consumable_balances(user_id,super_likes_balance) values(candidate.user_id,30)
          on conflict(user_id) do update set super_likes_balance=public.user_consumable_balances.super_likes_balance+30,updated_at=now();
          granted:=granted+1;
        end if;
      end if;
      membership.next_cycle:=membership.next_cycle+1; iterations:=iterations+1;
    end loop;
    update private.platinum_benefit_memberships set next_cycle=membership.next_cycle,
      next_due_at=membership.anchor_at+make_interval(months=>membership.next_cycle),
      covered_until=coalesce(source.current_period_end,'infinity'),updated_at=now() where user_id=candidate.user_id;
  end loop;
  for candidate in select distinct user_id from private.platinum_monthly_allocations
    where unused_policy='expire' and (super_likes_remaining>0 or boosts_remaining>0)
      and (expires_at<=now() or not exists(select 1 from public.subscriptions s
        where s.user_id=platinum_monthly_allocations.user_id and s.tier='platinum'
          and s.status in ('active','cancelled')
          and (s.is_current or s.provider in ('google','apple','stripe','paypal','flutterwave'))
          and coalesce(s.current_period_start,s.created_at)<=now()
          and (s.current_period_end is null or s.current_period_end>now()))) limit 1000 loop
    perform private.expire_platinum_benefits(candidate.user_id);
  end loop;
  return jsonb_build_object('checked',checked,'granted',granted);
end $$;
revoke all on function public.allocate_platinum_monthly_benefits(integer) from public,anon,authenticated;
grant execute on function public.allocate_platinum_monthly_benefits(integer) to service_role;

-- Expiring membership gifts are spent before the existing Google paid buckets.
create or replace function private.allocate_google_super_like_spend()
returns trigger language plpgsql security definer set search_path='' as $$
declare selected_id uuid;
begin
  select id into selected_id from private.platinum_monthly_allocations where user_id=new.user_id
    and super_likes_remaining>0 and (expires_at is null or expires_at>now())
    order by expires_at nulls last,created_at,id limit 1 for update;
  if selected_id is not null then
    update private.platinum_monthly_allocations set super_likes_remaining=super_likes_remaining-1 where id=selected_id;
  else
    select purchase_id into selected_id from private.google_credit_allocations
      where user_id=new.user_id and remaining_units>0 order by created_at,purchase_id limit 1 for update;
    if selected_id is not null then
      update private.google_credit_allocations set remaining_units=remaining_units-1 where purchase_id=selected_id;
    end if;
  end if;
  return new;
end $$;
do $$ declare definition text; begin
  definition:=pg_get_functiondef('public.toggle_my_photo_super_like(uuid)'::regprocedure);
  definition:=replace(definition,'  if auth.uid() is null then raise exception ''Authentication required''; end if;',
    '  if auth.uid() is null then raise exception ''Authentication required''; end if;'||chr(10)||
    '  perform private.expire_platinum_benefits(auth.uid());');
  if position('perform private.expire_platinum_benefits' in definition)=0 then raise exception 'Unknown Super Like spending implementation'; end if;
  execute definition;
end $$;

create function public.my_platinum_benefits()
returns jsonb language plpgsql security definer set search_path='' as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  perform private.expire_platinum_benefits(auth.uid());
  return (select jsonb_build_object('boosts',coalesce(sum(boosts_remaining),0),
    'super_likes',coalesce(sum(super_likes_remaining),0),'boost_seconds',1800)
    from private.platinum_monthly_allocations where user_id=auth.uid()
      and (expires_at is null or expires_at>now()));
end $$;
create function public.activate_my_platinum_boost(request_id_value uuid)
returns uuid language plpgsql security definer set search_path='' as $$
declare allocation_id uuid; result_id uuid; start_time timestamptz;
begin
  if auth.uid() is null or request_id_value is null then raise exception 'Authentication required'; end if;
  if not exists(select 1 from public.profiles where id=auth.uid() and status='active') then raise exception 'Account unavailable'; end if;
  perform private.expire_platinum_benefits(auth.uid());
  select entitlement_id into result_id from private.platinum_boost_activations where user_id=auth.uid() and request_id=request_id_value;
  if result_id is not null then return result_id; end if;
  select id into allocation_id from private.platinum_monthly_allocations where user_id=auth.uid() and boosts_remaining>0
    and (expires_at is null or expires_at>now()) order by expires_at nulls last,created_at,id limit 1 for update;
  if allocation_id is null then raise exception 'No Platinum Boost credit available'; end if;
  select greatest(now(),coalesce(max(expires_at),now())) into start_time from public.payment_entitlements
    where user_id=auth.uid() and entitlement_kind='boost';
  insert into public.payment_entitlements(user_id,platinum_allocation_id,entitlement_kind,product_id,starts_at,expires_at)
    values(auth.uid(),allocation_id,'boost','platinum_monthly_boost_30min',start_time,start_time+interval '30 minutes') returning id into result_id;
  update private.platinum_monthly_allocations set boosts_remaining=boosts_remaining-1 where id=allocation_id;
  insert into private.platinum_boost_activations values(auth.uid(),request_id_value,result_id);
  return result_id;
end $$;
revoke all on function public.my_platinum_benefits(),public.activate_my_platinum_boost(uuid) from public,anon;
grant execute on function public.my_platinum_benefits(),public.activate_my_platinum_boost(uuid) to authenticated;

create function public.google_voided_scan_claim()
returns jsonb language plpgsql security definer set search_path='' as $$
declare scan private.google_voided_scan%rowtype; lease uuid:=gen_random_uuid();
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  select * into scan from private.google_voided_scan where singleton for update;
  if scan.lease_until>now() then return jsonb_build_object('busy',true); end if;
  if scan.window_start<now()-interval '30 days' then
    scan.window_start:=null; scan.page_token:=null;
  end if;
  update private.google_voided_scan set lease_id=lease,lease_until=now()+interval '3 minutes',
    window_start=coalesce(scan.window_start,greatest(now()-interval '30 days'+interval '1 minute',coalesce(scan.watermark-interval '1 day',now()-interval '30 days'+interval '1 minute'))),
    window_end=case when scan.window_start is null then now() else scan.window_end end,page_token=scan.page_token
    where singleton returning * into scan;
  return jsonb_build_object('lease',lease,'start',scan.window_start,'end',scan.window_end,'pageToken',scan.page_token);
end $$;
create function public.google_voided_scan_page(lease_value uuid,events_value jsonb,next_token_value text default null)
returns boolean language plpgsql security definer set search_path='' as $$
declare item jsonb; scan private.google_voided_scan%rowtype; event_id text;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  select * into scan from private.google_voided_scan where singleton for update;
  if scan.lease_id is distinct from lease_value or scan.lease_until<=now() then raise exception 'Scan lease expired'; end if;
  if jsonb_typeof(events_value)<>'array' or jsonb_array_length(events_value)>1000 then raise exception 'Invalid voided page'; end if;
  for item in select * from jsonb_array_elements(events_value) loop
    if length(coalesce(item->>'purchaseToken','')) not between 1 and 4096
      or length(coalesce(item->>'orderId','')) not between 1 and 200
      or (item->>'voidedTimeMillis')::bigint<=0 then raise exception 'Invalid voided purchase'; end if;
    event_id:=encode(extensions.digest(concat_ws(':',item->>'purchaseToken',item->>'orderId',item->>'voidedTimeMillis',item->>'voidedQuantity'),'sha256'),'hex');
    insert into private.google_voided_events(id,purchase_token,order_id,voided_at,quantity)
      values(event_id,item->>'purchaseToken',item->>'orderId',to_timestamp((item->>'voidedTimeMillis')::numeric/1000),
        (item->>'voidedQuantity')::integer) on conflict(id) do nothing;
  end loop;
  update private.google_voided_scan set page_token=nullif(next_token_value,''),last_error_code=null,
    watermark=case when nullif(next_token_value,'') is null then window_end else watermark end,
    window_start=case when nullif(next_token_value,'') is null then null else window_start end,
    window_end=case when nullif(next_token_value,'') is null then null else window_end end,
    last_success_at=now(),lease_until=now()+interval '3 minutes' where singleton;
  return true;
end $$;
create function public.google_voided_scan_release(lease_value uuid,error_value text default null,reset_page boolean default false)
returns void language plpgsql security definer set search_path='' as $$
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  update private.google_voided_scan set lease_until=null,lease_id=null,
    last_error_code=case when error_value is null then null else 'VOIDED_SCAN_FAILED' end,
    page_token=case when reset_page then null else page_token end
    where singleton and lease_id=lease_value;
end $$;
create function public.google_voided_work(limit_value integer default 25)
returns jsonb language plpgsql security definer set search_path='' as $$
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  return (select coalesce(jsonb_agg(to_jsonb(work)),'[]') from (
    select e.id,e.purchase_token,e.order_id,p.kind,p.product_id from private.google_voided_events e
    left join private.google_play_purchases p on p.purchase_token=e.purchase_token
    where e.state='pending' and e.next_attempt_at<=now() order by e.received_at limit greatest(1,least(limit_value,100))) work);
end $$;
create function public.google_voided_result(event_id_value text,success boolean,review boolean default false)
returns void language plpgsql security definer set search_path='' as $$
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  update private.google_voided_events set state=case when state='processed' or success then 'processed' when review or attempts>=7 then 'review' else 'pending' end,
    attempts=attempts+1,last_error_code=case when state='processed' or success then null else 'VOIDED_PURCHASE_RECHECK_REQUIRED' end,
    next_attempt_at=now()+make_interval(secs=>least(3600,30*power(2,least(attempts,6))::integer)) where id=event_id_value;
end $$;

create function public.billing_job_record(task_value text,run_value uuid default null,result_value jsonb default '{}',failed boolean default false)
returns uuid language plpgsql security definer set search_path='' as $$
declare result_id uuid;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  if run_value is null then
    update private.billing_job_runs set state='failed',finished_at=now(),result='{"interrupted":true}'
      where state='running' and started_at<now()-interval '10 minutes';
    insert into private.billing_job_runs(task) values(task_value) returning id into result_id;
  else
    update private.billing_job_runs set finished_at=now(),state=case when failed then 'failed' else 'completed' end,
      result=result_value where id=run_value returning id into result_id;
  end if;
  return result_id;
end $$;

create function public.google_play_reconciliation_result(token_value text,success boolean)
returns void language plpgsql security definer set search_path='' as $$
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  update private.google_play_purchases set
    verification_attempts=case when success then 0 else verification_attempts+1 end,
    last_error_code=case when not success then 'PROVIDER_RECHECK_FAILED'
      when needs_finalization='none' then null else last_error_code end,
    next_attempt_at=case when success then next_attempt_at else now()+make_interval(secs=>least(3600,30*power(2,least(verification_attempts,6))::integer)) end
    where purchase_token=token_value;
end $$;

create function public.admin_billing_maintenance()
returns jsonb language plpgsql security definer set search_path='' as $$
begin
  if not private.is_full_admin(auth.uid()) then raise exception 'Administrator required'; end if;
  return jsonb_build_object(
    'policy',(select unused_policy from private.platinum_benefit_policy where singleton),
    'errors',(select coalesce(jsonb_agg(to_jsonb(r)),'[]') from (select left(token_hash,12) as reference,user_id,product_id,status,
      finalization_attempts,verification_attempts,next_attempt_at,last_error_code from private.google_play_purchases where last_error_code is not null or needs_finalization<>'none'
      order by next_attempt_at limit 100) r),
    'refunds',(select coalesce(jsonb_agg(to_jsonb(r)),'[]') from (select left(id,12) as reference,order_id,voided_at,quantity,state,attempts,last_error_code
      from private.google_voided_events order by received_at desc limit 100) r),
    'rtdn',(select coalesce(jsonb_agg(to_jsonb(r)),'[]') from (select message_id,state,attempts,received_at,last_error_code
      from private.google_play_inbox where state in ('pending','review') order by received_at desc limit 100) r),
    'allocations',(select coalesce(jsonb_agg(to_jsonb(r)),'[]') from (select id,user_id,starts_at,ends_at,expires_at,unused_policy,boosts_remaining,super_likes_remaining
      from private.platinum_monthly_allocations order by created_at desc limit 100) r),
    'jobs',(select coalesce(jsonb_agg(to_jsonb(r)),'[]') from (select id,task,started_at,finished_at,state
      from private.billing_job_runs order by started_at desc limit 50) r),
    'scan',(select jsonb_build_object('last_success_at',last_success_at,'last_error_code',last_error_code,'watermark',watermark) from private.google_voided_scan where singleton));
end $$;
create function public.admin_set_platinum_benefit_policy(policy_value text)
returns void language plpgsql security definer set search_path='' as $$
begin
  if not private.is_full_admin(auth.uid()) then raise exception 'Administrator required'; end if;
  if policy_value not in ('expire','carry') or policy_value is null then raise exception 'Invalid benefit policy'; end if;
  update private.platinum_benefit_policy set unused_policy=policy_value,updated_at=now() where singleton;
  insert into public.admin_actions(admin_id,action,target_type,metadata)
    values(auth.uid(),'platinum_benefit_policy_updated','billing',jsonb_build_object('policy',policy_value));
end $$;
revoke all on function public.admin_billing_maintenance(),public.admin_set_platinum_benefit_policy(text) from public,anon;
grant execute on function public.admin_billing_maintenance(),public.admin_set_platinum_benefit_policy(text) to authenticated;
do $$ declare item record; begin
  for item in select p.oid::regprocedure as signature from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public' and p.proname in ('google_voided_scan_claim','google_voided_scan_page','google_voided_scan_release',
      'google_voided_work','google_voided_result','billing_job_record','google_play_reconciliation_result') loop
    execute format('revoke all on function %s from public,anon,authenticated',item.signature);
    execute format('grant execute on function %s to service_role',item.signature);
  end loop;
end $$;
commit;
