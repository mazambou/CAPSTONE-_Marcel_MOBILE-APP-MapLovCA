begin;
create extension if not exists pgtap with schema extensions;
select no_plan();
select set_config('request.jwt.claims','{"role":"service_role"}',true);
insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
select '00000000-0000-0000-0000-000000000000',('00000000-0000-4000-8000-00000000920'||n)::uuid,
'authenticated','authenticated','final-'||n||'@maplov.test','',now(),'{}','{"first_name":"Final fixture","date_of_birth":"1990-01-01"}',now(),now() from generate_series(1,3)n;
update public.profiles set role='admin' where id='00000000-0000-4000-8000-000000009203';
update private.platinum_benefit_policy set effective_from=now()-interval '100 days';
insert into public.subscriptions(id,user_id,tier,provider,status,current_period_start,current_period_end,is_current,receipt_metadata)
values('00000000-0000-4000-8000-000000009211','00000000-0000-4000-8000-000000009201','vip','manual','active',now(),now()+interval '3 months',true,'{"purpose":"temporary_feature_test"}');
create temporary table vip_before as select to_jsonb(s) x from public.subscriptions s where id='00000000-0000-4000-8000-000000009211';
grant select on vip_before to authenticated;
insert into public.user_consumable_balances values('00000000-0000-4000-8000-000000009201',34,now());
select public.record_google_play_test_access('00000000-0000-4000-8000-000000009201',true,'final-1@maplov.test');
insert into public.subscriptions(id,user_id,tier,provider,status,current_period_start,current_period_end,is_current,receipt_metadata,product_id)
values('00000000-0000-4000-8000-000000009212','00000000-0000-4000-8000-000000009201','platinum','google','active',now(),now()+interval '5 minutes',false,'{"environment":"sandbox"}','maplov_platinum');
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000009201'),64,'First verified subscription grants usable gifts atomically');
select is((select boosts_remaining from private.platinum_monthly_allocations where user_id='00000000-0000-4000-8000-000000009201'),4,'Four Boost credits, not four active Boosts');
select ok((select expires_at=ends_at and expires_at>now()+interval '20 days' from private.platinum_monthly_allocations where user_id='00000000-0000-4000-8000-000000009201'),'A monthly bucket is not clipped to the accelerated sandbox renewal');
select is((public.allocate_platinum_monthly_benefits()->>'granted')::integer,0,'Cron and repeated restoration do not duplicate the immediate grant');
set local role authenticated;
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000009201"}',true);
create temporary table activated as select public.activate_my_platinum_boost('00000000-0000-4000-8000-000000009221') id;
select is(public.activate_my_platinum_boost('00000000-0000-4000-8000-000000009221'),(select id from activated),'Repeated individual activation is idempotent');
reset role;
insert into public.profile_photos(id,user_id,storage_path,display_order,is_primary,moderation_status)
values('00000000-0000-4000-8000-000000009231','00000000-0000-4000-8000-000000009202','final/photo.jpg',0,true,'visible');
set local role authenticated;
select lives_ok($$select public.toggle_my_photo_super_like('00000000-0000-4000-8000-000000009231')$$,'Actual Super Like path consumes an included credit');
reset role;
select is((select super_likes_used from private.platinum_monthly_allocations where user_id='00000000-0000-4000-8000-000000009201'),1,'Consumption is recorded, not inferred from the current balance');
update private.google_play_test_access set valid_until=now()-interval '1 second' where user_id='00000000-0000-4000-8000-000000009201';
set local role authenticated;
select is((public.my_platinum_benefits()->>'super_likes')::integer,29,'The two-minute allocation attestation timeout does not erase existing gifts');
reset role;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
update public.subscriptions set current_period_end=now()+interval '10 minutes' where id='00000000-0000-4000-8000-000000009212';
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000009201'),63,'Renewal preserves 29 unused gifts and all 34 independent credits');
update public.subscriptions set current_period_end=now()-interval '1 second',status='expired' where id='00000000-0000-4000-8000-000000009212';
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000009201'),34,'During a real interruption only independent credits remain spendable');
select is((select super_likes_unavailable from private.platinum_monthly_allocations where user_id='00000000-0000-4000-8000-000000009201'),29,'Suspension retains the exact unused quantity');
select public.record_google_play_test_access('00000000-0000-4000-8000-000000009201',true,'final-1@maplov.test');
insert into public.subscriptions(id,user_id,tier,provider,status,current_period_start,current_period_end,is_current,receipt_metadata)
values('00000000-0000-4000-8000-000000009213','00000000-0000-4000-8000-000000009201','platinum','google','active',now(),now()+interval '5 minutes',false,'{"environment":"sandbox"}');
select is((select count(*)::integer from private.platinum_monthly_allocations where user_id='00000000-0000-4000-8000-000000009201'),1,'Prepaid reactivation in the same cycle cannot create a second lot');
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000009201'),63,'Reactivation restores unused gifts, never the consumed Super Like');
select is((select boosts_remaining from private.platinum_monthly_allocations where user_id='00000000-0000-4000-8000-000000009201'),3,'The already activated Boost is never restored');
select is((select extract(epoch from expires_at-starts_at)::integer from public.payment_entitlements where id=(select id from activated)),1800,'An included Boost lasts exactly 30 minutes');
update public.subscriptions set status='refunded' where id='00000000-0000-4000-8000-000000009213';
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000009201'),34,'Refund removes only available gifts, preserving independent credits');
update public.subscriptions set status='refunded' where id='00000000-0000-4000-8000-000000009213';
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000009201'),34,'Repeated revocation cannot subtract independent credits');
select is((select to_jsonb(s) from public.subscriptions s where id='00000000-0000-4000-8000-000000009211'),(select x from vip_before),'The complete independent VIP row remains unchanged');
select is((select member_threshold from private.founding_vip_promotion),1000,'The official VIP promotion threshold is untouched');
update private.platinum_benefit_policy set unused_policy='carry';
insert into public.subscriptions(user_id,tier,provider,status,current_period_start,current_period_end,is_current)
values('00000000-0000-4000-8000-000000009202','platinum','stripe','active',now()-interval '40 days',now()+interval '1 year',false);
select is((select count(*)::integer from private.platinum_monthly_allocations where user_id='00000000-0000-4000-8000-000000009202'),2,'Annual providers receive calendar-month allocations, including eligible delayed cycles');
update public.subscriptions set status='expired',current_period_end=now()-interval '1 second' where user_id='00000000-0000-4000-8000-000000009202' and tier='platinum';
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000009202'),60,'Carry policy retains earned unused benefits after expiration');
set local role authenticated;
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000009201"}',true);
select throws_ok($$select public.admin_billing_subscriptions()$$,'P0001','Administrator required','Ordinary users cannot search billing identities');
select throws_ok($$select public.admin_grant_billing_subscription('00000000-0000-4000-8000-000000009201','vip',now()+interval '1 day','legitimate reason')$$,'P0001','Administrator required','Ordinary users cannot create grants');
select ok(not has_function_privilege('authenticated','private.allocate_platinum_monthly_benefits_core(integer)','execute'),'Clients cannot bypass allocation eligibility');
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000009203"}',true);
select throws_ok($$select public.admin_grant_billing_subscription('00000000-0000-4000-8000-000000009201','vip',now()+interval '1 day','')$$,'P0001','A specific reason is required','Grant reasons are mandatory on the server');
select throws_ok($$select public.admin_grant_billing_subscription('00000000-0000-4000-8000-000000009201','free',null,'end exact grant','00000000-0000-4000-8000-000000009212')$$,'P0001','Only the specifically selected administrative grant may be ended','A store subscription cannot be ended by a manual grant action');
select lives_ok($$select public.admin_grant_billing_subscription('00000000-0000-4000-8000-000000009201','plus',now()+interval '2 hours','approved custom access')$$,'Custom administrative durations are supported');
select ok(exists(select 1 from public.admin_actions where action='billing_grant_created' and reason='approved custom access'),'Administrative changes have an audit record');
select is((select to_jsonb(s) from public.subscriptions s where id='00000000-0000-4000-8000-000000009211'),(select x from vip_before),'A new manual grant cannot replace the independent VIP');
select ok(exists(select 1 from jsonb_array_elements(public.admin_billing_subscriptions('final-1@')) x where x->>'id'='00000000-0000-4000-8000-000000009212' and x->>'status'='expired' and x->>'effective'='false'),'Expired stored records are presented separately from effective rights');
select ok(not exists(select 1 from jsonb_array_elements(public.admin_billing_transactions()) x where x?'purchase_token' or x?'metadata' or x?'token_hash'),'Administrative payment views never expose secrets');
select ok(not exists(select 1 from jsonb_array_elements(public.admin_billing_transactions()) x where x->>'environment'='sandbox' and (x->>'revenue_eligible')::boolean),'Sandbox cannot count as real revenue');
reset role;
select * from finish();
rollback;
