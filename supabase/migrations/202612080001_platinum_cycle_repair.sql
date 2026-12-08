-- Local preparation only. Never changes promotions or independent purchased credits.
begin;
alter table private.platinum_monthly_allocations
 add column benefit_state text not null default 'available' check(benefit_state in ('available','suspended','expired','revoked')),
 add column boosts_used integer not null default 0 check(boosts_used between 0 and 4),
 add column super_likes_used integer not null default 0 check(super_likes_used between 0 and 30),
 add column boosts_unavailable integer not null default 0 check(boosts_unavailable between 0 and 4),
 add column super_likes_unavailable integer not null default 0 check(super_likes_unavailable between 0 and 30),
 add column recovery_review boolean not null default false;
-- Conservative legacy reconstruction. Ambiguous multi-lot spending is never restored.
update private.platinum_monthly_allocations a set
 boosts_used=least(4,(select count(*) from private.platinum_boost_activations b join public.payment_entitlements e on e.id=b.entitlement_id where e.platinum_allocation_id=a.id)),
 super_likes_used=case when super_likes_remaining>0 then 30-super_likes_remaining
   when (select count(*) from private.platinum_monthly_allocations x where x.user_id=a.user_id)=1
     then least(30,(select count(*) from public.super_like_consumptions c where c.user_id=a.user_id and c.consumed_at>=a.created_at))
   else 30 end,
 recovery_review=super_likes_remaining=0 and (select count(*) from private.platinum_monthly_allocations x where x.user_id=a.user_id)>1;
update private.platinum_monthly_allocations set boosts_unavailable=greatest(0,4-boosts_used-boosts_remaining),
 super_likes_unavailable=greatest(0,30-super_likes_used-super_likes_remaining),
 benefit_state=case when boosts_remaining=0 and super_likes_remaining=0 then 'suspended' else 'available' end,
 expires_at=case when unused_policy='expire' then ends_at else null end;
create table private.platinum_benefit_events (
 id bigint generated always as identity primary key, allocation_id uuid not null references private.platinum_monthly_allocations(id) on delete cascade,
 event text not null, boosts_available integer not null, likes_available integer not null,
 boosts_used integer not null, likes_used integer not null, created_at timestamptz not null default now());
alter table private.platinum_benefit_events enable row level security;
revoke all on private.platinum_benefit_events from public,anon,authenticated,service_role;
create function private.record_platinum_benefit_event() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if tg_op='INSERT' or old is distinct from new then
 insert into private.platinum_benefit_events(allocation_id,event,boosts_available,likes_available,boosts_used,likes_used)
 values(new.id,case when tg_op='INSERT' then 'grant' when new.boosts_used>old.boosts_used or new.super_likes_used>old.super_likes_used then 'spend'
 when new.benefit_state<>old.benefit_state then new.benefit_state else 'refresh' end,new.boosts_remaining,new.super_likes_remaining,new.boosts_used,new.super_likes_used);
 end if; return new;
end $$;
create trigger platinum_benefit_history after insert or update on private.platinum_monthly_allocations for each row execute function private.record_platinum_benefit_event();
create function private.platinum_live_source(owner_id uuid) returns uuid language sql stable security definer set search_path='' as $$
 select s.id from public.subscriptions s join public.profiles p on p.id=s.user_id and p.status='active'
 where s.user_id=owner_id and s.tier='platinum' and s.status in ('active','cancelled')
 and (s.is_current or s.provider in ('google','apple','stripe','paypal','flutterwave'))
 and coalesce(s.current_period_start,s.created_at)<=now() and (s.current_period_end is null or s.current_period_end>now())
 and (private.google_subscription_gifts_allowed(s.id) or (s.provider='google' and s.receipt_metadata->>'environment'='sandbox'
 and exists(select 1 from private.google_play_test_access a join auth.users u on u.id=a.user_id
 where a.user_id=s.user_id and a.allowed and a.verified_email=lower(trim(u.email)) and u.email_confirmed_at is not null
 and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now()))))
 order by s.current_period_end desc nulls first,s.created_at limit 1;
