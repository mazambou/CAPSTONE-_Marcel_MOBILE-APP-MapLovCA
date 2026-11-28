-- Mock provider snapshots exercise real SQL, never a real Google payment.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();
select set_config('request.jwt.claims','{"role":"service_role"}',true);
insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,
                       raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
select '00000000-0000-0000-0000-000000000000',
       ('00000000-0000-4000-8000-00000000610'||n)::uuid,'authenticated','authenticated',
       'google-billing-'||n||'@maplov.test','',now(),'{}',
       jsonb_build_object('first_name','Billing '||n,'date_of_birth','1990-01-01'),now(),now()
from generate_series(1,2) n;

set local role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000006101","role":"authenticated"}',true);
select is(public.register_my_google_billing_identity(),
  encode(extensions.digest(auth.uid()::text,'sha256'),'hex'),'Billing identity is computed from the authenticated account');
select throws_ok($$select public.apply_google_play_purchase('{}',auth.uid())$$,'42501',
  'permission denied for function apply_google_play_purchase','Clients cannot grant store purchases');
select throws_ok($$select public.google_play_retry_work()$$,'42501',
  'permission denied for function google_play_retry_work','Clients cannot read purchase tokens or retry queue');
select ok(not has_table_privilege('authenticated','private.google_play_purchases','select'),'Raw tokens are private');
reset role;
select set_config('request.jwt.claims','{"role":"service_role"}',true);

-- Service-side attestation for these already-confirmed synthetic test accounts.
-- No production access configuration is changed by a rolled-back fixture.
create function pg_temp.apply_verified_google_purchase(snapshot_value jsonb,claim_user uuid default null)
returns jsonb language sql volatile as $$
  select public.apply_google_play_purchase(snapshot_value,claim_user,true,false,
    (select email from auth.users where id=coalesce(claim_user,'00000000-0000-4000-8000-000000006101'::uuid)));
$$;

create function pg_temp.snapshot(product text, token text, base_plan text default null, state text default 'active',
  qty integer default 1,refunded integer default 0)
returns jsonb language sql volatile as $$
  select jsonb_build_object('kind',case when base_plan is null then 'one_time' else 'subscription' end,
    'token',token,'productId',product,'basePlanId',base_plan,'purchaseOptionId',replace(product,'_','-'),
    'status',state,'environment','sandbox','verifiedAt',clock_timestamp(),
    'periodStart',now()-interval '1 hour','periodEnd',now()+interval '1 month',
    'obfuscatedAccountId',encode(extensions.digest('00000000-0000-4000-8000-000000006101','sha256'),'hex'),
    'orderId','mock-order-'||token,'quantity',qty,'refundedQuantity',refunded,
    'autoRenewEnabled',base_plan not like '%prepaid%',
    'needsFinalization',case when state='active' then case when base_plan is null then 'consume' else 'acknowledge' end else 'none' end);
$$;

-- The independent promotional/Apple/Stripe rights must survive Google events.
insert into public.subscriptions(user_id,tier,provider,status,external_subscription_id,
  current_period_start,current_period_end,is_current,receipt_metadata)
values
 ('00000000-0000-4000-8000-000000006101','vip','manual','active','mock-promotion',now(),now()+interval '3 months',true,'{"promotion":"first_100_eligible"}'),
 ('00000000-0000-4000-8000-000000006101','plus','stripe','active','mock-stripe',now(),now()+interval '1 month',false,'{}'),
 ('00000000-0000-4000-8000-000000006101','vip','apple','active','mock-apple',now(),now()+interval '1 month',false,'{}');

select is((pg_temp.apply_verified_google_purchase(pg_temp.snapshot('maplov_premium_plus','plus-monthly','plus-monthly'),
  '00000000-0000-4000-8000-000000006101')->>'entitled')::boolean,true,'Premium Plus monthly grants verified rights');
select is((select tier::text from public.subscriptions where provider='google' and product_id='maplov_premium_plus'),
  'plus','The product, not a client tier assertion, determines Plus');
select is(private.actual_subscription_tier('00000000-0000-4000-8000-000000006101')::text,'vip','A lower Google plan does not remove independent VIP');
select is((select is_current from public.subscriptions where external_subscription_id='mock-promotion'),true,'Google preserves the current promotion row');
select is((select current_period_end from public.subscriptions where external_subscription_id='mock-promotion'),
          now()+interval '3 months','Google preserves the full three-month promotion period');

select lives_ok($$select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('maplov_premium_vip','vip-quarterly','vip-quarterly'))$$,'VIP quarterly is accepted');
select lives_ok($$select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('maplov_platinum','platinum-yearly','platinum-yearly'))$$,'Platinum yearly is accepted');
select is(private.actual_subscription_tier('00000000-0000-4000-8000-000000006101')::text,'platinum','Highest live entitlement wins');
select lives_ok($$select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('maplov_premium_plus','prepaid-one','plus-prepaid-3m'))$$,'Prepaid membership uses verified expiry');
select lives_ok($$select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('maplov_premium_plus','prepaid-two','plus-prepaid-6m')||jsonb_build_object('linkedToken','prepaid-one','periodEnd',now()+interval '9 months'))$$,
  'A prepaid top-up is linked and its provider expiry is retained');
