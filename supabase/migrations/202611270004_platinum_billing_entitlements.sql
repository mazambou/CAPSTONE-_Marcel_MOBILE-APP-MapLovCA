-- Local preparation. Keep existing Free/Plus/VIP behavior; add Platinum as a
-- superset and resolve independent, still-valid provider rights by highest tier.
begin;

-- The existing guarded checkout RPC is for signed-in owners only. Remove the
-- inherited PUBLIC execute grant without changing its business behavior.
revoke execute on function public.cancel_own_external_checkout(text) from public,anon;
grant execute on function public.cancel_own_external_checkout(text) to authenticated,service_role;

-- Accept the new tier without enabling any external checkout product.
alter table public.external_checkout_sessions
  drop constraint external_checkout_sessions_product_shape_check;
alter table public.external_checkout_sessions
  add constraint external_checkout_sessions_product_shape_check check (
    (billing_mode='subscription' and tier in ('plus','elite','vip','platinum')
      and duration_seconds is null and quantity is null)
    or (billing_mode='payment' and tier is null
      and ((duration_seconds>0 and quantity is null)
        or (quantity>0 and duration_seconds is null)))
  );

create or replace function private.subscription_tier_rank(tier_value public.subscription_tier)
returns integer language sql immutable set search_path = '' as $$
  select case tier_value::text when 'platinum' then 3 when 'vip' then 2
    when 'elite' then 2 when 'plus' then 1 else 0 end;
$$;
revoke all on function private.subscription_tier_rank(public.subscription_tier) from public,anon;
grant execute on function private.subscription_tier_rank(public.subscription_tier) to authenticated,service_role;

create or replace function public.profile_membership_badge(target_user uuid)
returns text language sql stable security definer set search_path = '' as $$
  select case when auth.uid() is not null and private.can_view_profile(target_user)
    then private.current_subscription_tier(target_user)::text else 'free' end;
$$;
revoke all on function public.profile_membership_badge(uuid) from public,anon;
grant execute on function public.profile_membership_badge(uuid) to authenticated;

create or replace function private.actual_subscription_tier(check_user uuid default auth.uid())
returns public.subscription_tier language sql stable security definer set search_path = '' as $$
  select coalesce((select s.tier from public.subscriptions s
    where s.user_id=check_user and (s.is_current or s.provider in ('google','apple','stripe','paypal','flutterwave'))
      and s.status in ('active','cancelled')
      and (s.current_period_start is null or s.current_period_start<=now())
      and (s.current_period_end is null or s.current_period_end>now())
    order by private.subscription_tier_rank(s.tier) desc,s.current_period_end desc nulls first,s.created_at desc limit 1),
    'free'::public.subscription_tier);
$$;

-- Extend existing entitlement guards rather than maintaining divergent copies
-- of their established moderation, blocking and geographic filtering logic.
do $$
declare item record; definition text; updated_definition text;
begin
  for item in select p.oid from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname in ('private','public') and p.prokind='f'
      and (p.prosrc like '%current_subscription_tier%' or p.proname='apply_store_subscription_event')
  loop
    definition:=pg_get_functiondef(item.oid);
    updated_definition:=replace(definition,'(''plus'', ''elite'', ''vip'')','(''plus'', ''elite'', ''vip'', ''platinum'')');
    updated_definition:=replace(updated_definition,'(''elite'', ''vip'')','(''elite'', ''vip'', ''platinum'')');
    updated_definition:=replace(updated_definition,'(''elite'',''vip'')','(''elite'',''vip'',''platinum'')');
    if definition<>updated_definition then execute updated_definition; end if;
  end loop;
end;
$$;

drop policy conversation_reads_plan_read on public.conversation_reads;
create policy conversation_reads_plan_read on public.conversation_reads for select to authenticated
using(private.is_conversation_member(conversation_id) and (user_id=auth.uid()
  or private.current_subscription_tier(auth.uid()) in ('plus','elite','vip','platinum')));

-- Preserve previous quotas exactly; only add the agreed Platinum limits.
do $$
declare definition text;
begin
  definition:=pg_get_functiondef('private.enforce_garden_limits()'::regprocedure);
  definition:=replace(definition,'when ''plus'' then 3 else 10','when ''plus'' then 3 when ''platinum'' then 20 else 10');
  definition:=replace(definition,'when ''plus'' then 30 else 100','when ''plus'' then 30 when ''platinum'' then 200 else 100');
  definition:=replace(definition,'case tier when ''plus'' then 20 else 100 end','case tier when ''plus'' then 20 when ''platinum'' then 200 else 100 end');
  execute definition;
end;
$$;

