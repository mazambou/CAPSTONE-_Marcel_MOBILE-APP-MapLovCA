-- Run BEFORE 003/004/005/006, using an administrator SQL connection.
-- This file only reads catalogs/data, creates nothing and changes no settings.
begin transaction read only;

select version from supabase_migrations.schema_migrations
where version>='202611270001' order by version;

-- Missing prerequisites or changed definitions require review, not repair here.
select signature,to_regprocedure(signature) is not null as present
from unnest(array[
  'private.actual_subscription_tier(uuid)',
  'private.enforce_garden_limits()',
  'private.discover_profiles_page(text,jsonb,jsonb,integer)',
  'public.apply_store_subscription_event(uuid,text,text,text,text,text,text,text,text,text,timestamptz,timestamptz,boolean,bigint,text,text,jsonb)',
  'public.apply_external_one_time_payment(text,text,text,text,text,bigint,text,text,jsonb)',
  'public.toggle_my_photo_super_like(uuid)',
  'public.cancel_own_external_checkout(text)'
]) required(signature);

select t.relname,c.conname,pg_get_constraintdef(c.oid) as definition,c.convalidated
from pg_constraint c join pg_class t on t.oid=c.conrelid
join pg_namespace n on n.oid=t.relnamespace
where n.nspname='public' and t.relname in ('subscriptions','external_checkout_sessions','one_time_purchases','payment_entitlements')
order by t.relname,c.conname;

select table_name,column_name,is_nullable,data_type from information_schema.columns
where table_schema='public' and (
  (table_name='subscriptions' and column_name in ('provider','status','is_current','receipt_metadata','current_period_start','current_period_end'))
  or (table_name='one_time_purchases' and column_name in ('provider','checkout_session_id'))
  or (table_name='payment_entitlements' and column_name in ('purchase_id','platinum_allocation_id')))
order by table_name,column_name;

select
  (select count(*) from public.one_time_purchases where provider not in ('stripe','paypal','flutterwave','google')) as unsupported_purchase_providers,
  (select count(*) from public.payment_entitlements where purchase_id is null) as preexisting_entitlements_without_purchase,
  (select count(*) from public.payment_entitlements e left join public.one_time_purchases p on p.id=e.purchase_id
    where e.purchase_id is not null and p.id is null) as orphaned_purchase_references,
  (select count(*) from public.subscriptions where current_period_end<=current_period_start) as invalid_subscription_periods;

-- Aggregate historical sources without returning receipt tokens or personal data.
select provider,status,is_current,count(*) as rows,
  count(*) filter(where current_period_end is null) as open_ended,
  count(*) filter(where current_period_start>now()) as future_start,
  count(*) filter(where current_period_end>now() and not is_current) as valid_but_noncurrent
from public.subscriptions group by provider,status,is_current order by provider,status,is_current;
select count(*) as legacy_google_identifiers,
  count(*) filter(where receipt_metadata->>'environment' is null) as environment_not_recorded
from public.subscriptions where provider='google' and external_subscription_id is not null
  and external_subscription_id not like 'gplay:%';

-- Compare BASE rights, not promotional VIP. Never call the proposed resolver.
-- Existing validated promotion functions and its 1,000-account threshold are untouched.
with impact as (
  select p.id as user_id,
    coalesce((select s.tier::text from public.subscriptions s where s.user_id=p.id
      and s.is_current and s.status in ('active','cancelled')
      and (s.current_period_end is null or s.current_period_end>now()) order by s.created_at desc limit 1),'free') as old_base,
    coalesce((select s.tier::text from public.subscriptions s where s.user_id=p.id
      and (s.is_current or s.provider in ('google','apple','stripe','paypal','flutterwave'))
      and s.status in ('active','cancelled') and (s.current_period_start is null or s.current_period_start<=now())
      and (s.current_period_end is null or s.current_period_end>now())
      order by case s.tier::text when 'platinum' then 3 when 'vip' then 2 when 'elite' then 2 when 'plus' then 1 else 0 end desc,
        s.current_period_end desc nulls first,s.created_at desc limit 1),'free') as proposed_base
  from public.profiles p where p.status='active'
)
select old_base,proposed_base,count(*) as affected_active_users from impact
where old_base<>proposed_base group by old_base,proposed_base order by old_base,proposed_base;

-- Verify the anchors used by the additive patches before attempting deployment.
select p.oid::regprocedure as signature,
  position('sort_boost' in p.prosrc)>0 as already_has_boost_order,
  position('candidate_subscription' in p.prosrc)>0 as discovery_tier_anchor,
  position('cached_compatibility' in p.prosrc)>0 as discovery_score_anchor,
  position('Authentication required' in p.prosrc)>0 as authentication_anchor
from pg_proc p join pg_namespace n on n.oid=p.pronamespace
where (n.nspname='private' and p.proname in ('discover_profiles_page','enforce_garden_limits'))
   or (n.nspname='public' and p.proname in ('toggle_my_photo_super_like','apply_store_subscription_event'));
select policyname,cmd,roles from pg_policies
where schemaname='public' and tablename='conversation_reads';
select has_function_privilege('anon','public.cancel_own_external_checkout(text)','EXECUTE') as anonymous_checkout_execute;
rollback;