select is((select status from private.google_play_purchases where purchase_token='prepaid-one'),'expired','A linked superseded token does not remain entitled');
select lives_ok($$select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('maplov_premium_plus','prepaid-one','plus-prepaid-3m'))$$,'Late events for replaced tokens can be reconciled');
select is((select status from private.google_play_purchases where purchase_token='prepaid-one'),'expired','A late old-token event cannot reactivate the replaced plan');

select throws_ok($$select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('maplov_premium_plus','plus-monthly','plus-monthly'),
  '00000000-0000-4000-8000-000000006102')$$,'P0001','Google purchase belongs to another account','A receipt cannot be replayed on a different MapLov account');
select throws_ok($$select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('maplov_premium_plus','bad-plan','vip-monthly'))$$,
  'P0001','Unknown Google base plan','The SQL boundary rejects an invalid base plan');
select throws_ok($$select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('super_likes_5','bad-option')||'{"purchaseOptionId":"wrong"}')$$,
  'P0001','Unknown Google purchase option','The SQL boundary rejects an invalid purchase option');

select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('maplov_premium_plus','pending-sub','plus-monthly','pending'));
select is((select status from private.google_play_purchases where purchase_token='pending-sub'),'pending','Pending subscription is retained without activation');
select is((select needs_finalization from private.google_play_purchases where purchase_token='pending-sub'),'none','Pending payments are never acknowledged');
select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('maplov_premium_plus','pending-sub','plus-monthly','active'));
select is((select status from private.google_play_purchases where purchase_token='pending-sub'),'active','A subsequently completed payment can activate');
select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('maplov_premium_plus','pending-sub','plus-monthly','cancelled'));
select is((select (current_period_end>now()) from public.subscriptions where id=(select subscription_id from private.google_play_purchases where purchase_token='pending-sub')),
  true,'Cancellation retains the paid period');
select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('maplov_premium_plus','pending-sub','plus-monthly','expired')||jsonb_build_object('verifiedAt',now()-interval '1 day'));
select is((select status from private.google_play_purchases where purchase_token='pending-sub'),'cancelled','An older verification cannot replace a newer snapshot');

select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('maplov_platinum','platinum-yearly','platinum-yearly','expired'));
select is(private.actual_subscription_tier('00000000-0000-4000-8000-000000006101')::text,'vip','Google expiration restores independent valid VIP');
select is((select status from public.subscriptions where external_subscription_id='mock-stripe'),'active','Google expiration cannot modify Stripe');
select is((select status from public.subscriptions where external_subscription_id='mock-apple'),'active','Google expiration cannot modify Apple');

-- Exactly one credit/grant per token; all ten configured products are supported.
select lives_ok(format('select pg_temp.apply_verified_google_purchase(pg_temp.snapshot(%L,%L))',product,'extra-'||product),
  'One-time product '||product) from (values('boost_30min'),('boost_3h'),('boost_24h'),
    ('country_pass_24h'),('country_pass_7d'),('international_pass_24h'),('international_pass_7d'),
    ('super_likes_5'),('super_likes_15'),('super_likes_30')) products(product);
select is((select count(*) from public.one_time_purchases where user_id='00000000-0000-4000-8000-000000006101' and provider='google'),
  10::bigint,'All ten products share the existing purchase history');
