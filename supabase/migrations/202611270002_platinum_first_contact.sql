begin;

-- Extend only these explicit allowlists; retain the established admin and
-- promotion procedures (including their audit trail and grant lifetimes).
do $$
declare function_name text; definition text;
begin
  foreach function_name in array array[
    'public.my_subscription_entitlement()',
    'public.admin_set_manual_subscription(uuid,text,boolean,text)'
  ] loop
    definition := pg_get_functiondef(function_name::regprocedure);
    definition := replace(definition, '(''elite'', ''vip'')', '(''elite'', ''vip'', ''platinum'')');
    definition := replace(definition, '(''free'', ''plus'', ''elite'', ''vip'')', '(''free'', ''plus'', ''elite'', ''vip'', ''platinum'')');
    execute definition;
  end loop;
end;
$$;

-- Founding VIP must never downgrade a genuine Platinum subscription.
create or replace function private.current_subscription_tier(check_user uuid default auth.uid())
returns public.subscription_tier
language plpgsql stable security definer set search_path = ''
as $$
declare base_tier public.subscription_tier;
begin
  base_tier := private.actual_subscription_tier(check_user);
  if base_tier not in ('elite', 'vip', 'platinum') and exists (
    select 1 from private.founding_vip_promotion where singleton and ended_at is null
  ) then return 'vip'::public.subscription_tier; end if;
  return base_tier;
end;
$$;

-- Kept outside the Data API and Realtime publication. Only scoped RPCs expose
-- the participant's public result; no report data is stored here.
create table private.platinum_first_contacts (
  id uuid primary key default gen_random_uuid(),
  sender_id uuid not null references public.profiles(id) on delete cascade,
  recipient_id uuid not null references public.profiles(id) on delete cascade,
  conversation_id uuid references public.conversations(id) on delete set null,
  message_id uuid references public.messages(id) on delete set null,
  sent_at timestamptz not null default clock_timestamp(),
  read_at timestamptz,
  replied_at timestamptz,
  ignored_at timestamptz,
  popup_shown_at timestamptz,
  unique(sender_id, recipient_id),
  check (sender_id <> recipient_id)
);
alter table private.platinum_first_contacts enable row level security;
revoke all on private.platinum_first_contacts from public, anon, authenticated;
create index platinum_first_contacts_pending_idx
  on private.platinum_first_contacts(recipient_id, sent_at)
  where popup_shown_at is null;

create or replace function private.track_platinum_first_contact()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare other_user uuid;
begin
  if new.kind::text = 'system' then return new; end if;
  if not exists(select 1 from public.conversations where id = new.conversation_id and not is_group)
     or (select count(*) from public.conversation_members
         where conversation_id = new.conversation_id and left_at is null) <> 2 then
    return new;
  end if;
  select user_id into other_user from public.conversation_members
    where conversation_id = new.conversation_id and user_id <> new.sender_id and left_at is null;
  perform private.lock_conversation_pair(new.sender_id, other_user);
  if private.is_blocked_between(new.sender_id, other_user) then
    raise exception 'CHAT_BLOCKED';
  end if;

  update private.platinum_first_contacts
  set replied_at = coalesce(replied_at, clock_timestamp()),
      read_at = coalesce(read_at, clock_timestamp())
  where conversation_id = new.conversation_id and recipient_id = new.sender_id;

  if private.current_subscription_tier(new.sender_id)::text <> 'platinum' then return new; end if;
  -- A pre-existing exchange is not a new first contact. Check both directions
  -- across all retained direct conversations, not just this conversation ID.
  if exists (
    select 1 from public.messages m
    join public.conversations c on c.id = m.conversation_id and not c.is_group
    where m.id <> new.id and m.kind::text <> 'system'
      and m.sender_id in (new.sender_id, other_user)
      and exists(select 1 from public.conversation_members cm
                 where cm.conversation_id = m.conversation_id and cm.user_id = new.sender_id)
      and exists(select 1 from public.conversation_members cm
                 where cm.conversation_id = m.conversation_id and cm.user_id = other_user)
  ) then return new; end if;

  insert into private.platinum_first_contacts(sender_id, recipient_id, conversation_id, message_id)
  values(new.sender_id, other_user, new.conversation_id, new.id)
  on conflict(sender_id, recipient_id) do nothing;
  return new;
end;
$$;
create trigger messages_track_platinum_first_contact
after insert on public.messages for each row
execute function private.track_platinum_first_contact();

create or replace function public.my_platinum_contact(target_conversation uuid)
returns table(id uuid, conversation_id uuid, message_id uuid, sender_id uuid, recipient_id uuid,
              status text, is_sender boolean, can_ignore boolean)
