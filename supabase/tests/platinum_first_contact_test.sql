begin;
create extension if not exists pgtap with schema extensions;
select no_plan();

select set_config('request.jwt.claims', '{"role":"service_role"}', true);
insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,
                       raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
select '00000000-0000-0000-0000-000000000000',
       ('00000000-0000-4000-8000-00000000510' || n)::uuid,
       'authenticated','authenticated','platinum-contact-' || n || '@maplov.test','',now(),
       '{}',jsonb_build_object('first_name', 'Contact ' || n,'date_of_birth','1990-01-01'),now(),now()
from generate_series(1,4) n;
insert into public.subscriptions(user_id,tier,provider,status,current_period_end,is_current)
values('00000000-0000-4000-8000-000000005101','platinum','manual','active',now()+interval '1 month',true);
create temp table platinum_test_ids(label text primary key, id uuid);
grant all on platinum_test_ids to authenticated;

select is(private.current_subscription_tier('00000000-0000-4000-8000-000000005101')::text,
          'platinum', 'Founding VIP never downgrades Platinum');
select ok(not has_table_privilege('authenticated','private.platinum_first_contacts','SELECT'),
          'The private tracking table is not accessible through client roles');
select ok(not has_function_privilege('anon','public.claim_my_platinum_contact_popup()','EXECUTE'),
          'Anonymous callers cannot claim a popup');

set local role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000005101","role":"authenticated"}',true);
select is(public.my_subscription_entitlement()->>'effective_tier','platinum','Client entitlement preserves Platinum');
insert into platinum_test_ids values('conversation', public.start_direct_conversation('00000000-0000-4000-8000-000000005102'));
select is((select count(*) from public.conversation_members where conversation_id=(select id from platinum_test_ids where label='conversation')),
          2::bigint,'First contact opens a conversation without acceptance or match');
insert into public.messages(conversation_id,sender_id,body)
values((select id from platinum_test_ids where label='conversation'),auth.uid(),'Bonjour Rosa');
insert into platinum_test_ids select 'contact',id from public.my_platinum_contact((select id from platinum_test_ids where label='conversation'));
insert into platinum_test_ids select 'message',message_id from public.my_platinum_contact((select id from platinum_test_ids where label='conversation'));
select is((select status from public.my_platinum_contact((select id from platinum_test_ids where label='conversation'))),
          'sent','Sending is not reading or rejection');
select throws_ok($$select public.ignore_my_platinum_contact((select id from platinum_test_ids where label='contact'))$$,
                 'P0001','Contact unavailable','The sender cannot ignore their own first contact');
select lives_ok($$select public.read_my_platinum_contact((select id from platinum_test_ids where label='contact'),
                 (select id from platinum_test_ids where label='message'))$$,'Forged sender read call cannot change the state');
select is((select status from public.my_platinum_contact((select id from platinum_test_ids where label='conversation'))),
          'sent','Sender cannot forge recipient consultation');

select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000005103","role":"authenticated"}',true);
select is((select count(*) from public.my_platinum_contact((select id from platinum_test_ids where label='conversation'))),
          0::bigint,'Unrelated members cannot read contact results');
select throws_ok($$select public.ignore_my_platinum_contact((select id from platinum_test_ids where label='contact'))$$,
                 'P0001','Contact unavailable','Unrelated members cannot reject another contact');
select is((select count(*) from public.claim_my_platinum_contact_popup()),0::bigint,'Other accounts receive no popup');

select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000005102","role":"authenticated"}',true);
select is((select count(*) from public.claim_my_platinum_contact_popup()),1::bigint,'Recipient receives one priority popup');
select is((select count(*) from public.claim_my_platinum_contact_popup()),0::bigint,'Popup claim is not repeatable');
select is((select status from public.my_platinum_contact((select id from platinum_test_ids where label='conversation'))),
          'sent','A popup is not a read receipt');
select public.read_my_platinum_contact((select id from platinum_test_ids where label='contact'),gen_random_uuid());
select is((select status from public.my_platinum_contact((select id from platinum_test_ids where label='conversation'))),
          'sent','A wrong displayed message cannot mark the first contact read');
select public.read_my_platinum_contact((select id from platinum_test_ids where label='contact'),
                                      (select id from platinum_test_ids where label='message'));
select is((select status from public.my_platinum_contact((select id from platinum_test_ids where label='conversation'))),
          'read','Consulting the actual first message records a read receipt');

reset role;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
update public.profiles set status='suspended' where id='00000000-0000-4000-8000-000000005101';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000005102","role":"authenticated"}',true);
select is((select status from public.my_platinum_contact((select id from platinum_test_ids where label='conversation'))),
          'unavailable','An inactive sender is exposed as generically unavailable');
select is((select can_ignore from public.my_platinum_contact((select id from platinum_test_ids where label='conversation'))),
          false,'Unavailable contacts do not offer Ignore');
