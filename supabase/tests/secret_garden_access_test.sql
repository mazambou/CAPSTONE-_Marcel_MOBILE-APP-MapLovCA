-- Local fixtures only. Counts are visible before consent; private photos are not.
begin;
create extension if not exists pgtap with schema extensions;
select no_plan();
select set_config('request.jwt.claims','{"role":"service_role"}',true);
insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
select '00000000-0000-0000-0000-000000000000',
  ('00000000-0000-4000-8000-00000000910'||n)::uuid,'authenticated','authenticated',
  'garden-count-'||n||'@maplov.test','',now(),'{}',
  '{"first_name":"Garden fixture","date_of_birth":"1990-01-01"}',now(),now()
from generate_series(1,2) n;
insert into public.subscriptions(user_id,tier,provider,status,current_period_start,current_period_end,is_current)
select ('00000000-0000-4000-8000-00000000910'||n)::uuid,'plus','manual','active',now(),now()+interval '1 month',true
from generate_series(1,2) n;
insert into public.garden_albums(id,owner_id,title) values
('00000000-0000-4000-8000-000000009201','00000000-0000-4000-8000-000000009101','Two photos'),
('00000000-0000-4000-8000-000000009202','00000000-0000-4000-8000-000000009101','One photo');
insert into public.garden_photos(album_id,owner_id,storage_path,display_order) values
('00000000-0000-4000-8000-000000009201','00000000-0000-4000-8000-000000009101','garden-fixture/1.jpg',0),
('00000000-0000-4000-8000-000000009201','00000000-0000-4000-8000-000000009101','garden-fixture/2.jpg',1),
('00000000-0000-4000-8000-000000009202','00000000-0000-4000-8000-000000009101','garden-fixture/3.jpg',0);
set local role authenticated;
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000009102"}',true);
select is((select sum(photo_count)::integer from public.garden_album_summaries('00000000-0000-4000-8000-000000009101')),3,
  'A visitor can see the total of all private album photos before requesting access');
select is((select photo_count::integer from public.garden_album_summaries('00000000-0000-4000-8000-000000009101') where id='00000000-0000-4000-8000-000000009201'),2,
  'A locked album exposes its photo count');
select is((select count(*)::integer from public.garden_photos where owner_id='00000000-0000-4000-8000-000000009101'),0,
  'Photo paths remain hidden before authorization');
select lives_ok($$insert into public.garden_access_requests(id,album_id,requester_id,requested_duration_seconds)
  values('00000000-0000-4000-8000-000000009301','00000000-0000-4000-8000-000000009201',auth.uid(),3600)$$,
  'A visitor can request one hour without prior access to the locked album');
update public.garden_access_requests set status='approved',granted_duration_seconds=300
  where id='00000000-0000-4000-8000-000000009301';
select is((select status from public.garden_access_requests where id='00000000-0000-4000-8000-000000009301'),'pending',
  'The requester cannot approve their own access');
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000009101"}',true);
update public.garden_access_requests set status='approved',granted_duration_seconds=300
  where id='00000000-0000-4000-8000-000000009301';
select is((select requested_duration_seconds from public.garden_access_requests where id='00000000-0000-4000-8000-000000009301'),3600,
  'The original requested duration remains one hour');
select is((select granted_duration_seconds from public.garden_access_requests where id='00000000-0000-4000-8000-000000009301'),300,
  'The album owner can grant only five minutes');
select is((select extract(epoch from expires_at-responded_at)::integer from public.garden_access_requests where id='00000000-0000-4000-8000-000000009301'),300,
  'Server expiration uses the granted five minutes rather than the requested hour');
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000009102"}',true);
select is((select count(*)::integer from public.garden_photos where owner_id='00000000-0000-4000-8000-000000009101'),2,
  'Consent grants access only to the requested album');
select ok(not has_function_privilege('anon','private.can_request_garden_album(uuid)','EXECUTE'),
  'Anonymous callers cannot use the request eligibility helper');
reset role;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
-- Expiration and blocks must keep protecting photo contents and future requests.
update public.garden_access_requests set expires_at=now()-interval '1 second',responded_at=now()-interval '301 seconds'
  where id='00000000-0000-4000-8000-000000009301';
set local role authenticated;
select set_config('request.jwt.claims','{"role":"authenticated","sub":"00000000-0000-4000-8000-000000009102"}',true);
select is((select count(*)::integer from public.garden_photos where owner_id='00000000-0000-4000-8000-000000009101'),0,
  'Private photos become inaccessible after the granted duration expires');
insert into public.blocks(blocker_id,blocked_id) values(auth.uid(),'00000000-0000-4000-8000-000000009101');
select is((select count(*)::integer from public.garden_album_summaries('00000000-0000-4000-8000-000000009101')),0,
  'Blocking also hides the album counts');
select throws_ok($$insert into public.garden_access_requests(album_id,requester_id,requested_duration_seconds)
  values('00000000-0000-4000-8000-000000009202',auth.uid(),3600)$$,'42501',null,
  'A blocked visitor cannot request another album');
select * from finish();
rollback;