language sql stable security definer set search_path = ''
as $$
  select fc.id, fc.conversation_id, fc.message_id, fc.sender_id, fc.recipient_id,
    case
      when private.is_blocked_between(fc.sender_id, fc.recipient_id)
        or not exists(select 1 from public.profiles where id = fc.sender_id and status = 'active')
        or not exists(select 1 from public.profiles where id = fc.recipient_id and status = 'active')
        then 'unavailable'
      when fc.ignored_at is not null then 'ignored'
      when fc.replied_at is not null then 'replied'
      when fc.read_at is not null then 'read'
      else 'sent'
    end,
    auth.uid() = fc.sender_id,
    auth.uid() = fc.recipient_id and fc.ignored_at is null and fc.replied_at is null
      and not private.is_blocked_between(fc.sender_id, fc.recipient_id)
      and exists(select 1 from public.profiles where id = fc.sender_id and status = 'active')
      and exists(select 1 from public.profiles where id = fc.recipient_id and status = 'active')
  from private.platinum_first_contacts fc
  where fc.conversation_id = target_conversation
    and auth.uid() in (fc.sender_id, fc.recipient_id)
    and private.is_conversation_member(target_conversation);
$$;

-- Atomic claim across devices: dismissing or ignoring also consumes the popup.
-- A completed first contact (read, replied, ignored) never interrupts later.
create or replace function public.claim_my_platinum_contact_popup()
returns table(id uuid, conversation_id uuid, message_id uuid, sender_id uuid, recipient_id uuid,
              status text, is_sender boolean, can_ignore boolean)
language plpgsql security definer set search_path = ''
as $$
declare claimed private.platinum_first_contacts%rowtype;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select fc.* into claimed from private.platinum_first_contacts fc
  where fc.recipient_id = auth.uid() and fc.popup_shown_at is null
    and fc.read_at is null and fc.ignored_at is null and fc.replied_at is null
    and fc.message_id is not null and fc.conversation_id is not null
    and private.is_conversation_member(fc.conversation_id)
    and not private.is_blocked_between(fc.sender_id, fc.recipient_id)
    and exists(select 1 from public.profiles where profiles.id = fc.sender_id and profiles.status = 'active')
    and exists(select 1 from public.profiles where profiles.id = fc.recipient_id and profiles.status = 'active')
  order by fc.sent_at, fc.id for update skip locked limit 1;
  if claimed.id is null then return; end if;
  update private.platinum_first_contacts fc set popup_shown_at = clock_timestamp() where fc.id = claimed.id;
  return query select * from public.my_platinum_contact(claimed.conversation_id);
end;
$$;

create or replace function public.read_my_platinum_contact(target_contact uuid, displayed_message uuid)
returns void language plpgsql security definer set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  update private.platinum_first_contacts fc
  set read_at = coalesce(fc.read_at, clock_timestamp()),
      popup_shown_at = coalesce(fc.popup_shown_at, clock_timestamp())
  where fc.id = target_contact and fc.recipient_id = auth.uid()
    and fc.message_id = displayed_message and private.is_conversation_member(fc.conversation_id)
    and not private.is_blocked_between(fc.sender_id, fc.recipient_id)
    and exists(select 1 from public.messages m where m.id = displayed_message and m.deleted_at is null);
end;
$$;

create or replace function public.ignore_my_platinum_contact(target_contact uuid)
returns void language plpgsql security definer set search_path = ''
as $$
declare fc private.platinum_first_contacts%rowtype;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  -- Follow the same pair -> row lock ordering as message and block mutations.
  select * into fc from private.platinum_first_contacts
    where id = target_contact and recipient_id = auth.uid();
  if fc.id is null then raise exception 'Contact unavailable'; end if;
  perform private.lock_conversation_pair(fc.sender_id, fc.recipient_id);
  select * into fc from private.platinum_first_contacts where id = target_contact for update;
  if not private.is_conversation_member(fc.conversation_id)
     or private.is_blocked_between(fc.sender_id, fc.recipient_id)
     or not exists(select 1 from public.profiles where id = fc.sender_id and status = 'active')
     or not exists(select 1 from public.profiles where id = fc.recipient_id and status = 'active') then
    raise exception 'Contact unavailable';
  end if;
  if fc.ignored_at is not null then return; end if;
  if fc.replied_at is not null then raise exception 'Contact already answered'; end if;
  update private.platinum_first_contacts
  set ignored_at = clock_timestamp(), popup_shown_at = coalesce(popup_shown_at, clock_timestamp())
  where id = fc.id;
  insert into public.notifications(user_id, actor_id, kind, title, body, entity_type, entity_id, data)
  values(fc.sender_id, fc.recipient_id, 'system', 'Your first contact was ignored.',
    'The recipient chose not to pursue your first message.', 'conversation', fc.conversation_id,
    jsonb_build_object('event', 'platinum_contact_ignored', 'contact_id', fc.id,
      'recipient_name', (select first_name from public.profiles where id = fc.recipient_id)));
end;
$$;

revoke all on function private.track_platinum_first_contact() from public, anon, authenticated;
revoke all on function public.my_platinum_contact(uuid) from public, anon;
revoke all on function public.claim_my_platinum_contact_popup() from public, anon;
revoke all on function public.read_my_platinum_contact(uuid,uuid) from public, anon;
revoke all on function public.ignore_my_platinum_contact(uuid) from public, anon;
grant execute on function public.my_platinum_contact(uuid) to authenticated;
grant execute on function public.claim_my_platinum_contact_popup() to authenticated;
grant execute on function public.read_my_platinum_contact(uuid,uuid) to authenticated;
grant execute on function public.ignore_my_platinum_contact(uuid) to authenticated;

commit;
