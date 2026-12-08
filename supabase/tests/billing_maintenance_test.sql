-- Dedicated local test DB only. All fabricated fixtures are rolled back.
begin;
-- Exercise delayed Cron recovery independently; immediate RTDN grants are covered in billing_final_test.sql.
alter table public.subscriptions disable trigger sync_platinum_subscription;
create extension if not exists pgtap with schema extensions;
select no_plan();
select set_config('request.jwt.claims','{"role":"service_role"}',true);
insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
select '00000000-0000-0000-0000-000000000000',
  ('00000000-0000-4000-8000-0000000071'||lpad(n::text,2,'0'))::uuid,
  'authenticated','authenticated','monthly-fixture-'||n||'@maplov.test','',now(),'{}',
  '{"first_name":"Monthly fixture","date_of_birth":"1990-01-01"}',now(),now()
from generate_series(1,12) n;
update private.platinum_benefit_policy set effective_from=now()-interval '1 day';
-- Verified commercial fixtures; unclassified legacy Google sources are tested
-- separately in google_play_test_access_test.sql and must not receive new gifts.
insert into public.subscriptions(user_id,tier,provider,status,current_period_start,current_period_end,is_current,product_id,auto_renew_enabled,receipt_metadata)
select ('00000000-0000-4000-8000-0000000071'||lpad(n::text,2,'0'))::uuid,'platinum','google',
  case when n=1 then 'cancelled' else 'active' end,now()-interval '2 days',
  now()+make_interval(months=>case n%4 when 1 then 1 when 2 then 3 when 3 then 6 else 12 end),false,
  'maplov_platinum',n<=4 and n<>1,
  jsonb_build_object('environment','production','base_plan_id',case when n<=4 then 'platinum-'||case n%4 when 1 then 'monthly' when 2 then 'quarterly' when 3 then 'semiannual' else 'yearly' end
    else 'platinum-prepaid-'||case n%4 when 1 then '1m' when 2 then '3m' when 3 then '6m' else '12m' end end)
  from generate_series(1,8) n;
insert into public.subscriptions(user_id,tier,provider,status,current_period_start,current_period_end,is_current)
values('00000000-0000-4000-8000-000000007109','vip','manual','active',now(),now()+interval '3 months',true),
 ('00000000-0000-4000-8000-000000007110','platinum','manual','expired',now()-interval '2 months',now()-interval '1 month',true);

select is((public.allocate_platinum_monthly_benefits()->>'granted')::integer,8,
  'All four durations, renewing and prepaid, receive their first monthly grant');
select is((select count(*)::integer from private.platinum_monthly_allocations where boosts_remaining=4 and super_likes_remaining=30 and user_id::text like '00000000-0000-4000-8000-0000000071%'),8,
  'Each grant contains four Boost credits and exactly thirty Super Likes');
select is((public.allocate_platinum_monthly_benefits()->>'granted')::integer,0,'Repeated worker invocation cannot allocate twice');
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000007101'),30,
  'Cancellation retains gifts while the paid membership is valid');
select is((select count(*)::integer from private.platinum_monthly_allocations where user_id in (
  '00000000-0000-4000-8000-000000007109','00000000-0000-4000-8000-000000007110')),0,
  'VIP promotions and already expired memberships receive no Platinum gifts');
select is((select member_threshold from private.founding_vip_promotion where singleton),1000,
  'The validated 1000-account VIP promotion threshold is unchanged');

-- Simulate a delayed worker during a yearly membership; direct anchor+N months
-- keeps monthly periods rather than granting just once per annual payment.
update private.platinum_benefit_policy set unused_policy='carry';
insert into public.subscriptions(user_id,tier,provider,status,current_period_start,current_period_end,is_current)
values('00000000-0000-4000-8000-000000007111','platinum','apple','active',now()-interval '3 months',now()+interval '9 months',false);
insert into private.platinum_benefit_memberships(user_id,anchor_at,covered_until,next_due_at)
values('00000000-0000-4000-8000-000000007111',now()-interval '2 months 1 day',now()+interval '9 months',now()-interval '2 months');
select is((public.allocate_platinum_monthly_benefits()->>'granted')::integer,3,'Carry policy catches up missed calendar-month allocations');
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000007111'),90,
  'A yearly source credits monthly buckets, including a delayed run');