select is((select super_likes_balance from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000006101'),50::bigint,'Packs grant exactly 5 + 15 + 30 credits');
select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('super_likes_5','extra-super_likes_5'));
select is((select super_likes_balance from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000006101'),50::bigint,'A replay cannot credit the same token twice');
select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('super_likes_5','repeat-super_likes_5'));
select is((select super_likes_balance from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000006101'),55::bigint,'A distinct repeat purchase grants its own credits');
select is((select extract(epoch from expires_at-starts_at)::integer from public.payment_entitlements where product_id='boost_30min' and user_id='00000000-0000-4000-8000-000000006101'),1800,'Boost grants exactly 30 minutes');
select is((select extract(epoch from expires_at-starts_at)::integer from public.payment_entitlements where product_id='country_pass_7d' and user_id='00000000-0000-4000-8000-000000006101'),604800,'Country Pass grants exactly seven days');

select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('super_likes_5','pending-pack',null,'pending'));
select is((select count(*) from public.one_time_purchases where provider_transaction_id='mock-order-pending-pack'),0::bigint,'A pending consumable never grants credits');
select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('super_likes_5','pending-pack',null,'refunded',1,1));
select is((select needs_finalization from private.google_play_purchases where purchase_token='pending-pack'),'none','A rejected/cancelled consumable is not consumed');

select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('super_likes_15','multi-pack',null,'active',3));
select is((select super_likes_balance from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000006101'),100::bigint,'Verified multi-quantity pack grants exactly 3 × 15 credits');
select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('super_likes_15','multi-pack',null,'active',3,1));
select is((select super_likes_balance from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000006101'),85::bigint,'Partial refund removes only its purchased quantity');
select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('super_likes_15','multi-pack',null,'active',3,1));
select is((select super_likes_balance from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000006101'),85::bigint,'Partial refund replay cannot debit twice');
select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('super_likes_15','multi-pack',null,'refunded',3,3));
select is((select super_likes_balance from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000006101'),55::bigint,'Full refund preserves credits from other purchases');
select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('super_likes_15','multi-pack',null,'active',3,0));
select is((select super_likes_balance from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000006101'),55::bigint,'Refunded quantities cannot be resurrected by stale provider state');

select public.google_play_finalization_result(encode(extensions.digest('extra-super_likes_5','sha256'),'hex'),false);
select is((select needs_finalization from private.google_play_purchases where purchase_token='extra-super_likes_5'),'consume','Failed consumption retains its durable job');
select public.google_play_finalization_result(encode(extensions.digest('extra-super_likes_5','sha256'),'hex'),true);
select is((select needs_finalization from private.google_play_purchases where purchase_token='extra-super_likes_5'),'none','Successful consumption finishes the job without changing credits');
select public.google_play_inbox_record('duplicate-message','{"testNotification":{}}','processed');
select public.google_play_inbox_record('duplicate-message','{"testNotification":{}}','pending');
select is((select state from private.google_play_inbox where message_id='duplicate-message'),'processed','A duplicate delivery cannot unprocess an event');

-- Spending and refunding a pack must not debit unrelated credits.
insert into public.user_consumable_balances(user_id,super_likes_balance)
values('00000000-0000-4000-8000-000000006102',5);
select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('super_likes_15','consumed-pack')||jsonb_build_object(
  'obfuscatedAccountId',encode(extensions.digest('00000000-0000-4000-8000-000000006102','sha256'),'hex')),
  '00000000-0000-4000-8000-000000006102');
create temp table google_spend_photos(id uuid);
insert into public.profile_photos(user_id,storage_path,display_order,moderation_status)
select '00000000-0000-4000-8000-000000006101','00000000-0000-4000-8000-000000006101/billing-'||n||'.jpg',n,'visible'
from generate_series(1,3) n;
insert into google_spend_photos select id from public.profile_photos
where user_id='00000000-0000-4000-8000-000000006101' and storage_path like '%/billing-%.jpg';
grant select on google_spend_photos to authenticated;
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000006102","role":"authenticated"}',true);
select public.toggle_my_photo_super_like(id) from google_spend_photos;
reset role;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select is((select super_likes_balance from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000006102'),
  17::bigint,'Real Super Like consumption debits three credits');
select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('super_likes_15','consumed-pack',null,'refunded',1,1)||jsonb_build_object(
  'obfuscatedAccountId',encode(extensions.digest('00000000-0000-4000-8000-000000006102','sha256'),'hex')),
  '00000000-0000-4000-8000-000000006102');
select is((select super_likes_balance from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000006102'),
  5::bigint,'Refund removes only remaining Google credits and preserves the five unrelated credits');
select is((select refunded_spent_units from private.google_credit_allocations where user_id='00000000-0000-4000-8000-000000006102'),
  3::bigint,'Already spent refunded units are recorded for review without a negative balance');

create temp table google_timed_before as select id,expires_at from public.payment_entitlements
where user_id='00000000-0000-4000-8000-000000006101' and product_id<>'boost_30min';
select pg_temp.apply_verified_google_purchase(pg_temp.snapshot('boost_30min','extra-boost_30min',null,'refunded',1,1));
select ok((select expires_at<=now() from public.payment_entitlements where user_id='00000000-0000-4000-8000-000000006101' and product_id='boost_30min'),
  'Refund revokes the purchased Boost');
select is((select count(*) from google_timed_before b join public.payment_entitlements e on e.id=b.id where e.expires_at<>b.expires_at),
  0::bigint,'Refund does not shorten any other Pass or Boost');

-- Verify the guards/ranking actually target the engine behind photo gates.
select is(private.subscription_tier_rank('platinum'),3,'Platinum is the highest Discovery tier');
select ok(position('order by value.sort_tier desc' in pg_get_functiondef('private.discover_profiles_page(text,jsonb,jsonb,integer)'::regprocedure))>0,
  'The real Discovery engine orders by tier, then existing Boost and filters');
select ok(position('sort_boost' in pg_get_functiondef('private.discover_profiles_page(text,jsonb,jsonb,integer)'::regprocedure))>0,
  'Boost ordering remains implemented behind the photo gate');

select * from finish();
rollback;
