-- Only the new access boundary. Reuse the verified 003/005 engines unchanged.
begin;
create table private.google_play_test_access (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  allowed boolean not null,
  verified_email text,
  valid_until timestamptz not null,
  checked_at timestamptz not null default now()
);
alter table private.google_play_test_access enable row level security;
revoke all on private.google_play_test_access from public,anon,authenticated,service_role;

create function private.google_play_test_access_valid(owner_id uuid)
returns boolean language sql stable security definer set search_path='' as $$
  select exists(select 1 from private.google_play_test_access a
    join public.profiles p on p.id=a.user_id and p.status='active'
    join auth.users u on u.id=a.user_id and u.email_confirmed_at is not null
      and u.deleted_at is null and (u.banned_until is null or u.banned_until<=now())
    where a.user_id=owner_id and a.allowed and a.valid_until>now()
      and a.verified_email=lower(trim(u.email)));
$$;
revoke all on function private.google_play_test_access_valid(uuid) from public,anon,authenticated,service_role;

create function public.record_google_play_test_access(user_id_value uuid,allowed_value boolean,email_value text default null)
returns void language plpgsql security definer set search_path='' as $$
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  insert into private.google_play_test_access(user_id,allowed,verified_email,valid_until)
    select p.id,coalesce(allowed_value,false) and nullif(trim(email_value),'') is not null
      and lower(trim(email_value))=lower(trim(u.email)),lower(trim(email_value)),now()+interval '2 minutes'
    from public.profiles p join auth.users u on u.id=p.id where p.id=user_id_value
    on conflict(user_id) do update set allowed=excluded.allowed,verified_email=excluded.verified_email,
      valid_until=excluded.valid_until,checked_at=now();
end $$;