update public.subscriptions set current_period_end=now()+interval '18 months' where user_id='00000000-0000-4000-8000-000000007111';
select is((public.allocate_platinum_monthly_benefits()->>'granted')::integer,0,'A prepaid extension/renewal does not reset the monthly allowance');
update public.subscriptions set status='expired',current_period_end=now()-interval '1 second' where user_id='00000000-0000-4000-8000-000000007111';
select is((public.allocate_platinum_monthly_benefits()->>'granted')::integer,0,'Effective expiration stops all new grants');
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000007111'),90,
  'Carry policy preserves earned unused units after membership expiration');

-- Distinct sources must not double the monthly allocation.
insert into public.subscriptions(user_id,tier,provider,status,current_period_start,current_period_end,is_current)
values('00000000-0000-4000-8000-000000007101','platinum','stripe','active',now()-interval '1 day',now()+interval '1 year',false);
select is((public.allocate_platinum_monthly_benefits()->>'granted')::integer,0,'Overlapping Google/Stripe Platinum grants are not duplicated');

set local role authenticated;
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000007101"}',true);
select throws_ok($$select public.allocate_platinum_monthly_benefits()$$,'42501',null,'Clients cannot run the allocation worker');
select throws_ok($$select public.google_voided_scan_claim()$$,'42501',null,'Clients cannot access the private refund scan');
select throws_ok($$select public.admin_billing_maintenance()$$,'P0001','Administrator required','Ordinary users cannot inspect billing supervision');
select throws_ok($$select public.admin_set_platinum_benefit_policy('carry')$$,'P0001','Administrator required','Ordinary users cannot change benefit policy');
select is((public.my_platinum_benefits()->>'boosts')::integer,4,'Members see their own unused Boost credits');
create temporary table first_monthly_boost as select public.activate_my_platinum_boost('00000000-0000-4000-8000-000000007201') as id;
select is(public.activate_my_platinum_boost('00000000-0000-4000-8000-000000007201'),(select id from first_monthly_boost),
  'Retrying the same activation returns the existing Boost');
select is((public.my_platinum_benefits()->>'boosts')::integer,3,'An idempotent activation spends one credit');
reset role;
select is((select extract(epoch from expires_at-starts_at)::integer from public.payment_entitlements where id=(select id from first_monthly_boost)),1800,
  'The included Boost lasts exactly 30 minutes, as specified in the catalog');

-- Add independently purchased credits, spend one gift using the real SQL path,
-- then expire remaining gifts. Independent credits must survive intact.
select set_config('request.jwt.claims','{"role":"service_role"}',true);
update public.user_consumable_balances set super_likes_balance=super_likes_balance+5 where user_id='00000000-0000-4000-8000-000000007101';
insert into public.profile_photos(id,user_id,storage_path,display_order,is_primary,moderation_status)
values('00000000-0000-4000-8000-000000007301','00000000-0000-4000-8000-000000007102','monthly-fixture/photo.jpg',0,true,'visible');
set local role authenticated;
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000007101"}',true);
select lives_ok($$select public.toggle_my_photo_super_like('00000000-0000-4000-8000-000000007301')$$,'The existing Super Like action spends an included unit');
reset role;
select is((select super_likes_remaining from private.platinum_monthly_allocations where user_id='00000000-0000-4000-8000-000000007101'),29,
  'Gift spending is tracked separately from independent purchases');
update private.platinum_monthly_allocations set expires_at=now()-interval '1 second' where user_id='00000000-0000-4000-8000-000000007101';
set local role authenticated;
select is((public.my_platinum_benefits()->>'boosts')::integer,0,'Expired unused Boost credits cannot be activated');
select throws_ok($$select public.activate_my_platinum_boost('00000000-0000-4000-8000-000000007202')$$,'P0001','No Platinum Boost credit available',
  'The RPC rejects redemption after expiry');
reset role;
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000007101'),5,
  'Expiring unused gifts preserves all five independently purchased credits');
select ok((select expires_at>now() from public.payment_entitlements where id=(select id from first_monthly_boost)),
  'An already activated Boost is not removed when unused gifts expire');

-- Durable pagination, lease, deduplication and partial-refund metadata.
select set_config('request.jwt.claims','{"role":"service_role"}',true);
create temporary table scan as select public.google_voided_scan_claim() as value;
select ok((select (value->>'start')::timestamptz>=now()-interval '30 days' from scan),'Refund scan respects Google thirty-day window');
select is((public.google_voided_scan_claim()->>'busy')::boolean,true,'A concurrent scanner cannot acquire an active lease');
select lives_ok($$select public.google_voided_scan_page((select (value->>'lease')::uuid from scan),
  '[{"purchaseToken":"mock-voided-token","orderId":"mock-voided-order","voidedTimeMillis":"1700000000000","voidedQuantity":2}]','next-page')$$,
  'A page and its partial quantity are durably recorded');
