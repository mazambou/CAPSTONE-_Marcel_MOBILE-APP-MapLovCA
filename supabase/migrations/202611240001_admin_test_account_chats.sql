-- Read-only inspection of the one explicitly designated test account.
-- Existing participant RLS and chat behavior remain unchanged.
begin;

create function public.admin_test_account_chats(
  conversation_id_value uuid default null,
  offset_value integer default 0
) returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  test_user constant uuid := '4b24a37a-2fb0-44aa-a8e8-1a07eb176139';
  result jsonb;
begin
  if not private.is_full_admin(auth.uid()) then
    raise exception 'Administrator required' using errcode = '42501';
  end if;
  if offset_value is null or offset_value < 0 then
    raise exception 'Invalid offset';
  end if;

  if conversation_id_value is null then
    select coalesce(jsonb_agg(to_jsonb(page)), '[]'::jsonb) into result
    from (
      select c.id, partner.first_name as partner_name,
             (select max(m.created_at) from public.messages m
              where m.conversation_id = c.id) as last_message_at
      from public.conversations c
      join public.conversation_members mine
        on mine.conversation_id = c.id and mine.user_id = test_user
      join public.conversation_members other
        on other.conversation_id = c.id and other.user_id <> test_user
      join public.profiles partner on partner.id = other.user_id
      where not c.is_group
      order by last_message_at desc nulls last, c.id
      limit 100 offset offset_value
    ) page;
  else
    if not exists (
      select 1 from public.conversations c
      join public.conversation_members cm on cm.conversation_id = c.id
      where c.id = conversation_id_value and not c.is_group
        and cm.user_id = test_user
    ) then
      raise exception 'Test account conversation required' using errcode = '42501';
    end if;
    select coalesce(jsonb_agg(to_jsonb(page)), '[]'::jsonb) into result
    from (
      select m.id, m.sender_id, p.first_name as sender_name,
             m.kind, case when m.deleted_at is null then m.body end as body,
             m.created_at, m.deleted_at
      from public.messages m
      join public.profiles p on p.id = m.sender_id
      where m.conversation_id = conversation_id_value
      order by m.created_at, m.id
      limit 100 offset offset_value
    ) page;
  end if;
  return result;
end;
$$;

revoke all on function public.admin_test_account_chats(uuid, integer)
  from public, anon;
grant execute on function public.admin_test_account_chats(uuid, integer)
  to authenticated;
commit;