create function public.google_play_purchase_subject(snapshot_value jsonb,claim_user uuid default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare owner_id uuid; direct_owner uuid; linked_owner uuid; legacy_owner uuid; linked_legacy_owner uuid; identity_owner uuid;
  linked_environment text; linked_legacy_environment text;
  token_value text:=snapshot_value->>'token'; token_hash_value text; linked_hash text;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  if length(coalesce(token_value,'')) not between 1 and 4096 then raise exception 'Invalid Google token'; end if;
  token_hash_value:=encode(extensions.digest(token_value,'sha256'),'hex');
  linked_hash:=encode(extensions.digest(snapshot_value->>'linkedToken','sha256'),'hex');
  select user_id into direct_owner from private.google_play_purchases where token_hash=token_hash_value;
  select user_id,environment into linked_owner,linked_environment from private.google_play_purchases where token_hash=linked_hash;
  select user_id into legacy_owner from public.subscriptions where provider='google'
    and external_subscription_id in (token_value,'gplay:'||token_hash_value) order by created_at desc limit 1;
  select user_id,receipt_metadata->>'environment' into linked_legacy_owner,linked_legacy_environment from public.subscriptions where provider='google'
    and external_subscription_id in (snapshot_value->>'linkedToken','gplay:'||linked_hash) order by created_at desc limit 1;
  select user_id into identity_owner from private.google_billing_identities where account_hash=snapshot_value->>'obfuscatedAccountId';
  owner_id:=coalesce(direct_owner,linked_owner,linked_legacy_owner,legacy_owner,identity_owner,claim_user);
  if (linked_environment is not null and linked_environment<>snapshot_value->>'environment')
    or (linked_legacy_environment is not null and linked_legacy_environment<>snapshot_value->>'environment') then
    raise exception 'Google purchase environment changed';
  end if;
  if linked_legacy_owner is not null and linked_environment is null and linked_legacy_environment is null
    and snapshot_value->>'environment'='sandbox' then
    raise exception 'Restore the linked Google receipt before changing its plan';
  end if;
  if owner_id is not null and (
    (claim_user is not null and claim_user<>owner_id) or (identity_owner is not null and identity_owner<>owner_id)
    or (linked_owner is not null and linked_owner<>owner_id) or (linked_legacy_owner is not null and linked_legacy_owner<>owner_id)
    or (legacy_owner is not null and legacy_owner<>owner_id)
    or (nullif(snapshot_value->>'obfuscatedAccountId','') is not null and
        snapshot_value->>'obfuscatedAccountId'<>encode(extensions.digest(owner_id::text,'sha256'),'hex'))
  ) then raise exception 'Google purchase belongs to another account'; end if;
  return jsonb_build_object('user_id',owner_id,'existing',direct_owner is not null or legacy_owner is not null);
end $$;

alter function public.apply_google_play_purchase(jsonb,uuid) set schema private;
alter function private.apply_google_play_purchase(jsonb,uuid) rename to apply_google_play_purchase_verified_core;
revoke all on function private.apply_google_play_purchase_verified_core(jsonb,uuid) from public,anon,authenticated,service_role;

create function public.apply_google_play_purchase(snapshot_value jsonb,claim_user uuid default null,
  test_authorized_value boolean default false,commercial_enabled_value boolean default false,test_email_value text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare subject jsonb; owner_id uuid; previous private.google_play_purchases%rowtype;
  subscription public.subscriptions%rowtype; result jsonb; limited jsonb;
  desired_status text; period_end timestamptz; token_hash_value text;
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  subject:=public.google_play_purchase_subject(snapshot_value,claim_user);
  owner_id:=(subject->>'user_id')::uuid;
  if snapshot_value->>'environment'='production' then
    -- Existing paid receipts, renewals and in-flight purchases remain processable.
    -- A new commercial purchase requires explicit server-side activation.
    if not coalesce(commercial_enabled_value,false) and not (subject->>'existing')::boolean then
      raise exception using errcode='42501',message='GOOGLE_COMMERCIAL_PURCHASES_DISABLED';
    end if;
    return private.apply_google_play_purchase_verified_core(snapshot_value,claim_user);
  end if;
  if snapshot_value->>'environment' is distinct from 'sandbox' then raise exception 'Invalid Google environment'; end if;
  if owner_id is not null then
    perform pg_advisory_xact_lock(hashtextextended('maplov-entitlement:'||owner_id::text,0));
    perform public.record_google_play_test_access(owner_id,coalesce(test_authorized_value,false),test_email_value);
    if coalesce(test_authorized_value,false) and private.google_play_test_access_valid(owner_id) then
      return private.apply_google_play_purchase_verified_core(snapshot_value,claim_user);
    end if;
  end if;
  token_hash_value:=encode(extensions.digest(snapshot_value->>'token','sha256'),'hex');
  select * into previous from private.google_play_purchases where token_hash=token_hash_value for update;
  select * into subscription from public.subscriptions where provider='google'
    and external_subscription_id in (snapshot_value->>'token','gplay:'||token_hash_value)
    order by created_at desc limit 1 for update;
  if previous.token_hash is not null and (previous.environment<>'sandbox' or previous.kind is distinct from snapshot_value->>'kind') then
    raise exception 'Google purchase identity changed';
  end if;
  if previous.token_hash is null then
    if subscription.id is null then
      raise exception using errcode='42501',message='GOOGLE_TEST_ACCOUNT_NOT_ALLOWED';
    end if;
    if snapshot_value->>'kind' is distinct from 'subscription' or
      (subscription.receipt_metadata->>'environment' is not null and subscription.receipt_metadata->>'environment'<>'sandbox') then
      raise exception 'Google purchase identity changed';
    end if;
    -- Cleanup of a previously bound legacy test receipt: never insert or extend.
    desired_status:=case when snapshot_value->>'status' in ('expired','refunded','past_due','pending','cancelled')
      then snapshot_value->>'status' else subscription.status end;
    if desired_status='cancelled' and subscription.status not in ('active','cancelled') then
      desired_status:=subscription.status;
    end if;
    update public.subscriptions set status=desired_status,
      current_period_end=least(current_period_end,(snapshot_value->>'periodEnd')::timestamptz),
      last_verified_at=(snapshot_value->>'verifiedAt')::timestamptz,updated_at=now()
      where id=subscription.id;
    return jsonb_build_object('applied',true,'entitled',false,'status',desired_status,
      'tokenHash',token_hash_value,'finalization','none','subscriptionId',subscription.id,'testAuthorizationRequired',true);
  end if;
  -- Only apply a non-increasing projection to an existing test purchase.
  -- In particular a pending purchase cannot become active, a subscription cannot
  -- recover/upgrade/extend, and no new token may retire another source.
  desired_status:=snapshot_value->>'status';
  if desired_status='active' or (desired_status='cancelled' and coalesce(subscription.status,previous.status) not in ('active','cancelled')) then
    desired_status:=coalesce(subscription.status,previous.status);
  end if;
  period_end:=least((previous.snapshot->>'periodEnd')::timestamptz,
    (snapshot_value->>'periodEnd')::timestamptz,subscription.current_period_end);
  limited:=(previous.snapshot-'linkedToken')||jsonb_strip_nulls(jsonb_build_object(
    'status',desired_status,'periodEnd',period_end,'verifiedAt',snapshot_value->>'verifiedAt',
    'autoRenewEnabled',coalesce((previous.snapshot->>'autoRenewEnabled')::boolean,false)
      and coalesce((snapshot_value->>'autoRenewEnabled')::boolean,false),
    'refundedQuantity',greatest(coalesce((previous.snapshot->>'refundedQuantity')::integer,0),
      coalesce((snapshot_value->>'refundedQuantity')::integer,0)), 'needsFinalization','none'));
  if snapshot_value->>'productId' is distinct from previous.product_id and previous.kind='one_time' then
    raise exception 'Google purchase identity changed';
  end if;
  if previous.kind='one_time' and (snapshot_value->>'quantity')::integer is distinct from (previous.snapshot->>'quantity')::integer then
    raise exception 'Google purchase identity changed';
  end if;
  result:=private.apply_google_play_purchase_verified_core(limited,claim_user);
  return result||jsonb_build_object('entitled',false,'testAuthorizationRequired',true);
end $$;
revoke all on function public.apply_google_play_purchase(jsonb,uuid,boolean,boolean,text) from public,anon,authenticated;
grant execute on function public.apply_google_play_purchase(jsonb,uuid,boolean,boolean,text) to service_role;

-- The monthly worker refreshes these access decisions from current server
-- configuration immediately before allocation. Expired cache = no new gift.
create function public.google_play_sandbox_members()
returns table(user_id uuid) language plpgsql security definer set search_path='' as $$
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  return query select distinct s.user_id from public.subscriptions s where s.provider='google'
    and s.tier='platinum' and s.status in ('active','cancelled') and (
      s.receipt_metadata->>'environment'='sandbox' or exists(select 1 from private.google_play_purchases p
        where p.subscription_id=s.id and p.environment='sandbox'));
end $$;
create function private.google_subscription_gifts_allowed(subscription_id_value uuid)
returns boolean language sql stable security definer set search_path='' as $$
  -- Historical Google receipts without an environment need authoritative
  -- classification before new gifts; existing membership rights stay intact.
  select case when s.provider='google' and (s.receipt_metadata->>'environment'='sandbox'
    or exists(select 1 from private.google_play_purchases p where p.subscription_id=s.id and p.environment='sandbox'))
    then private.google_play_test_access_valid(s.user_id)
    when s.provider='google' then coalesce(s.receipt_metadata->>'environment'='production',false)
      or exists(select 1 from private.google_play_purchases p where p.subscription_id=s.id and p.environment='production')
    else true end
  from public.subscriptions s where s.id=subscription_id_value;
$$;
revoke all on function private.google_subscription_gifts_allowed(uuid) from public,anon,authenticated,service_role;
do $$ declare definition text; patched text; begin
  definition:=pg_get_functiondef('public.allocate_platinum_monthly_benefits(integer)'::regprocedure);
  patched:=replace(definition,'where s.tier=''platinum'' and s.status',
    'where private.google_subscription_gifts_allowed(s.id) and s.tier=''platinum'' and s.status');
  patched:=replace(patched,'and s.tier=''platinum'' and s.status',
    'and private.google_subscription_gifts_allowed(s.id) and s.tier=''platinum'' and s.status');
  if patched=definition then raise exception 'Unknown Platinum worker implementation'; end if;
  execute patched;
  definition:=pg_get_functiondef('public.apply_store_subscription_event(uuid,text,text,text,text,text,text,text,text,text,timestamptz,timestamptz,boolean,bigint,text,text,jsonb)'::regprocedure);
  patched:=replace(definition,chr(10)||'begin'||chr(10),chr(10)||'begin'||chr(10)||
    '  if provider_value=''google'' and environment_value=''sandbox'' then raise exception ''GOOGLE_SANDBOX_USE_VERIFIED_PIPELINE''; end if;'||chr(10));
  if patched=definition then raise exception 'Unknown legacy store implementation'; end if;
  execute patched;
end $$;
do $$ declare item record; begin
  for item in select p.oid::regprocedure as signature from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public' and p.proname in ('record_google_play_test_access','google_play_purchase_subject','google_play_sandbox_members') loop
    execute format('revoke all on function %s from public,anon,authenticated',item.signature);
    execute format('grant execute on function %s to service_role',item.signature);
  end loop;
end $$;
commit;
