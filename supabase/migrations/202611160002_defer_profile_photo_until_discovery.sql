-- Preserve the existing discovery query, but refuse to return member data
-- until the viewer has an accepted primary profile photo.
begin;

alter function public.discover_profiles_page(text, jsonb, jsonb, integer)
  set schema private;

revoke execute on function private.discover_profiles_page(text, jsonb, jsonb, integer)
  from public, anon, authenticated;

create function public.discover_profiles_page(
  tab_value text default 'Discover',
  filters_value jsonb default '{}'::jsonb,
  cursor_value jsonb default null,
  page_size_value integer default 30
)
returns table(item jsonb, item_cursor jsonb, has_more boolean)
language plpgsql
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  if not exists (
    select 1 from public.profile_photos photo
    where photo.user_id = auth.uid()
      and photo.is_primary
      and photo.moderation_status = 'visible'
  ) then
    return;
  end if;

  return query
    select * from private.discover_profiles_page(
      tab_value, filters_value, cursor_value, page_size_value
    );
end;
$$;

revoke execute on function public.discover_profiles_page(text, jsonb, jsonb, integer)
  from public, anon;
grant execute on function public.discover_profiles_page(text, jsonb, jsonb, integer)
  to authenticated;

comment on function public.discover_profiles_page(text, jsonb, jsonb, integer)
is 'Discover returns no identifying member data until the viewer has an accepted primary photo.';

commit;
