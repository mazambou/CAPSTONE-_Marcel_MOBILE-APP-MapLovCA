-- Synthetic local receipts only. Every fixture is rolled back.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();
select set_config('request.jwt.claims','{"role":"service_role"}',true);
insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
select '00000000-0000-0000-0000-000000000000',('00000000-0000-4000-8000-00000000670'||n)::uuid,
  'authenticated','authenticated','billing-display-'||n||'@maplov.test','',now(),'{}',
  '{"first_name":"Display fixture","date_of_birth":"1990-01-01"}',now(),now() from generate_series(1,2)n;
update public.profiles set role='admin' where id='00000000-0000-4000-8000-000000006702';
insert into public.subscriptions(id,user_id,tier,provider,status,current_period_start,current_period_end,is_current,receipt_metadata,auto_renew_enabled)
values('00000000-0000-4000-8000-000000006711','00000000-0000-4000-8000-000000006701','vip','manual','active',now(),now()+interval '3 months',true,'{"purpose":"founding_vip_first_1000"}',true),
 ('00000000-0000-4000-8000-000000006712','00000000-0000-4000-8000-000000006702','vip','manual','active',now(),now()+interval '3 months',true,'{"purpose":"temporary_feature_test"}',true);
insert into public.user_consumable_balances(user_id,super_likes_balance) values('00000000-0000-4000-8000-000000006701',4)
on conflict(user_id) do update set super_likes_balance=4;
create function pg_temp.display_snapshot() returns jsonb language sql as $$
 select jsonb_build_object('token','display-token','productId','super_likes_30','kind','one_time','purchaseOptionId','super-likes-30',
   'status','active','environment','sandbox','periodStart',now(),'verifiedAt',now(),'orderId','GPA.display.mock',
   'obfuscatedAccountId',encode(extensions.digest('00000000-0000-4000-8000-000000006701','sha256'),'hex'),
   'quantity',1,'refundedQuantity',0,'needsFinalization','none');
$$;
select public.apply_google_play_purchase(pg_temp.display_snapshot(),'00000000-0000-4000-8000-000000006701',true,false,'billing-display-1@maplov.test');
create temporary table original_subscription as select * from public.subscriptions where id='00000000-0000-4000-8000-000000006711';
create function pg_temp.display_details() returns jsonb language sql as $$
 select jsonb_build_object('product_id','super_likes_30','order_id','GPA.display.mock','quantity',1,
   'acknowledgement_state','ACKNOWLEDGEMENT_STATE_ACKNOWLEDGED','consumption_state','CONSUMPTION_STATE_CONSUMED',
   'provider_verified_at',now(),'financial_state','verified','financial_http_status',200,'financial_verified_at',now(),
   'order_state','PROCESSED','verified_total',jsonb_build_object('currencyCode','CAD','units','9','nanos',990000000));
$$;
select lives_ok($$select public.record_google_play_purchase_details(encode(extensions.digest('display-token','sha256'),'hex'),pg_temp.display_details())$$,
  'Service role may store provider-only display evidence');
select public.record_google_play_purchase_details(encode(extensions.digest('display-token','sha256'),'hex'),pg_temp.display_details());
select is((select count(*)::integer from private.google_play_purchase_details where order_id='GPA.display.mock'),1,
  'Repeated history enrichment is idempotent');
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000006701'),34,
  'Display enrichment never grants duplicate Super Likes');
select ok((select to_jsonb(s)=to_jsonb(o) from public.subscriptions s join original_subscription o using(id)),
  'The full promotional subscription, dates, metadata and renewal flag remain unchanged');
select ok((select amount_minor is null from public.payment_transactions where provider_transaction_id='GPA.display.mock'),
  'Test amounts are not written into the legacy revenue amount column');
select throws_ok($$select public.record_google_play_purchase_details(encode(extensions.digest('display-token','sha256'),'hex'),pg_temp.display_details()||'{"order_id":"wrong"}')$$,
 'P0001','Purchase display evidence does not match the verified receipt','Mismatched provider evidence is rejected');
select throws_ok($$select public.record_google_play_purchase_details(encode(extensions.digest('display-token','sha256'),'hex'),pg_temp.display_details()||'{"verified_total":{"units":"9","nanos":0}}')$$,
 'P0001','Invalid provider money evidence','A missing currency cannot be recorded as verified money');
select throws_ok($$select public.record_google_play_purchase_details(encode(extensions.digest('display-token','sha256'),'hex'),pg_temp.display_details()||'{"financial_state":"unavailable"}')$$,
 'P0001','Unverified money must not be recorded','Unavailable financial data cannot carry an invented amount');
select public.record_google_play_purchase_details(encode(extensions.digest('display-token','sha256'),'hex'),
 '{"product_id":"super_likes_30","order_id":"GPA.display.mock","quantity":1,"financial_state":"unavailable","financial_http_status":403,
 "acknowledgement_state":"ACKNOWLEDGEMENT_STATE_PENDING","consumption_state":"CONSUMPTION_STATE_YET_TO_BE_CONSUMED"}');
select is((select consumption_state from private.google_play_purchase_details where order_id='GPA.display.mock'),'CONSUMPTION_STATE_CONSUMED',
  'A stale display read cannot undo verified consumption');
select is((select verified_total->>'currencyCode' from private.google_play_purchase_details where order_id='GPA.display.mock'),'CAD',
  'An unavailable financial retry preserves previously verified evidence');
set local role authenticated;
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000006701"}',true);
select throws_ok($$select public.admin_billing_transactions()$$,'P0001','Administrator required','Ordinary users cannot read administrative transactions');
select ok(not has_function_privilege('authenticated','public.record_google_play_purchase_details(text,jsonb)','EXECUTE'),
  'Frontend users cannot supply their own provider evidence');
select ok(not has_table_privilege('authenticated','private.google_play_purchase_details','SELECT'),
  'Private provider data stays inaccessible to frontend roles');
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000006702"}',true);
create temporary table admin_display as select x from jsonb_array_elements(public.admin_billing_transactions()) x;
select is((select x->'verified_total'->>'units' from admin_display where x->>'order_id'='GPA.display.mock'),'9',
  'Administrator sees the verified provider amount');
select is((select (x->>'revenue_eligible')::boolean from admin_display where x->>'order_id'='GPA.display.mock'),false,
  'Sandbox purchases are excluded from real revenue');
select is((select x->>'origin' from admin_display where x->>'id'='00000000-0000-4000-8000-000000006711'),'welcome_offer',
  'A verified promotional origin is labelled as a welcome offer');
select is((select x->>'origin' from admin_display where x->>'id'='00000000-0000-4000-8000-000000006712'),'administrative',
  'A temporary manual grant is not mislabelled as the welcome promotion');
select ok(not exists(select 1 from admin_display where x->>'kind'='membership_grant' and (x->>'revenue_eligible')::boolean),
  'Promotions and administrative grants never contribute to revenue');
select ok(not exists(select 1 from admin_display where x ? 'purchase_token' or x ? 'token_hash' or x ? 'metadata'),
  'The administrative response excludes receipt tokens and raw metadata');
reset role;
select * from finish();
rollback;
