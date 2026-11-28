-- A locked album must be requestable without granting SELECT on its contents.
-- Keep the existing quotas, duplicate prevention and owner-only consent trigger.
begin;
create function private.can_request_garden_album(album_value uuid)
returns boolean language sql stable security definer set search_path='' as $$
  select auth.uid() is not null and exists(
    select 1 from public.garden_albums a where a.id=album_value
      and a.owner_id<>auth.uid()
      and not private.is_blocked_between(auth.uid(),a.owner_id)
  );
$$;
revoke all on function private.can_request_garden_album(uuid) from public,anon;
grant execute on function private.can_request_garden_album(uuid) to authenticated;
alter policy garden_requests_requester_insert on public.garden_access_requests
with check (
  requester_id=auth.uid() and status='pending'
  and responded_at is null and granted_duration_seconds is null
  and expires_at is null and revoked_at is null
  and private.can_request_garden_album(album_id)
);
commit;
