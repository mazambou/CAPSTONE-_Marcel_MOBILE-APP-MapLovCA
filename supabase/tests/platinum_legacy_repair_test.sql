-- Dedicated LOCAL pre-20261208 database only. Fixture creation precedes the migration.
begin;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
select '00000000-0000-0000-0000-000000000000',('00000000-0000-4000-8000-00000000930'||n)::uuid,
'authenticated','authenticated','legacy-'||n||'@maplov.test','',now(),'{}','{"first_name":"Legacy fixture","date_of_birth":"1990-01-01"}',now(),now() from generate_series(1,3)n;
insert into public.user_consumable_balances(user_id,super_likes_balance)
select ('00000000-0000-4000-8000-00000000930'||n)::uuid,34 from generate_series(1,3)n;
insert into public.subscriptions(id,user_id,tier,provider,status,current_period_start,current_period_end,is_current,receipt_metadata)
select ('00000000-0000-4000-8000-00000000931'||n)::uuid,('00000000-0000-4000-8000-00000000930'||n)::uuid,
'platinum','google','active',now()-interval '10 minutes',now()+interval '10 minutes',false,'{"environment":"production"}' from generate_series(1,3)n;
insert into private.platinum_monthly_allocations(id,user_id,subscription_id,anchor_at,cycle,starts_at,ends_at,expires_at,unused_policy,boosts_remaining,super_likes_remaining,created_at)
select ('00000000-0000-4000-8000-00000000932'||n)::uuid,('00000000-0000-4000-8000-00000000930'||n)::uuid,
('00000000-0000-4000-8000-00000000931'||n)::uuid,now()-interval '10 minutes',0,now()-interval '10 minutes',now()+interval '1 month',now()-interval '5 minutes','expire',0,0,now()-interval '9 minutes' from generate_series(1,3)n;
insert into private.platinum_monthly_allocations(user_id,subscription_id,anchor_at,cycle,starts_at,ends_at,expires_at,unused_policy,boosts_remaining,super_likes_remaining)
values('00000000-0000-4000-8000-000000009303','00000000-0000-4000-8000-000000009313',now()-interval '8 minutes',0,now()-interval '8 minutes',now()+interval '1 month',now()-interval '3 minutes','expire',0,0);
insert into public.profile_photos(id,user_id,storage_path,display_order,is_primary,moderation_status)
values('00000000-0000-4000-8000-000000009331','00000000-0000-4000-8000-000000009301','legacy/photo.jpg',0,true,'visible');
insert into public.super_like_consumptions(user_id,photo_id,balance_after,consumed_at)
values('00000000-0000-4000-8000-000000009302','00000000-0000-4000-8000-000000009331',63,now()-interval '7 minutes');
insert into public.payment_entitlements(id,user_id,platinum_allocation_id,entitlement_kind,product_id,starts_at,expires_at)
values('00000000-0000-4000-8000-000000009341','00000000-0000-4000-8000-000000009302','00000000-0000-4000-8000-000000009322','boost','platinum_monthly_boost_30min',now()-interval '7 minutes',now()+interval '23 minutes');
insert into private.platinum_boost_activations values('00000000-0000-4000-8000-000000009302','00000000-0000-4000-8000-000000009351','00000000-0000-4000-8000-000000009341');
commit;
\ir ../migrations/202612080001_platinum_cycle_repair.sql
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000009301'),64,'Migration repairs the proved unused legacy allocation on an eligible account');
select is((select boosts_remaining from private.platinum_monthly_allocations where user_id='00000000-0000-4000-8000-000000009301'),4,'All four proved unused Boosts recover');
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000009302'),63,'A consumed legacy Super Like is never restored');
select is((select boosts_remaining from private.platinum_monthly_allocations where user_id='00000000-0000-4000-8000-000000009302'),3,'An activated legacy Boost is never restored');
select is((select super_likes_used from private.platinum_monthly_allocations where user_id='00000000-0000-4000-8000-000000009302'),1,'Legacy spending is retained separately');
select is((select super_likes_balance::integer from public.user_consumable_balances where user_id='00000000-0000-4000-8000-000000009303'),34,'Ambiguous multi-lot history cannot create unproved credits');
select ok((select bool_and(recovery_review) from private.platinum_monthly_allocations where user_id='00000000-0000-4000-8000-000000009303'),'Ambiguous recoveries are explicitly flagged for administrative review');
select * from finish();
rollback;
