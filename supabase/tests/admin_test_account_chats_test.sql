begin;
create extension if not exists pgtap with schema extensions;
select plan(6);

select ok(not has_function_privilege('anon',
  'public.admin_test_account_chats(uuid,integer)', 'execute'),
  'Anonymous callers cannot read test chats');

insert into private.permanent_admin_emails(email)
values ('test-chat-reader@maplov.test');
insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password,
  email_confirmed_at, raw_app_meta_data, raw_user_meta_data, created_at, updated_at
) values (
  '00000000-0000-0000-0000-000000000000',
  '00000000-0000-4000-8000-000000002401',
  'authenticated', 'authenticated', 'test-chat-reader@maplov.test', '',
  now(), '{}', '{"first_name":"Chat Admin","date_of_birth":"1990-01-01"}', now(), now()
), (
  '00000000-0000-0000-0000-000000000000',
  '00000000-0000-4000-8000-000000002402',
  'authenticated', 'authenticated', 'test-chat-member@maplov.test', '',
  now(), '{}', '{"first_name":"Chat Member","date_of_birth":"1990-01-01"}', now(), now()
);

set local role authenticated;
select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000002402","role":"authenticated"}', true);
select throws_ok('select public.admin_test_account_chats()',
  '42501', 'Administrator required', 'Ordinary members cannot read test chats');

reset role;
update public.profiles set role = 'moderator'
where id = '00000000-0000-4000-8000-000000002402';
set local role authenticated;
select throws_ok('select public.admin_test_account_chats()',
  '42501', 'Administrator required', 'Moderators cannot read test chats');

select set_config('request.jwt.claims',
  '{"sub":"00000000-0000-4000-8000-000000002401","role":"authenticated"}', true);
select lives_ok('select public.admin_test_account_chats()',
  'An active administrator can list the designated account chats');
select throws_ok(
  $$select public.admin_test_account_chats('00000000-0000-4000-8000-000000002499')$$,
  '42501', 'Test account conversation required',
  'An administrator cannot request an unrelated conversation');
select throws_ok('select public.admin_test_account_chats(null, -1)',
  'P0001', 'Invalid offset', 'Invalid pagination is rejected');

select * from finish();
rollback;
