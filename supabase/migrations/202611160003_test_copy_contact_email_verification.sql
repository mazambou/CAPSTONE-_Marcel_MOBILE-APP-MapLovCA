-- Test copies using the owner's contact email still need their own email code.
begin;

create or replace function public.claim_shared_phone_contact_email_code(
  owner_user uuid, supplied_code text
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  previous private.shared_phone_contact_email_codes%rowtype;
  checked_at timestamptz := now();
  new_salt text := pg_catalog.gen_random_uuid()::text;
begin
  if auth.role() <> 'service_role'
     or owner_user is null
     or supplied_code !~ '^[0-9]{8}$'
     or not exists (
       select 1 from auth.users as account
       where account.id = owner_user
         and (
           (account.email like 'shared-%@accounts.maplov.ca'
            and account.raw_app_meta_data ->> 'maplov_shared_test_phone_verified' = 'true')
           or
           (account.email like 'test-%@accounts.maplov.ca'
            and account.raw_app_meta_data ->> 'maplov_test_duplicate' = 'true'
            and account.raw_app_meta_data ->> 'maplov_test_phone_verified' = 'true')
         )
         and account.raw_app_meta_data ->> 'maplov_contact_email_verified' <> 'true'
         and account.raw_app_meta_data ->> 'maplov_contact_email' ~
             '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$'
     ) then
    return false;
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtext(owner_user::text || ':contact_email')
  );
  select * into previous
  from private.shared_phone_contact_email_codes
  where user_id = owner_user
  for update;
  if found then
    if previous.sent_at > checked_at - interval '1 minute'
       or (
         previous.window_started_at > checked_at - interval '24 hours'
         and previous.sends >= 5
       ) then
      return false;
    end if;
  end if;

  insert into private.shared_phone_contact_email_codes (
    user_id, salt, code_hash, expires_at, sent_at,
    window_started_at, sends, attempts
  ) values (
    owner_user,
    new_salt,
    pg_catalog.encode(
      pg_catalog.sha256(pg_catalog.convert_to(new_salt || supplied_code, 'UTF8')),
      'hex'
    ),
    checked_at + interval '1 hour',
    checked_at,
    case when found and previous.window_started_at >
        checked_at - interval '24 hours'
      then previous.window_started_at else checked_at end,
    case when found and previous.window_started_at >
        checked_at - interval '24 hours'
      then previous.sends + 1 else 1 end,
    0
  )
  on conflict (user_id) do update set
    salt = excluded.salt,
    code_hash = excluded.code_hash,
    expires_at = excluded.expires_at,
    sent_at = excluded.sent_at,
    window_started_at = excluded.window_started_at,
    sends = excluded.sends,
    attempts = 0;
  return true;
end;
$$;
revoke execute on function public.claim_shared_phone_contact_email_code(uuid, text)
  from public, anon, authenticated;
grant execute on function public.claim_shared_phone_contact_email_code(uuid, text)
  to service_role;

commit;
