-- Aggregate application usage without changing the incomplete-registration cleanup.
create table if not exists public.app_first_opens (
  installation_id uuid primary key,
  platform text not null check (platform in ('android', 'ios', 'web', 'other')),
  first_opened_at timestamptz not null default now()
);

create index if not exists app_first_opens_platform_date_idx
  on public.app_first_opens (platform, first_opened_at);
alter table public.app_first_opens enable row level security;
revoke all on public.app_first_opens from anon, authenticated;

create table if not exists public.app_usage_sessions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  started_at timestamptz not null default now(),
  last_seen_at timestamptz not null default now(),
  ended_at timestamptz,
  constraint app_usage_sessions_order check (
    last_seen_at >= started_at and (ended_at is null or ended_at >= started_at)
  )
);

create index if not exists app_usage_sessions_user_started_idx
  on public.app_usage_sessions (user_id, started_at desc);
create index if not exists app_usage_sessions_period_idx
  on public.app_usage_sessions (started_at, last_seen_at);
alter table public.app_usage_sessions enable row level security;
revoke all on public.app_usage_sessions from anon, authenticated;

create or replace function public.record_app_first_open(
  installation_id_value uuid, platform_value text
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if installation_id_value is null or platform_value not in ('android', 'ios', 'web', 'other') then
    raise exception 'Invalid installation data';
  end if;
  insert into public.app_first_opens (installation_id, platform)
  values (installation_id_value, platform_value)
  on conflict (installation_id) do nothing;
end;
$$;
revoke execute on function public.record_app_first_open(uuid, text) from public;
grant execute on function public.record_app_first_open(uuid, text) to anon, authenticated;

create or replace function public.begin_app_usage_session()
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare new_id uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  insert into public.app_usage_sessions (user_id)
  values (auth.uid()) returning id into new_id;
  return new_id;
end;
$$;
revoke execute on function public.begin_app_usage_session() from public, anon;
grant execute on function public.begin_app_usage_session() to authenticated;

create or replace function public.touch_app_usage_session(
  session_id_value uuid, end_session boolean default false
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  update public.app_usage_sessions
  set last_seen_at = now(),
      ended_at = case when end_session then now() else null end
  where id = session_id_value and user_id = auth.uid() and ended_at is null;
end;
$$;
revoke execute on function public.touch_app_usage_session(uuid, boolean) from public, anon;
grant execute on function public.touch_app_usage_session(uuid, boolean) to authenticated;

create or replace function public.admin_usage_statistics(
  start_at timestamptz, end_at timestamptz
)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare result jsonb;
begin
  if not private.is_admin(auth.uid()) then raise exception 'Admin required'; end if;
  if start_at is null or end_at is null or start_at >= end_at
     or end_at > now() + interval '1 day'
     or end_at - start_at > interval '366 days' then
    raise exception 'Invalid statistics period';
  end if;

  with eligible as (
    select profile.id, profile.profile_completed_at
    from public.profiles profile
    join auth.users account on account.id = profile.id
    where profile.role = 'user' and profile.status = 'active'
      and profile.profile_completed_at is not null
      and case
        when coalesce(account.raw_app_meta_data->>'maplov_contact_email', '') <> ''
          then account.raw_app_meta_data->>'maplov_contact_email_verified' = 'true'
        else account.email_confirmed_at is not null
      end
  ), measured as (
    select session.user_id, session.started_at,
      greatest(0, extract(epoch from
        least(coalesce(session.ended_at, session.last_seen_at), end_at)
        - greatest(session.started_at, start_at))) as seconds
    from public.app_usage_sessions session
    join public.profiles profile on profile.id = session.user_id
    where profile.role = 'user'
      and session.started_at < end_at
      and coalesce(session.ended_at, session.last_seen_at) >= start_at
  ), per_user as (
    select user_id, sum(seconds) as seconds from measured group by user_id
  )
  select jsonb_build_object(
    'completed_accounts', (select count(*) from eligible),
    'completed_in_period', (select count(*) from eligible
      where profile_completed_at >= start_at and profile_completed_at < end_at),
    'active_users', (select count(*) from per_user),
    'sessions', (select count(*) from measured where started_at >= start_at),
    'average_session_seconds', (select coalesce(round(avg(seconds)), 0) from measured),
    'average_user_seconds', (select coalesce(round(avg(seconds)), 0) from per_user),
    'android_first_opens', (select count(*) from public.app_first_opens
      where platform = 'android' and first_opened_at >= start_at and first_opened_at < end_at),
    'android_first_opens_total', (select count(*) from public.app_first_opens where platform = 'android')
  ) into result;
  return result;
end;
$$;
revoke execute on function public.admin_usage_statistics(timestamptz, timestamptz) from public, anon;
grant execute on function public.admin_usage_statistics(timestamptz, timestamptz) to authenticated;

comment on table public.app_first_opens is
  'Anonymous first app opens, deduplicated by a random installation UUID. These are not Play Store install totals.';
comment on table public.app_usage_sessions is
  'Foreground usage intervals. Last heartbeat is retained when the app closes unexpectedly.';

create or replace function public.cleanup_app_usage_analytics()
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.role() <> 'service_role' and current_user <> 'postgres' then
    raise exception 'Service role required';
  end if;
  delete from public.app_usage_sessions
  where started_at < now() - interval '13 months';
  delete from public.app_first_opens
  where first_opened_at < now() - interval '13 months';
end;
$$;
revoke execute on function public.cleanup_app_usage_analytics() from public, anon, authenticated;
grant execute on function public.cleanup_app_usage_analytics() to service_role;

do $$
begin
  perform cron.unschedule(jobid) from cron.job
  where jobname = 'maplov-usage-analytics-cleanup';
  perform cron.schedule(
    'maplov-usage-analytics-cleanup',
    '23 3 * * *',
    'select public.cleanup_app_usage_analytics()'
  );
end;
$$;
