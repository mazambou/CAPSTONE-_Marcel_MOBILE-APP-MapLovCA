-- Fabricated verified provider snapshots; no external calls and no real purchase.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();
select set_config('request.jwt.claims','{"role":"service_role"}',true);
insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
select '00000000-0000-0000-0000-000000000000',
  ('00000000-0000-4000-8000-00000000810'||n)::uuid,'authenticated','authenticated',
  'billing-access-'||n||'@maplov.test','',now(),'{}',
  '{"first_name":"Billing access fixture","date_of_birth":"1990-01-01"}',now(),now()
from generate_series(1,3) n;
create function pg_temp.access_snapshot(token text,product text default 'super_likes_5',state text default 'active',environment text default 'sandbox')
returns jsonb language sql volatile as $$
  select jsonb_build_object('token',token,'productId',product,
    'kind',case when product='super_likes_5' then 'one_time' else 'subscription' end,
    'purchaseOptionId','super-likes-5','basePlanId','platinum-yearly',
    'tier','platinum','status',state,'environment',environment,
    'periodStart',now()-interval '1 day','periodEnd',now()+interval '1 year',
    'verifiedAt',clock_timestamp(),'orderId','mock-order-'||token,
    'obfuscatedAccountId',encode(extensions.digest('00000000-0000-4000-8000-000000008101','sha256'),'hex'),
    'quantity',3,'refundedQuantity',0,'needsFinalization','none','autoRenewEnabled',true);
$$;

select throws_ok($$select public.apply_google_play_purchase(pg_temp.access_snapshot('not-authorized'),
  '00000000-0000-4000-8000-000000008101')$$,'42501','GOOGLE_TEST_ACCOUNT_NOT_ALLOWED',
  'Sandbox default is deny even for a valid authenticated account');
select throws_ok($$select public.apply_google_play_purchase(pg_temp.access_snapshot('email-race'),
  '00000000-0000-4000-8000-000000008101',true,false,'previous-address@maplov.test')$$,
  '42501','GOOGLE_TEST_ACCOUNT_NOT_ALLOWED','An attestation for an old email cannot authorize the current different email');
select lives_ok($$select public.apply_google_play_purchase(pg_temp.access_snapshot('allowed'),
  '00000000-0000-4000-8000-000000008101',true,false,'billing-access-1@maplov.test')$$,'Server-attested active confirmed tester receives a verified purchase');
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000008101'),15,
  'An authorized test purchase credits exactly the verified quantity');
select lives_ok($$select public.apply_google_play_purchase(pg_temp.access_snapshot('allowed'),
  '00000000-0000-4000-8000-000000008101',true,false,'billing-access-1@maplov.test')$$,'Restoration/replay is still idempotent');
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000008101'),15,
  'Replaying a permitted test purchase does not double credit');
select throws_ok($$select public.apply_google_play_purchase(pg_temp.access_snapshot('allowed'),
  '00000000-0000-4000-8000-000000008102',true,false,'billing-access-1@maplov.test')$$,'P0001','Google purchase belongs to another account',
  'Test authorization does not bypass receipt ownership');

-- Lost authorization must block new grants but allow exact, targeted refunds.
update public.user_consumable_balances set super_likes_balance=super_likes_balance+5 where user_id='00000000-0000-4000-8000-000000008101';
select throws_ok($$select public.apply_google_play_purchase(pg_temp.access_snapshot('new-after-loss'),
  '00000000-0000-4000-8000-000000008101',false,false)$$,'42501','GOOGLE_TEST_ACCOUNT_NOT_ALLOWED','Removed testers cannot buy a new pack');
select lives_ok($$select public.apply_google_play_purchase(pg_temp.access_snapshot('allowed')||'{"refundedQuantity":2}',
  null,false,false)$$,'A partial refund can be processed without a user session or remaining test authorization');
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000008101'),10,
  'Partial refund removes ten test units and preserves independent credits');
select lives_ok($$select public.apply_google_play_purchase(pg_temp.access_snapshot('allowed')||'{"refundedQuantity":3,"status":"refunded"}',
  null,false,false)$$,'Full revocation remains processable after test access is disabled');
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000008101'),5,
  'Full refund preserves all five independently acquired credits');
select lives_ok($$select public.apply_google_play_purchase(pg_temp.access_snapshot('allowed'),null,false,false)$$,
  'A later active snapshot cannot resurrect refunded benefits for a disallowed tester');
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000008101'),5,
  'A restoration after revocation grants no new credits');

select public.apply_google_play_purchase(pg_temp.access_snapshot('pending','super_likes_5','pending'),
  '00000000-0000-4000-8000-000000008101',true,false,'billing-access-1@maplov.test');
select public.apply_google_play_purchase(pg_temp.access_snapshot('pending'),null,false,false);
select is((select purchase_id is null from private.google_play_purchases where purchase_token='pending'),true,
  'A pending receipt cannot become a newly credited purchase after authorization loss');

select public.apply_google_play_purchase(pg_temp.access_snapshot('platinum','maplov_platinum'),
  '00000000-0000-4000-8000-000000008101',true,false,'billing-access-1@maplov.test');
select is((select count(*)::integer from private.platinum_monthly_allocations where user_id='00000000-0000-4000-8000-000000008101'),1,'A freshly authorized test membership receives its first monthly lot immediately');
select is((public.allocate_platinum_monthly_benefits()->>'granted')::integer,0,'Cron does not duplicate the already committed monthly lot');
create temporary table initial_period as select current_period_end from public.subscriptions
  where id=(select subscription_id from private.google_play_purchases where purchase_token='platinum');
