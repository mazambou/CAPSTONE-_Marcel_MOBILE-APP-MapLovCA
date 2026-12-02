-- Display evidence only. No change to grants, balances, renewals or promotions.
begin;
create table private.google_play_purchase_details (
  token_hash text not null references private.google_play_purchases(token_hash) on delete cascade,
  order_id text not null,
  product_id text not null,
  quantity integer not null check(quantity>0),
  acknowledgement_state text check(acknowledgement_state in ('ACKNOWLEDGEMENT_STATE_PENDING','ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED')),
  consumption_state text check(consumption_state in ('CONSUMPTION_STATE_YET_TO_BE_CONSUMED','CONSUMPTION_STATE_CONSUMED')),
  provider_verified_at timestamptz,
  verified_total jsonb,
  provider_title text,
  order_state text,
  financial_state text not null check(financial_state in ('verified','unavailable')),
  financial_http_status integer,
  financial_verified_at timestamptz,
  updated_at timestamptz not null default now(),
  primary key(token_hash,order_id)
);
alter table private.google_play_purchase_details enable row level security;
revoke all on private.google_play_purchase_details from public,anon,authenticated,service_role;

create function public.record_google_play_purchase_details(token_hash_value text,details_value jsonb)
returns void language plpgsql security definer set search_path='' as $$
declare purchase private.google_play_purchases%rowtype; money jsonb:=details_value->'verified_total';
begin
  if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
  select * into purchase from private.google_play_purchases where token_hash=token_hash_value;
  if purchase.token_hash is null or details_value->>'order_id' is distinct from purchase.snapshot->>'orderId'
    or details_value->>'product_id' is distinct from purchase.product_id
    or (details_value->>'quantity')::integer is distinct from (purchase.snapshot->>'quantity')::integer then
    raise exception 'Purchase display evidence does not match the verified receipt';
  end if;
  if details_value->>'financial_state'='verified' then
    if money is null or coalesce(jsonb_typeof(money->'units'),'')<>'string' or coalesce(money->>'units','')!~'^\d{1,15}$'
      or coalesce(money->>'currencyCode','')!~'^[A-Z]{3}$' or coalesce(jsonb_typeof(money->'nanos'),'')<>'number'
      or (money->>'nanos')::numeric<0 or (money->>'nanos')::numeric>=1000000000
      or mod((money->>'nanos')::numeric,1)<>0 or details_value->>'financial_verified_at' is null then
      raise exception 'Invalid provider money evidence';
    end if;
  elsif money is not null then raise exception 'Unverified money must not be recorded';
  end if;
  insert into private.google_play_purchase_details(token_hash,order_id,product_id,quantity,acknowledgement_state,consumption_state,
    provider_verified_at,verified_total,provider_title,order_state,financial_state,financial_http_status,financial_verified_at)
  values(token_hash_value,details_value->>'order_id',purchase.product_id,(details_value->>'quantity')::integer,
    details_value->>'acknowledgement_state',details_value->>'consumption_state',(details_value->>'provider_verified_at')::timestamptz,
    money,left(details_value->>'provider_title',500),details_value->>'order_state',details_value->>'financial_state',
    (details_value->>'financial_http_status')::integer,(details_value->>'financial_verified_at')::timestamptz)
  on conflict(token_hash,order_id) do update set
    acknowledgement_state=case when google_play_purchase_details.acknowledgement_state='ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED'
      then google_play_purchase_details.acknowledgement_state else coalesce(excluded.acknowledgement_state,google_play_purchase_details.acknowledgement_state) end,
    consumption_state=case when google_play_purchase_details.consumption_state='CONSUMPTION_STATE_CONSUMED'
      then google_play_purchase_details.consumption_state else coalesce(excluded.consumption_state,google_play_purchase_details.consumption_state) end,
    provider_verified_at=greatest(excluded.provider_verified_at,google_play_purchase_details.provider_verified_at),
    verified_total=coalesce(excluded.verified_total,google_play_purchase_details.verified_total),
    provider_title=coalesce(excluded.provider_title,google_play_purchase_details.provider_title),
    order_state=coalesce(excluded.order_state,google_play_purchase_details.order_state),
    financial_state=case when excluded.verified_total is not null or google_play_purchase_details.verified_total is not null then 'verified' else 'unavailable' end,
    financial_http_status=excluded.financial_http_status,
    financial_verified_at=coalesce(excluded.financial_verified_at,google_play_purchase_details.financial_verified_at),updated_at=now();
