-- LOCAL PREPARATION ONLY. Additive Google ledger; do not deploy without approval.
begin;

create table private.google_billing_identities (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  account_hash text not null unique,
  created_at timestamptz not null default now()
);
create table private.google_play_purchases (
  token_hash text primary key,
  purchase_token text not null unique,
  user_id uuid references public.profiles(id) on delete cascade,
  environment text not null check(environment in ('production','sandbox')),
  kind text not null check(kind in ('subscription','one_time')),
  product_id text not null,
  status text not null,
  snapshot jsonb not null,
  verified_at timestamptz not null,
  replaced_by_hash text,
  subscription_id uuid references public.subscriptions(id) on delete set null,
  purchase_id uuid references public.one_time_purchases(id) on delete set null,
  needs_finalization text not null default 'none' check(needs_finalization in ('none','consume','acknowledge')),
  finalization_attempts integer not null default 0,
  next_attempt_at timestamptz not null default now(),
  finalized_at timestamptz,
  last_error_code text,
  created_at timestamptz not null default now()
);
create table private.google_play_inbox (
  message_id text primary key,
  notification jsonb not null,
  state text not null default 'pending' check(state in ('pending','processed','review')),
  attempts integer not null default 0,
  next_attempt_at timestamptz not null default now(),
  received_at timestamptz not null default now(),
  last_error_code text
);
create table private.google_credit_allocations (
  purchase_id uuid primary key references public.one_time_purchases(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  total_units bigint not null check(total_units > 0),
  remaining_units bigint not null check(remaining_units >= 0),
  refunded_units bigint not null default 0 check(refunded_units >= 0),
  refunded_spent_units bigint not null default 0 check(refunded_spent_units >= 0),
  created_at timestamptz not null default now()
);
alter table private.google_billing_identities enable row level security;
alter table private.google_play_purchases enable row level security;
alter table private.google_play_inbox enable row level security;
alter table private.google_credit_allocations enable row level security;
revoke all on private.google_billing_identities, private.google_play_purchases,
  private.google_play_inbox, private.google_credit_allocations from public,anon,authenticated;
create index google_credit_allocations_spend_idx on private.google_credit_allocations(user_id,created_at,purchase_id) where remaining_units>0;
create index google_play_inbox_retry_idx on private.google_play_inbox(next_attempt_at,received_at) where state='pending';
create index google_play_purchases_retry_idx on private.google_play_purchases(next_attempt_at,verified_at);

-- Reuse the same public purchase history, timed entitlements and credit balances
-- as Stripe. No existing rows or original provider identifiers are changed.
alter table public.one_time_purchases alter column checkout_session_id drop not null;
alter table public.one_time_purchases drop constraint one_time_purchases_provider_check;
alter table public.one_time_purchases add constraint one_time_purchases_provider_check
  check(provider in ('stripe','paypal','flutterwave','google'));

create or replace function public.register_my_google_billing_identity()
returns text language plpgsql security definer set search_path = '' as $$
declare account_value text;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  account_value := encode(extensions.digest(auth.uid()::text,'sha256'),'hex');
  insert into private.google_billing_identities(user_id,account_hash)
  values(auth.uid(),account_value) on conflict(user_id) do nothing;
  return account_value;
end;
$$;
revoke all on function public.register_my_google_billing_identity() from public,anon;
grant execute on function public.register_my_google_billing_identity() to authenticated;

create or replace function public.apply_google_play_purchase(snapshot_value jsonb, claim_user uuid default null)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare
  token_value text := snapshot_value->>'token';
  token_hash_value text;
  linked_hash text;
  owner_id uuid;
  identity_owner uuid;
  previous private.google_play_purchases%rowtype;
  linked private.google_play_purchases%rowtype;
  sub public.subscriptions%rowtype;
  linked_legacy public.subscriptions%rowtype;
  allocation private.google_credit_allocations%rowtype;
  product_value text := snapshot_value->>'productId';
  kind_value text := snapshot_value->>'kind';
  state_value text := snapshot_value->>'status';
  environment_value text := snapshot_value->>'environment';
  verified_time timestamptz := (snapshot_value->>'verifiedAt')::timestamptz;
  start_time timestamptz := (snapshot_value->>'periodStart')::timestamptz;
  end_time timestamptz := (snapshot_value->>'periodEnd')::timestamptz;
  tier_value text;
  prefix_value text;
  order_value text := snapshot_value->>'orderId';
  count_value integer := (snapshot_value->>'quantity')::integer;
  refund_count integer := (snapshot_value->>'refundedQuantity')::integer;
  product_kind text;
  seconds_value integer;
  credits_value integer;
  purchase_uuid uuid;
  subscription_uuid uuid;
  total_units bigint;
  revoke_units bigint;
  new_refunded bigint;
  action_value text := 'none';
  event_value text;
  public_metadata jsonb;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  if length(coalesce(token_value,'')) not between 1 and 4096
     or kind_value not in ('subscription','one_time')
     or environment_value not in ('production','sandbox')
     or state_value not in ('active','cancelled','expired','pending','past_due','refunded')
     or verified_time is null or verified_time > clock_timestamp()+interval '1 minute'
     or count_value is null or count_value not between 1 and 1000
     or refund_count is null or refund_count < 0 or refund_count > count_value then
    raise exception 'Invalid verified Google purchase';
  end if;
  token_hash_value := encode(extensions.digest(token_value,'sha256'),'hex');
  perform pg_advisory_xact_lock(hashtextextended('google-token:'||token_hash_value,0));
  select * into previous from private.google_play_purchases where token_hash=token_hash_value for update;
  if nullif(snapshot_value->>'linkedToken','') is not null then
    linked_hash := encode(extensions.digest(snapshot_value->>'linkedToken','sha256'),'hex');
    if linked_hash = token_hash_value then raise exception 'Invalid linked purchase'; end if;
    select * into linked from private.google_play_purchases where token_hash=linked_hash for update;
    select * into linked_legacy from public.subscriptions where provider='google'
      and external_subscription_id in (snapshot_value->>'linkedToken','gplay:'||linked_hash)
      order by created_at desc limit 1 for update;
  end if;
  if previous.token_hash is not null and (previous.environment<>environment_value or previous.kind<>kind_value) then
    raise exception 'Google purchase identity changed';
  end if;
  if nullif(snapshot_value->>'obfuscatedAccountId','') is not null then
    select user_id into identity_owner from private.google_billing_identities
    where account_hash=snapshot_value->>'obfuscatedAccountId';
  end if;
  -- Existing legacy Google subscriptions can be restored by their already
  -- bound owner even if an old application did not set an account hash.
  select * into sub from public.subscriptions
  where provider='google' and external_subscription_id in (token_value,'gplay:'||token_hash_value)
  order by created_at desc limit 1 for update;
  owner_id := coalesce(previous.user_id,linked.user_id,linked_legacy.user_id,sub.user_id,identity_owner,claim_user);
  if owner_id is not null and (
       (claim_user is not null and owner_id<>claim_user)
       or (linked.user_id is not null and owner_id<>linked.user_id)
       or (linked_legacy.user_id is not null and owner_id<>linked_legacy.user_id)
       or (sub.user_id is not null and owner_id<>sub.user_id)
       or (identity_owner is not null and owner_id<>identity_owner)
       or (nullif(snapshot_value->>'obfuscatedAccountId','') is not null
           and snapshot_value->>'obfuscatedAccountId'<>encode(extensions.digest(owner_id::text,'sha256'),'hex'))
     ) then raise exception 'Google purchase belongs to another account'; end if;
  if previous.user_id is null and linked.user_id is null and linked_legacy.user_id is null and sub.user_id is null
     and (owner_id is null or snapshot_value->>'obfuscatedAccountId' is distinct from
          encode(extensions.digest(owner_id::text,'sha256'),'hex')) then
    raise exception 'Google purchase has no verified owner';
  end if;
  if owner_id is null then raise exception 'Google purchase has no verified owner'; end if;
  perform pg_advisory_xact_lock(hashtextextended('maplov-entitlement:'||owner_id::text,0));

  if previous.token_hash is not null and verified_time < previous.verified_at then
    return jsonb_build_object('applied',true,'status',previous.status,'stale',true,
      'tokenHash',token_hash_value,'finalization',previous.needs_finalization,
      'entitled',previous.status in ('active','cancelled') and
        (previous.kind='one_time' or (previous.snapshot->>'periodEnd')::timestamptz>now()),
      'subscriptionId',previous.subscription_id,'purchaseId',previous.purchase_id);
  end if;
  if previous.replaced_by_hash is not null then state_value := 'expired'; end if;
  refund_count := greatest(refund_count,coalesce((previous.snapshot->>'refundedQuantity')::integer,0));
  if kind_value='one_time' and refund_count=count_value then state_value:='refunded'; end if;
  if previous.purchase_id is not null and (previous.product_id<>product_value
     or (previous.snapshot->>'quantity')::integer<>count_value) then raise exception 'Google purchase identity changed'; end if;

  public_metadata := jsonb_strip_nulls(jsonb_build_object('google_token_hash',token_hash_value,
    'base_plan_id',snapshot_value->>'basePlanId','purchase_option_id',snapshot_value->>'purchaseOptionId',
    'environment',environment_value));

  if kind_value='subscription' then
    tier_value := case product_value
      when 'maplov_plus_monthly' then 'plus' when 'maplov_premium_plus' then 'plus'
      when 'maplov_elite_monthly' then 'vip' when 'maplov_vip_monthly' then 'vip'
      when 'maplov_premium_vip' then 'vip' when 'maplov_platinum' then 'platinum' end;
    if tier_value is null then raise exception 'Unknown Google subscription'; end if;
    if product_value in ('maplov_premium_plus','maplov_premium_vip','maplov_platinum') and
       (snapshot_value->>'basePlanId' is null or snapshot_value->>'basePlanId' not in (
         tier_value||'-monthly',tier_value||'-quarterly',tier_value||'-semiannual',tier_value||'-yearly',
         tier_value||'-prepaid-1m',tier_value||'-prepaid-3m',tier_value||'-prepaid-6m',tier_value||'-prepaid-12m'
       )) then raise exception 'Unknown Google base plan'; end if;
    if state_value in ('active','cancelled') and (end_time is null or end_time<=now()) then state_value:='expired'; end if;
    if sub.id is null then
      insert into public.subscriptions(user_id,tier,provider,status,external_subscription_id,
        product_id,current_period_start,current_period_end,is_current,auto_renew_enabled,receipt_metadata,last_verified_at)
      values(owner_id,tier_value::public.subscription_tier,'google',state_value,'gplay:'||token_hash_value,
        product_value,start_time,end_time,false,coalesce((snapshot_value->>'autoRenewEnabled')::boolean,false),public_metadata,verified_time)
      returning id into subscription_uuid;
    else
      subscription_uuid:=sub.id;
      update public.subscriptions set tier=tier_value::public.subscription_tier,status=state_value,
        external_subscription_id='gplay:'||token_hash_value,product_id=product_value,
        original_transaction_id='gplay:'||coalesce(linked_hash,token_hash_value),
        current_period_start=start_time,current_period_end=end_time,
        auto_renew_enabled=coalesce((snapshot_value->>'autoRenewEnabled')::boolean,false),
        cancel_at_period_end=not coalesce((snapshot_value->>'autoRenewEnabled')::boolean,false),
        cancelled_at=case when state_value='cancelled' then coalesce(cancelled_at,now()) else cancelled_at end,
        receipt_metadata=public_metadata,last_verified_at=verified_time,updated_at=now()
      where id=sub.id;
    end if;
    -- Never deactivate Apple, Stripe, manual promotions or any unrelated source.
    if linked.token_hash is not null and state_value in ('active','cancelled') then
      update private.google_play_purchases set replaced_by_hash=token_hash_value,status='expired',needs_finalization='none'
      where token_hash=linked_hash;
      update public.subscriptions set status='expired',current_period_end=least(current_period_end,now()),updated_at=now()
      where id=linked.subscription_id;
    end if;
    if linked_legacy.id is not null and state_value in ('active','cancelled') then
      update public.subscriptions set status='expired',current_period_end=least(current_period_end,now()),updated_at=now()
      where id=linked_legacy.id;
    end if;
    if state_value in ('active','cancelled') then action_value:=snapshot_value->>'needsFinalization'; end if;
  else
    select kind,seconds,credits into product_kind,seconds_value,credits_value from (values
      ('boost_30min','boost',1800,null::integer),('boost_3h','boost',10800,null::integer),('boost_24h','boost',86400,null::integer),
      ('country_pass_24h','country_pass',86400,null::integer),('country_pass_7d','country_pass',604800,null::integer),
      ('international_pass_24h','international_pass',86400,null::integer),('international_pass_7d','international_pass',604800,null::integer),
      ('super_likes_5','super_likes',null::integer,5),('super_likes_15','super_likes',null::integer,15),('super_likes_30','super_likes',null::integer,30)
    ) catalog(product,kind,seconds,credits) where product=product_value;
    if product_kind is null or snapshot_value->>'purchaseOptionId' is distinct from replace(product_value,'_','-') then
      raise exception 'Unknown Google purchase option'; end if;
    purchase_uuid:=previous.purchase_id;
    if purchase_uuid is null and state_value='active' and refund_count<count_value then
      if order_value is null or start_time is null then raise exception 'Incomplete completed purchase'; end if;
      if seconds_value is not null then
        select greatest(now(),coalesce(max(expires_at),now())) into start_time
        from public.payment_entitlements where user_id=owner_id and entitlement_kind=product_kind and expires_at>now();
        end_time:=start_time+make_interval(secs=>seconds_value*count_value);
      end if;
      insert into public.one_time_purchases(user_id,product_id,product_kind,provider,provider_transaction_id,
        provider_product_id,duration_seconds,quantity,starts_at,expires_at,environment,metadata)
      values(owner_id,product_value,product_kind,'google',order_value,product_value,
        seconds_value*count_value,credits_value*count_value,start_time,end_time,environment_value,public_metadata)
      returning id into purchase_uuid;
      if seconds_value is not null then
        insert into public.payment_entitlements(user_id,purchase_id,entitlement_kind,product_id,starts_at,expires_at)
        values(owner_id,purchase_uuid,product_kind,product_value,start_time,end_time);
      else
        total_units:=credits_value*count_value;
        insert into public.user_consumable_balances(user_id,super_likes_balance) values(owner_id,total_units)
        on conflict(user_id) do update set super_likes_balance=public.user_consumable_balances.super_likes_balance+excluded.super_likes_balance,updated_at=now();
        insert into private.google_credit_allocations(purchase_id,user_id,total_units,remaining_units)
        values(purchase_uuid,owner_id,total_units,total_units);
        insert into public.consumable_balance_events(user_id,purchase_id,consumable_kind,delta,balance_after)
        select owner_id,purchase_uuid,'super_likes',total_units,super_likes_balance from public.user_consumable_balances where user_id=owner_id;
      end if;
      insert into public.notifications(user_id,kind,title,body,entity_type,entity_id,data)
      values(owner_id,'system','Purchase confirmed','Your MapLov purchase is now available.','purchase',purchase_uuid,
        jsonb_build_object('product_id',product_value,'environment',environment_value));
    end if;
    if purchase_uuid is not null and refund_count>0 then
      if credits_value is not null then
        -- Always acquire balance before allocation, as the spending trigger does.
        perform 1 from public.user_consumable_balances where user_id=owner_id for update;
        select * into allocation from private.google_credit_allocations where purchase_id=purchase_uuid for update;
        new_refunded:=credits_value*refund_count;
        revoke_units:=least(allocation.remaining_units,greatest(0,new_refunded-allocation.refunded_units));
        update public.user_consumable_balances set super_likes_balance=super_likes_balance-revoke_units,updated_at=now() where user_id=owner_id;
        update private.google_credit_allocations set remaining_units=remaining_units-revoke_units,
          refunded_spent_units=refunded_spent_units+greatest(0,new_refunded-refunded_units-revoke_units),
          refunded_units=greatest(refunded_units,new_refunded) where purchase_id=purchase_uuid;
      else
        update public.payment_entitlements e set
          starts_at=case when refund_count=count_value then least(e.starts_at,now()-interval '1 microsecond') else e.starts_at end,
          expires_at=case when refund_count=count_value then now()
            else greatest(e.starts_at+interval '1 microsecond',p.expires_at-make_interval(secs=>seconds_value*refund_count)) end
        from public.one_time_purchases p where e.purchase_id=purchase_uuid and p.id=purchase_uuid;
      end if;
    end if;
    if purchase_uuid is not null and state_value='active' and refund_count<count_value then
      action_value:=snapshot_value->>'needsFinalization';
    end if;
  end if;

  if action_value not in ('none','consume','acknowledge') or action_value is null then raise exception 'Invalid finalization action'; end if;
  insert into private.google_play_purchases(token_hash,purchase_token,user_id,environment,kind,product_id,status,
    snapshot,verified_at,subscription_id,purchase_id,needs_finalization)
  values(token_hash_value,token_value,owner_id,environment_value,kind_value,product_value,state_value,
    snapshot_value||jsonb_build_object('refundedQuantity',refund_count),verified_time,subscription_uuid,purchase_uuid,action_value)
  on conflict(token_hash) do update set status=excluded.status,product_id=excluded.product_id,
    snapshot=excluded.snapshot,verified_at=excluded.verified_at,subscription_id=excluded.subscription_id,
    purchase_id=excluded.purchase_id,needs_finalization=excluded.needs_finalization;

  if order_value is not null then
    event_value:=case when refund_count>0 or state_value='refunded' then 'refund'
      when state_value='expired' then 'expiration' when state_value='cancelled' then 'cancellation'
      when state_value='past_due' then 'billing_issue'
      when previous.token_hash is not null and (previous.product_id<>product_value or previous.snapshot->>'basePlanId' is distinct from snapshot_value->>'basePlanId') then 'plan_change'
      when kind_value='subscription' and previous.token_hash is not null and order_value is distinct from previous.snapshot->>'orderId' then 'renewal'
      when kind_value='subscription' and previous.status in ('past_due','pending','expired') and state_value='active' then 'recovery'
      else 'purchase' end;
    insert into public.payment_transactions(user_id,subscription_id,provider,provider_transaction_id,product_id,
      tier,event_type,status,period_start,period_end,environment,metadata)
    values(owner_id,subscription_uuid,'google',order_value,product_value,
      coalesce(tier_value,'free')::public.subscription_tier,
      event_value,
      state_value,start_time,end_time,environment_value,public_metadata||jsonb_build_object('refunded_quantity',refund_count))
    on conflict(provider,provider_transaction_id,event_type) do update
    set status=excluded.status,period_end=excluded.period_end,metadata=excluded.metadata;
  end if;
  return jsonb_build_object('applied',true,'status',state_value,'tokenHash',token_hash_value,
    'finalization',action_value,'subscriptionId',subscription_uuid,'purchaseId',purchase_uuid,
    'entitled',state_value in ('active','cancelled') and (kind_value='one_time' or end_time>now()));
end;
$$;
revoke all on function public.apply_google_play_purchase(jsonb,uuid) from public,anon,authenticated;
grant execute on function public.apply_google_play_purchase(jsonb,uuid) to service_role;

-- Track consumption against Google buckets first. Refunds can then remove only
-- unspent units from the refunded purchase, never credits bought elsewhere.
create or replace function private.allocate_google_super_like_spend()
returns trigger language plpgsql security definer set search_path = '' as $$
declare selected_id uuid;
begin
  select purchase_id into selected_id from private.google_credit_allocations
  where user_id=new.user_id and remaining_units>0 order by created_at,purchase_id limit 1 for update;
  if selected_id is not null then
    update private.google_credit_allocations set remaining_units=remaining_units-1 where purchase_id=selected_id;
  end if;
  return new;
end;
$$;
create trigger allocate_google_super_like_spend after insert on public.super_like_consumptions
for each row execute function private.allocate_google_super_like_spend();
revoke all on function private.allocate_google_super_like_spend() from public,anon,authenticated;

-- Durable inbox and retry state are server-only; raw tokens never enter public
-- payment metadata or HTTP responses.
create or replace function public.google_play_inbox_record(message_id_value text,notification_value jsonb,
  state_value text default 'pending',error_code_value text default null)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  if length(coalesce(message_id_value,'')) not between 1 and 200 or state_value not in ('pending','processed','review') then raise exception 'Invalid inbox entry'; end if;
  insert into private.google_play_inbox(message_id,notification,state,last_error_code)
  values(message_id_value,notification_value,state_value,left(error_code_value,80))
  on conflict(message_id) do update set
    state=case when private.google_play_inbox.state='processed' then 'processed' else excluded.state end,
    attempts=private.google_play_inbox.attempts+1,next_attempt_at=now()+interval '1 minute',
    last_error_code=excluded.last_error_code;
end;
$$;
create or replace function public.google_play_finalization_result(token_hash_value text,completed boolean)
returns void language plpgsql security definer set search_path = '' as $$
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  update private.google_play_purchases set finalization_attempts=finalization_attempts+1,
    needs_finalization=case when completed then 'none' else needs_finalization end,
    finalized_at=case when completed then now() else finalized_at end,
    next_attempt_at=now()+make_interval(secs=>least(3600,30*power(2,least(finalization_attempts,6))::integer)),
    last_error_code=case when completed then null else 'PROVIDER_FINALIZATION_FAILED' end
  where token_hash=token_hash_value;
end;
$$;
create or replace function public.google_play_retry_work(limit_value integer default 25)
returns jsonb language plpgsql security definer set search_path = '' as $$
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  return jsonb_build_object('notifications',(select coalesce(jsonb_agg(to_jsonb(work)),'[]') from (
    select message_id,notification from private.google_play_inbox where state='pending' and next_attempt_at<=now()
    order by received_at limit greatest(1,least(limit_value,100))) work),
    'purchases',(select coalesce(jsonb_agg(to_jsonb(work)),'[]') from (
    select purchase_token,kind,product_id from private.google_play_purchases where next_attempt_at<=now()
      and (needs_finalization<>'none' or (status in ('active','cancelled','pending','past_due') and verified_at<now()-interval '6 hours'))
    order by next_attempt_at limit greatest(1,least(limit_value,100))) work));
end;
$$;
revoke all on function public.google_play_inbox_record(text,jsonb,text,text) from public,anon,authenticated;
revoke all on function public.google_play_finalization_result(text,boolean) from public,anon,authenticated;
revoke all on function public.google_play_retry_work(integer) from public,anon,authenticated;
grant execute on function public.google_play_inbox_record(text,jsonb,text,text) to service_role;
grant execute on function public.google_play_finalization_result(text,boolean) to service_role;
grant execute on function public.google_play_retry_work(integer) to service_role;

commit;
