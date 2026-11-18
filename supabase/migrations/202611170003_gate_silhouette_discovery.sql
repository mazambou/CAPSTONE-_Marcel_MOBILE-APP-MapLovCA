-- The silhouette filter is a Premium Plus / Premium VIP benefit even when
-- callers bypass the Flutter controls and invoke the discovery RPC directly.
begin;

alter function public.discover_profiles_page(text, jsonb, jsonb, integer)
  rename to discover_profiles_page_unchecked;
revoke execute on function public.discover_profiles_page_unchecked(
  text, jsonb, jsonb, integer
) from public, anon, authenticated;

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
  if jsonb_array_length(coalesce(filters_value -> 'body_types', '[]'::jsonb)) > 0
     and private.current_subscription_tier(auth.uid())
         not in ('plus', 'elite', 'vip') then
    raise exception 'Silhouette search requires Premium Plus';
  end if;
  return query
    select result.item, result.item_cursor, result.has_more
    from public.discover_profiles_page_unchecked(
      tab_value, filters_value, cursor_value, page_size_value
    ) as result;
end;
$$;
revoke execute on function public.discover_profiles_page(
  text, jsonb, jsonb, integer
) from public, anon;
grant execute on function public.discover_profiles_page(
  text, jsonb, jsonb, integer
) to authenticated, service_role;

commit;