$$;
create or replace function private.expire_platinum_benefits(owner_id uuid)
returns void language plpgsql security definer set search_path='' as $$
declare a private.platinum_monthly_allocations%rowtype; source_id uuid; target_state text; revoked boolean;
begin
 perform pg_advisory_xact_lock(hashtextextended('maplov-entitlement:'||owner_id::text,0));
 perform 1 from public.user_consumable_balances where user_id=owner_id for update;
 source_id:=private.platinum_live_source(owner_id);
 for a in select * from private.platinum_monthly_allocations where user_id=owner_id order by created_at,id for update loop
   select exists(select 1 from public.subscriptions where id=a.subscription_id and status='refunded') into revoked;
   target_state:=case
     when a.unused_policy='expire' and a.expires_at<=now() then 'expired'
     when source_id is null and revoked then 'revoked'
     when a.unused_policy='expire' and source_id is null then 'suspended'
     else 'available' end;
   if target_state<>'available' and a.benefit_state='available' then
     update private.platinum_monthly_allocations set boosts_unavailable=boosts_unavailable+boosts_remaining,
       super_likes_unavailable=super_likes_unavailable+super_likes_remaining,boosts_remaining=0,super_likes_remaining=0,benefit_state=target_state where id=a.id;
     update public.user_consumable_balances set super_likes_balance=greatest(0,super_likes_balance-a.super_likes_remaining),updated_at=now() where user_id=owner_id;
   elsif target_state='available' and a.benefit_state in ('suspended','revoked') and not a.recovery_review then
     update private.platinum_monthly_allocations set boosts_remaining=boosts_unavailable,super_likes_remaining=super_likes_unavailable,
       boosts_unavailable=0,super_likes_unavailable=0,benefit_state='available',subscription_id=coalesce(source_id,subscription_id) where id=a.id;
     insert into public.user_consumable_balances(user_id,super_likes_balance) values(owner_id,a.super_likes_unavailable)
     on conflict(user_id) do update set super_likes_balance=public.user_consumable_balances.super_likes_balance+a.super_likes_unavailable,updated_at=now();
   elsif target_state<>'available' and a.benefit_state<>target_state then
     update private.platinum_monthly_allocations set benefit_state=target_state where id=a.id;
   end if;
 end loop;
end $$;
create function private.allocate_platinum_monthly_benefits_core(limit_value integer default 100)
returns jsonb language plpgsql security definer set search_path='' set timezone='UTC' as $$
declare candidate record; membership private.platinum_benefit_memberships%rowtype;
  source public.subscriptions%rowtype; policy private.platinum_benefit_policy%rowtype;
  cycle_start timestamptz; cycle_end timestamptz; expiry timestamptz;
  new_id uuid; granted integer:=0; checked integer:=0; iterations integer;
begin

  select * into policy from private.platinum_benefit_policy where singleton;
  -- No historical gifts before this feature's explicit effective date.
  for candidate in
    select distinct s.user_id,coalesce(m.next_due_at,policy.effective_from) as due
    from public.subscriptions s left join private.platinum_benefit_memberships m on m.user_id=s.user_id
    join public.profiles p on p.id=s.user_id and p.status='active'
    where private.google_subscription_gifts_allowed(s.id) and private.google_subscription_gifts_allowed(s.id) and s.tier='platinum' and s.status in ('active','cancelled')
      and (s.is_current or s.provider in ('google','apple','stripe','paypal','flutterwave'))
      and coalesce(s.current_period_start,s.created_at)<=now()
      and (s.current_period_end is null or s.current_period_end>now())
      and (nullif(current_setting('maplov.platinum_target',true),'') is null or s.user_id::text=current_setting('maplov.platinum_target',true))
    order by due limit greatest(1,least(limit_value,500))
  loop
    if not pg_try_advisory_xact_lock(hashtextextended('maplov-entitlement:'||candidate.user_id::text,0)) then continue; end if;
    select * into source from public.subscriptions s where s.user_id=candidate.user_id
      and private.google_subscription_gifts_allowed(s.id) and s.tier='platinum' and s.status in ('active','cancelled')
      and (s.is_current or s.provider in ('google','apple','stripe','paypal','flutterwave'))
      and coalesce(s.current_period_start,s.created_at)<=now()
      and (s.current_period_end is null or s.current_period_end>now())
      order by s.current_period_end desc nulls first,s.created_at limit 1;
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
    perform private.expire_platinum_benefits(candidate.user_id);
    checked:=checked+1; iterations:=0;
    loop
      cycle_start:=membership.anchor_at+make_interval(months=>membership.next_cycle);
      cycle_end:=membership.anchor_at+make_interval(months=>membership.next_cycle+1);
      exit when cycle_start>now() or cycle_start>=coalesce(source.current_period_end,'infinity') or iterations>=24;
      expiry:=case when policy.unused_policy='expire' then cycle_end else null end;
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
    where benefit_state<>'expired'
      and (nullif(current_setting('maplov.platinum_target',true),'') is null or user_id::text=current_setting('maplov.platinum_target',true))
    order by user_id limit 1000 loop
    if pg_try_advisory_xact_lock(hashtextextended('maplov-entitlement:'||candidate.user_id::text,0)) then
      perform private.expire_platinum_benefits(candidate.user_id);
    end if;
  end loop;
  return jsonb_build_object('checked',checked,'granted',granted);