end $$;
revoke all on function public.record_google_play_purchase_details(text,jsonb) from public,anon,authenticated;
grant execute on function public.record_google_play_purchase_details(text,jsonb) to service_role;

create function public.admin_billing_transactions(limit_value integer default 300)
returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
  if not private.is_full_admin(auth.uid()) then raise exception 'Administrator required'; end if;
  return coalesce((select jsonb_agg(value order by created_at desc) from (
    select * from (
      select t.created_at,jsonb_build_object('id',t.id,'kind','payment','user_id',t.user_id,
        'provider',t.provider,'product_id',t.product_id,'tier',t.tier,'event_type',t.event_type,'status',t.status,
        'amount_minor',case when t.provider='google' then null else t.amount_minor end,'currency_code',t.currency_code,
        'created_at',t.created_at,'purchased_at',case when p.kind='one_time' then (p.snapshot->>'periodStart')::timestamptz else t.created_at end,
        'order_id',t.provider_transaction_id,'environment',t.environment,
        'quantity',(p.snapshot->>'quantity')::integer,'granted_units',otp.quantity,
        'refunded_quantity',(p.snapshot->>'refundedQuantity')::integer,
        'verified_total',d.verified_total,'financial_state',d.financial_state,'financial_http_status',d.financial_http_status,
        'financial_verified_at',d.financial_verified_at,'order_state',d.order_state,
        'acknowledgement_state',d.acknowledgement_state,'consumption_state',d.consumption_state,
        'provider_verified_at',d.provider_verified_at,'finalized_at',p.finalized_at,'needs_finalization',p.needs_finalization,
        'origin','paid','revenue_eligible',t.environment='production' and t.event_type in ('purchase','renewal')
          and t.status in ('active','cancelled') and case when t.provider='google' then d.verified_total is not null
            and d.order_state in ('PROCESSED','PARTIALLY_REFUNDED') else t.amount_minor is not null and t.currency_code is not null end) value
      from public.payment_transactions t
      left join private.google_play_purchase_details d on t.provider='google' and d.order_id=t.provider_transaction_id
      left join private.google_play_purchases p on t.provider='google' and p.user_id=t.user_id and p.product_id=t.product_id
        and ((d.token_hash is not null and p.token_hash=d.token_hash) or (d.token_hash is null and p.snapshot->>'orderId'=t.provider_transaction_id))
      left join public.one_time_purchases otp on otp.id=p.purchase_id
      union all
      select s.created_at,jsonb_build_object('id',s.id,'kind','membership_grant','user_id',s.user_id,
        'provider',s.provider,'product_id',s.product_id,'tier',s.tier,'event_type','grant',
        'status',case when s.current_period_end<=now() then 'expired' else s.status end,
        'created_at',s.created_at,'expires_at',s.current_period_end,'revenue_eligible',false,
        'origin',case when coalesce(s.receipt_metadata->>'purpose',s.receipt_metadata->>'source',s.receipt_metadata->>'promotion_key')
          in ('founding_vip_first_1000','founding_vip_1000','founding_vip_promotion','welcome_vip_first_1000') then 'welcome_offer' else 'administrative' end) value
      from public.subscriptions s where s.provider='manual'
    ) all_rows order by created_at desc limit greatest(1,least(limit_value,500))
  ) limited), '[]'::jsonb);
end $$;
revoke all on function public.admin_billing_transactions(integer) from public,anon;
grant execute on function public.admin_billing_transactions(integer) to authenticated;
commit;