select throws_ok($$select public.ignore_my_platinum_contact((select id from platinum_test_ids where label='contact'))$$,
                 'P0001','Contact unavailable','Unavailable contacts cannot be ignored through a forged action');
reset role;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
update public.profiles set status='active' where id='00000000-0000-4000-8000-000000005101';
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000005102","role":"authenticated"}',true);

-- Filing a report is confidential: neither the projection nor notifications
-- expose that action to the sender. Existing moderator warnings are separate.
select public.submit_conversation_report('user','00000000-0000-4000-8000-000000005101','Spam',null,
                                        (select id from platinum_test_ids where label='conversation'));
select is((select status from public.my_platinum_contact((select id from platinum_test_ids where label='conversation'))),
          'read','A report does not change the public contact status');
select lives_ok($$select public.ignore_my_platinum_contact((select id from platinum_test_ids where label='contact'))$$,
               'An explicit Ignore action succeeds');
select lives_ok($$select public.ignore_my_platinum_contact((select id from platinum_test_ids where label='contact'))$$,
               'Repeated Ignore is idempotent');

select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000005101","role":"authenticated"}',true);
select is((select status from public.my_platinum_contact((select id from platinum_test_ids where label='conversation'))),
          'ignored','Platinum sender sees Contact ignored');
select is((select count(*) from public.notifications where user_id=auth.uid() and data->>'event'='platinum_contact_ignored'),
          1::bigint,'The sender receives exactly one ignored notification');
select is((select count(*) from public.reports where reporter_id='00000000-0000-4000-8000-000000005102'),
          0::bigint,'The sender cannot read the recipient report');
select is((select count(*) from public.notifications where user_id=auth.uid() and entity_type='report'),
          0::bigint,'Filing a report does not notify the sender');

select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000005102","role":"authenticated"}',true);
insert into public.blocks(blocker_id,blocked_id) values(auth.uid(),'00000000-0000-4000-8000-000000005101');
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000005101","role":"authenticated"}',true);
select is((select status from public.my_platinum_contact((select id from platinum_test_ids where label='conversation'))),
          'unavailable','A block exposes only Contact now unavailable');
select throws_ok($$insert into public.messages(conversation_id,sender_id,body)
  values((select id from platinum_test_ids where label='conversation'),auth.uid(),'Blocked retry')$$,
  'P0001','CHAT_BLOCKED','Platinum cannot bypass an existing block');

-- Ordinary conversations keep their existing behavior.
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000005103","role":"authenticated"}',true);
insert into platinum_test_ids values('ordinary',public.start_direct_conversation('00000000-0000-4000-8000-000000005104'));
insert into public.messages(conversation_id,sender_id,body)
values((select id from platinum_test_ids where label='ordinary'),auth.uid(),'Ordinary conversation');
select is((select count(*) from public.my_platinum_contact((select id from platinum_test_ids where label='ordinary'))),
          0::bigint,'Free and VIP conversations have no Platinum first-contact state');

-- A reply uses the established message notification and suppresses Ignore.
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000005101","role":"authenticated"}',true);
insert into platinum_test_ids values('reply_chat',public.start_direct_conversation('00000000-0000-4000-8000-000000005104'));
insert into public.messages(conversation_id,sender_id,body)
values((select id from platinum_test_ids where label='reply_chat'),auth.uid(),'Hello');
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000005104","role":"authenticated"}',true);
insert into public.messages(conversation_id,sender_id,body)
values((select id from platinum_test_ids where label='reply_chat'),auth.uid(),'Reply');
select is((select status from public.my_platinum_contact((select id from platinum_test_ids where label='reply_chat'))),
          'replied','Recipient response records a reply');
select is((select can_ignore from public.my_platinum_contact((select id from platinum_test_ids where label='reply_chat'))),
          false,'An answered contact cannot be ignored as a first contact');
select is((select count(*) from public.claim_my_platinum_contact_popup()),0::bigint,'Answered contacts do not interrupt with a popup');

reset role;
select is((select count(*) from public.notifications where user_id='00000000-0000-4000-8000-000000005101'
           and entity_id=(select id from platinum_test_ids where label='reply_chat') and kind='message'),
          1::bigint,'Replies continue to create the ordinary new-message notification');
-- Retain the pair record even after deletion, preventing popup replay.
delete from public.conversations where id=(select id from platinum_test_ids where label='reply_chat');
set local role authenticated;
select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-000000005101","role":"authenticated"}',true);
insert into platinum_test_ids values('recreated',public.start_direct_conversation('00000000-0000-4000-8000-000000005104'));
insert into public.messages(conversation_id,sender_id,body)
values((select id from platinum_test_ids where label='recreated'),auth.uid(),'No repeat popup');
select is((select count(*) from public.my_platinum_contact((select id from platinum_test_ids where label='recreated'))),
          0::bigint,'Deleting and recreating a conversation cannot create another first contact');

reset role;
select * from finish();
rollback;
