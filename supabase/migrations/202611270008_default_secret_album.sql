-- Give each new account a real, empty private album. Existing albums/photos
-- are preserved; deleted accounts are excluded from the backfill.
begin;
lock table public.profiles in share row exclusive mode;
lock table public.garden_albums in share row exclusive mode;

create function private.ensure_default_secret_album(owner_value uuid)
returns void language plpgsql security definer set search_path='' as $$
begin
  perform 1 from public.profiles where id=owner_value and status<>'deleted' for update;
  if not found then return; end if;
  if not exists(select 1 from public.garden_albums where owner_id=owner_value) then
    insert into public.garden_albums(owner_id,title) values(owner_value,'Secret album');
  end if;
end;
$$;
revoke all on function private.ensure_default_secret_album(uuid) from public,anon,authenticated,service_role;

create function private.initialize_profile_secret_garden()
returns trigger language plpgsql security definer set search_path='' as $$
begin
  perform private.ensure_default_secret_album(new.id);
  return new;
end;
$$;
revoke all on function private.initialize_profile_secret_garden() from public,anon,authenticated,service_role;
create trigger profiles_initialize_secret_garden
after insert on public.profiles
for each row execute function private.initialize_profile_secret_garden();

select private.ensure_default_secret_album(id) from public.profiles p
where p.status<>'deleted' and not exists(select 1 from public.garden_albums a where a.owner_id=p.id);
commit;