-- Discovery keeps every existing filter and tie-breaker. Tier is now the first
-- rank; existing Boost ordering is retained within each tier. Cursor includes
-- the tier to remain stable across pagination.
do $$
declare definition text; engine_function regprocedure;
begin
  engine_function:=coalesce(to_regprocedure('private.discover_profiles_page(text,jsonb,jsonb,integer)'),
    to_regprocedure('public.discover_profiles_page(text,jsonb,jsonb,integer)'));
  definition:=pg_get_functiondef(engine_function);
  -- Later photo/silhouette gates wrap the engine. Patch its real implementation,
  -- not a wrapper, and restore the Boost ordering if an old migration lost it.
  if position('sort_boost' in definition)=0 then
    definition:=replace(definition,'      profile.created_at > now() - interval ''28 days'' as is_new,',
      '      exists(select 1 from public.payment_entitlements boost where boost.user_id=profile.id and boost.entitlement_kind=''boost'' and boost.starts_at<=now() and boost.expires_at>now()) as has_active_boost,'||chr(10)||
      '      profile.created_at > now() - interval ''28 days'' as is_new,');
    definition:=replace(definition,'      case when most_liked then popularity_score else 0 end::bigint as sort_popularity,',
      '      case when has_active_boost then 1 else 0 end::integer as sort_boost,'||chr(10)||
      '      case when most_liked then popularity_score else 0 end::bigint as sort_popularity,');
    definition:=replace(definition,'      sort_popularity, sort_new,','      sort_boost, sort_popularity, sort_new,');
    definition:=replace(definition,'      (cursor_value->>''popularity'')::bigint,',
      '      coalesce((cursor_value->>''boost'')::integer, 0),'||chr(10)||'      (cursor_value->>''popularity'')::bigint,');
    definition:=replace(definition,'order by sort_popularity desc,','order by sort_boost desc, sort_popularity desc,');
    definition:=replace(definition,'order by value.sort_popularity desc,','order by value.sort_boost desc, value.sort_popularity desc,');
    definition:=replace(definition,'      ''popularity'', value.sort_popularity,',
      '      ''boost'', value.sort_boost,'||chr(10)||'      ''popularity'', value.sort_popularity,');
  end if;
  if position('sort_tier' in definition)=0 then
    definition:=replace(definition,'      coalesce(cached.score, 80)::integer as cached_compatibility,',
      '      private.subscription_tier_rank(candidate_subscription.tier) as subscription_rank,'||chr(10)||
      '      coalesce(cached.score, 80)::integer as cached_compatibility,');
    definition:=replace(definition,'      case when has_active_boost then 1 else 0 end::integer as sort_boost,',
      '      subscription_rank as sort_tier,'||chr(10)||
      '      case when has_active_boost then 1 else 0 end::integer as sort_boost,');
    definition:=replace(definition,'      sort_boost, sort_popularity,','      sort_tier, sort_boost, sort_popularity,');
    definition:=replace(definition,'      coalesce((cursor_value->>''boost'')::integer, 0),',
      '      coalesce((cursor_value->>''tier'')::integer, 3),'||chr(10)||
      '      coalesce((cursor_value->>''boost'')::integer, 0),');
    definition:=replace(definition,'order by sort_boost desc,','order by sort_tier desc, sort_boost desc,');
    definition:=replace(definition,'order by value.sort_boost desc,','order by value.sort_tier desc, value.sort_boost desc,');
    definition:=replace(definition,'      ''boost'', value.sort_boost,',
      '      ''tier'', value.sort_tier,'||chr(10)||'      ''boost'', value.sort_boost,');
    definition:=replace(definition,'      ''is_vip'', value.is_vip,',
      '      ''is_platinum'', value.subscription_rank=3,'||chr(10)||'      ''is_vip'', value.is_vip,');
    definition:=replace(definition,'  viewer_tier := private.current_subscription_tier(viewer_id);',
      '  viewer_tier := private.current_subscription_tier(viewer_id);'||chr(10)||
      '  if cursor_value is not null and not (cursor_value ? ''tier'') then cursor_value := null; end if;');
    if position('subscription_rank as sort_tier' in definition)=0
       or position('order by value.sort_tier desc' in definition)=0 then
      raise exception 'Unable to extend Discovery tier ordering safely';
    end if;
    execute definition;
  end if;
end;
$$;

-- Fix legacy store ownership validation before the idempotent early return,
-- and serialize simultaneous first applications of the same subscription.
do $$
declare definition text;
begin
  definition:=pg_get_functiondef('public.apply_store_subscription_event(uuid,text,text,text,text,text,text,text,text,text,timestamptz,timestamptz,boolean,bigint,text,text,jsonb)'::regprocedure);
  definition:=replace(definition,'  insert into public.store_billing_events(',
    '  perform pg_advisory_xact_lock(hashtextextended(provider_value || '':'' || external_subscription_id_value, 0));'||chr(10)||
    '  if resolved_user_id is not null and exists (select 1 from public.subscriptions where provider=provider_value and external_subscription_id=external_subscription_id_value and user_id<>resolved_user_id) then raise exception ''This store subscription belongs to another account''; end if;'||chr(10)||
    '  if provider_value=''apple'' and resolved_user_id is not null then'||chr(10)||
    '    if nullif(metadata_value->>''appAccountToken'','''') is not null and lower(metadata_value->>''appAccountToken'')<>lower(resolved_user_id::text) then raise exception ''Apple purchase belongs to another account''; end if;'||chr(10)||
    '    if nullif(metadata_value->>''appAccountToken'','''') is null and not exists(select 1 from public.subscriptions where provider=''apple'' and user_id=resolved_user_id and external_subscription_id=external_subscription_id_value) then raise exception ''Apple purchase has no verified owner''; end if;'||chr(10)||
    '  end if;'||chr(10)||
    '  insert into public.store_billing_events(');
  execute definition;
end;
$$;

-- Serialize stacking across Google and the existing external checkout path.
-- Different provider purchases remain independent but cannot overlap a slot
-- because they both read the same max(expires_at) concurrently.
do $$
declare definition text;
begin
  definition:=pg_get_functiondef('public.apply_external_one_time_payment(text,text,text,text,text,bigint,text,text,jsonb)'::regprocedure);
  definition:=replace(definition,'  if expected_duration is not null then',
    '  perform pg_advisory_xact_lock(hashtextextended(''maplov-entitlement:''||checkout_row.user_id::text,0));'||chr(10)||
    '  if expected_duration is not null then');
  execute definition;
end;
$$;

commit;