end $$;

create or replace function public.allocate_platinum_monthly_benefits(limit_value integer default 100)
returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
 return private.allocate_platinum_monthly_benefits_core(limit_value);
end $$;
create function private.sync_platinum_subscription() returns trigger language plpgsql security definer set search_path='' as $$
declare prior text;
begin
 if new.tier='platinum' or (tg_op='UPDATE' and old.tier='platinum') then
   prior:=current_setting('maplov.platinum_target',true);
   perform set_config('maplov.platinum_target',new.user_id::text,true);
   perform private.expire_platinum_benefits(new.user_id);
   perform private.allocate_platinum_monthly_benefits_core(1);
   perform set_config('maplov.platinum_target',coalesce(prior,''),true);
 end if;
 return new;
end $$;
create trigger sync_platinum_subscription after insert or update of tier,status,current_period_start,current_period_end,is_current on public.subscriptions
 for each row execute function private.sync_platinum_subscription();
create or replace function private.allocate_google_super_like_spend()
returns trigger language plpgsql security definer set search_path='' as $$
declare selected_id uuid;
begin
  select id into selected_id from private.platinum_monthly_allocations where user_id=new.user_id
    and super_likes_remaining>0 and (expires_at is null or expires_at>now())
    order by expires_at nulls last,created_at,id limit 1 for update;
  if selected_id is not null then
    update private.platinum_monthly_allocations set super_likes_remaining=super_likes_remaining-1,super_likes_used=super_likes_used+1 where id=selected_id;
  else
    select purchase_id into selected_id from private.google_credit_allocations
      where user_id=new.user_id and remaining_units>0 order by created_at,purchase_id limit 1 for update;
    if selected_id is not null then
      update private.google_credit_allocations set remaining_units=remaining_units-1 where purchase_id=selected_id;
    end if;
  end if;
  return new;
end $$;
create or replace function public.activate_my_platinum_boost(request_id_value uuid)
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
  update private.platinum_monthly_allocations set boosts_remaining=boosts_remaining-1,boosts_used=boosts_used+1 where id=allocation_id;
  insert into private.platinum_boost_activations values(auth.uid(),request_id_value,result_id);
  return result_id;
end $$;

create or replace function public.my_platinum_benefits() returns jsonb language plpgsql security definer set search_path='' as $$
declare result jsonb; total integer; included integer;
begin
 if auth.uid() is null then raise exception 'Authentication required'; end if;
 perform private.expire_platinum_benefits(auth.uid());
 select coalesce(super_likes_balance,0) into total from public.user_consumable_balances where user_id=auth.uid();
 select coalesce(sum(super_likes_remaining),0)::integer into included from private.platinum_monthly_allocations where user_id=auth.uid() and benefit_state='available';
 select jsonb_build_object('boosts',coalesce(sum(boosts_remaining),0),'boosts_used',coalesce(sum(boosts_used),0),
 'boosts_granted',count(*)*4,'super_likes',included,'independent_super_likes',greatest(0,coalesce(total,0)-included),'total_super_likes',coalesce(total,0),
 'boost_seconds',1800,'next_allocation_at',(select next_due_at from private.platinum_benefit_memberships where user_id=auth.uid()),
 'eligible',private.platinum_live_source(auth.uid()) is not null,
 'allocations',coalesce(jsonb_agg(jsonb_build_object('id',id,'state',benefit_state,'starts_at',starts_at,'ends_at',ends_at,'expires_at',expires_at,
 'boosts_remaining',boosts_remaining,'boosts_used',boosts_used,'super_likes_remaining',super_likes_remaining,'super_likes_used',case when recovery_review then null else super_likes_used end,
 'boosts_unavailable',boosts_unavailable,'super_likes_unavailable',super_likes_unavailable,'recovery_review',recovery_review)),'[]')) into result
 from private.platinum_monthly_allocations where user_id=auth.uid() and (ends_at>now() or unused_policy='carry');
 return result;
end $$;
do $$ declare f record; begin
 for f in select p.oid::regprocedure signature from pg_proc p join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='private' and p.proname in ('record_platinum_benefit_event','platinum_live_source','allocate_platinum_monthly_benefits_core','sync_platinum_subscription') loop
 execute format('revoke all on function %s from public,anon,authenticated,service_role',f.signature);
 end loop;
end $$;
-- Synchronize states only; the worker decides new grants after eligibility checks.
do $$ declare u record; begin
 for u in select distinct user_id from private.platinum_monthly_allocations loop perform private.expire_platinum_benefits(u.user_id); end loop;
end $$;
commit;