select public.apply_google_play_purchase(pg_temp.access_snapshot('platinum','maplov_platinum')||jsonb_build_object('periodEnd',now()+interval '2 years'),null,false,false);
select is((select current_period_end from public.subscriptions where id=(select subscription_id from private.google_play_purchases where purchase_token='platinum')),
  (select current_period_end from initial_period),'Authorization loss prevents subscription extension');
select public.record_google_play_test_access('00000000-0000-4000-8000-000000008101',false);
update private.platinum_benefit_memberships set next_cycle=1,anchor_at=now()-interval '1 month 1 day',next_due_at=now()-interval '1 day'
  where user_id='00000000-0000-4000-8000-000000008101';
select is((public.allocate_platinum_monthly_benefits()->>'granted')::integer,0,
  'The background monthly worker cannot grant a second lot to a removed tester');
select public.apply_google_play_purchase(pg_temp.access_snapshot('platinum','maplov_platinum','expired')||jsonb_build_object('periodEnd',now()-interval '1 second'),null,false,false);
select is((select status from public.subscriptions where id=(select subscription_id from private.google_play_purchases where purchase_token='platinum')),
  'expired','The same background route can revoke an already granted subscription');

update auth.users set email_confirmed_at=null where id='00000000-0000-4000-8000-000000008101';
select throws_ok($$select public.apply_google_play_purchase(pg_temp.access_snapshot('unconfirmed'),
  '00000000-0000-4000-8000-000000008101',true,false,'billing-access-1@maplov.test')$$,'42501','GOOGLE_TEST_ACCOUNT_NOT_ALLOWED',
  'Even a stale server attestation cannot bypass current Auth email confirmation');
update auth.users set email_confirmed_at=now() where id='00000000-0000-4000-8000-000000008101';
update public.profiles set status='suspended' where id='00000000-0000-4000-8000-000000008101';
select throws_ok($$select public.apply_google_play_purchase(pg_temp.access_snapshot('inactive'),
  '00000000-0000-4000-8000-000000008101',true,false,'billing-access-1@maplov.test')$$,'42501','GOOGLE_TEST_ACCOUNT_NOT_ALLOWED',
  'Even a stale server attestation cannot grant to an inactive account');
select lives_ok($$select public.apply_google_play_purchase(pg_temp.access_snapshot('allowed','super_likes_5','refunded')||'{"refundedQuantity":3}',
  null,false,false)$$,'Refund cleanup still works while the account is inactive');
update public.profiles set status='active' where id='00000000-0000-4000-8000-000000008101';

-- Legacy receipts without the new ledger also remain reduction-only.
insert into public.subscriptions(user_id,tier,provider,status,current_period_start,current_period_end,
  external_subscription_id,is_current,receipt_metadata)
values('00000000-0000-4000-8000-000000008101','platinum','google','expired',now()-interval '1 day',
  now()+interval '1 year','legacy-expired-test',false,'{"environment":"sandbox"}');
select public.apply_google_play_purchase(pg_temp.access_snapshot('legacy-expired-test','maplov_platinum','cancelled'),null,false,false);
select is((select status from public.subscriptions where external_subscription_id='legacy-expired-test'),
  'expired','A cancelled legacy receipt cannot restore expired rights for a removed tester');
update public.subscriptions set receipt_metadata='{}' where external_subscription_id='legacy-expired-test';
select ok(not coalesce((select private.google_subscription_gifts_allowed(id) from public.subscriptions
  where external_subscription_id='legacy-expired-test'),false),
  'An unclassified legacy Google receipt cannot bypass sandbox authorization for new monthly gifts');

select throws_ok($$select public.apply_google_play_purchase(pg_temp.access_snapshot('commercial-off','super_likes_5','active','production'),
  '00000000-0000-4000-8000-000000008101')$$,'42501','GOOGLE_COMMERCIAL_PURCHASES_DISABLED',
  'A client configuration cannot enable new real-money purchases on the server');
select lives_ok($$select public.apply_google_play_purchase(pg_temp.access_snapshot('existing-commercial','super_likes_5','active','production'),
  '00000000-0000-4000-8000-000000008101',false,true)$$,'An explicit trusted server commercial switch is required for a new paid receipt');
select lives_ok($$select public.apply_google_play_purchase(pg_temp.access_snapshot('existing-commercial','super_likes_5','active','production'),
  '00000000-0000-4000-8000-000000008101',false,false)$$,'Existing paid receipts can still be restored when new sales are disabled');

set local role authenticated;
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000008101"}',true);
select throws_ok($$select public.apply_google_play_purchase('{}',auth.uid(),true,true)$$,'42501',null,
  'Frontend callers cannot supply their own server authorization flags');
select throws_ok($$select public.record_google_play_test_access(auth.uid(),true)$$,'42501',null,
  'Frontend callers cannot change the eligibility cache');
select ok(not has_function_privilege('authenticated','private.apply_google_play_purchase_verified_core(jsonb,uuid)','EXECUTE'),
  'The old verified engine is no longer callable directly by frontend roles');
select ok(not has_function_privilege('service_role','private.apply_google_play_purchase_verified_core(jsonb,uuid)','EXECUTE'),
  'The backend must also use the guarded public engine rather than its private implementation');
select ok(not has_table_privilege('authenticated','private.google_play_test_access','SELECT'),
  'Test access decisions and confirmed emails are private');
reset role;
select is((select member_threshold from private.founding_vip_promotion where singleton),1000,
  'The validated VIP promotion remains unchanged');
select * from finish();
rollback;