select lives_ok($$select public.google_voided_scan_page((select (value->>'lease')::uuid from scan),
  '[{"purchaseToken":"mock-voided-token","orderId":"mock-voided-order","voidedTimeMillis":"1700000000000","voidedQuantity":2}]','next-page')$$,
  'Overlapping pages are idempotent');
select is((select count(*)::integer from private.google_voided_events),1,'Duplicate page entries create one refund event');
select is((select quantity from private.google_voided_events),2,'Partial void quantity is retained without blindly deducting it');
select public.google_voided_scan_release((select (value->>'lease')::uuid from scan));
delete from scan;
insert into scan select public.google_voided_scan_claim();
select is((select value->>'pageToken' from scan),'next-page','The next worker resumes the stored page token');
select throws_ok($$select public.google_voided_scan_page('00000000-0000-4000-8000-000000007999','[]',null)$$,
  'P0001','Scan lease expired','An obsolete lease cannot move the cursor');
select public.google_voided_scan_page((select (value->>'lease')::uuid from scan),'[]',null);
select ok((select watermark is not null and page_token is null from private.google_voided_scan),'The completed window advances its watermark');
select public.google_voided_scan_release((select (value->>'lease')::uuid from scan));
select public.google_voided_result((select id from private.google_voided_events),false,true);
select is((select state from private.google_voided_events),'review','Unverifiable refunds are retained for operator review');
select public.google_voided_result((select id from private.google_voided_events),true);
select public.google_voided_result((select id from private.google_voided_events),false);
select is((select state from private.google_voided_events),'processed',
  'A late failure from a concurrent worker cannot reopen an already processed refund');

insert into private.google_play_purchases(token_hash,purchase_token,user_id,environment,kind,product_id,status,snapshot,verified_at)
values(encode(extensions.digest('mock-maint-retry','sha256'),'hex'),'mock-maint-retry',
  '00000000-0000-4000-8000-000000007101','sandbox','one_time','super_likes_5','active','{}',now());
select public.google_play_reconciliation_result('mock-maint-retry',false);
select is((select verification_attempts from private.google_play_purchases where purchase_token='mock-maint-retry'),1,
  'Failed provider rereads have a durable retry count');
select is((select last_error_code from private.google_play_purchases where purchase_token='mock-maint-retry'),'PROVIDER_RECHECK_FAILED',
  'Reconciliation errors appear as safe codes in administrative supervision');
select ok((select next_attempt_at>now() from private.google_play_purchases where purchase_token='mock-maint-retry'),
  'Failed provider rereads have a retry backoff');
select public.google_play_reconciliation_result('mock-maint-retry',true);
select ok((select verification_attempts=0 and last_error_code is null from private.google_play_purchases where purchase_token='mock-maint-retry'),
  'A successful provider reread clears the verification failure');

update public.profiles set role='admin' where id='00000000-0000-4000-8000-000000007112';
set local role authenticated;
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000007112"}',true);
select lives_ok($$select public.admin_set_platinum_benefit_policy('expire')$$,'A full administrator can configure future rollover policy');
select is(public.admin_billing_maintenance()->>'policy','expire','The existing admin Payments panel can read policy');
select ok(not public.admin_billing_maintenance()::text like '%mock-voided-token%','Admin supervision never reveals purchase tokens');
select ok(not public.admin_billing_maintenance()::text like '%pageToken%','Admin supervision never reveals pagination credentials');
select ok(jsonb_array_length(public.admin_billing_maintenance()->'refunds')=1,'Admin supervision includes refund review entries');
reset role;
select ok(not has_table_privilege('authenticated','private.platinum_monthly_allocations','SELECT'),'Allocation tables remain private');
select ok(not has_table_privilege('authenticated','private.google_voided_events','SELECT'),'Raw refund events remain private');
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select lives_ok($$delete from auth.users where id='00000000-0000-4000-8000-000000007101'$$,
  'Account deletion still cascades monthly allocations and activated Boosts without foreign-key conflicts');
select * from finish();
rollback;
