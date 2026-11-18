-- A single server controlled switch keeps the current optional enrollment
-- reversible. Registration still requires a verified contact, phone, recent
-- residence check and an accepted primary photo before Discovery.
begin;

create table if not exists private.profile_verification_policy (
  singleton boolean primary key default true check (singleton),
  selfie_required boolean not null default false,
  updated_at timestamptz not null default now()
);
insert into private.profile_verification_policy (singleton, selfie_required)
values (true, false) on conflict (singleton) do nothing;
alter table private.profile_verification_policy enable row level security;
revoke all on private.profile_verification_policy from public, anon, authenticated;

alter table public.profiles
  add column if not exists face_verified_at timestamptz;

create or replace function private.sync_profile_face_verification()
returns trigger language plpgsql security definer set search_path = '' as $$
declare
  owner_user uuid;
begin
  owner_user := case when tg_op = 'DELETE' then old.user_id else new.user_id end;
  perform pg_catalog.set_config('maplov.face_verification_sync', 'true', true);
  update public.profiles profile
  set face_verified_at = case
    when exists (select 1 from public.face_references ref
                 where ref.user_id = owner_user)
      and exists (select 1 from public.profile_photos photo
                  where photo.user_id = owner_user
                    and photo.moderation_status = 'visible'
                    and photo.is_primary)
      and not exists (select 1 from public.profile_photos photo
                      where photo.user_id = owner_user
                        and (photo.moderation_status <> 'visible'
                             or not photo.is_verified))
    then coalesce(profile.face_verified_at, now())
    else null end
  where profile.id = owner_user;
  return coalesce(new, old);
end;
$$;
drop trigger if exists sync_profile_face_verification on public.profile_photos;
create trigger sync_profile_face_verification
after insert or update of is_verified, moderation_status, is_primary or delete
on public.profile_photos for each row
execute function private.sync_profile_face_verification();

update public.profiles profile set face_verified_at = now()
where face_verified_at is null
  and exists (select 1 from public.face_references ref
              where ref.user_id = profile.id)
  and exists (select 1 from public.profile_photos photo
              where photo.user_id = profile.id
                and photo.is_primary
                and photo.moderation_status = 'visible')
  and not exists (select 1 from public.profile_photos photo
                  where photo.user_id = profile.id
                    and (photo.moderation_status <> 'visible'
                         or not photo.is_verified));

create or replace function private.protect_face_verified_at()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.face_verified_at is distinct from old.face_verified_at
     and auth.role() <> 'service_role'
     and coalesce(current_setting('maplov.face_verification_sync', true), '') <> 'true'
  then raise exception 'Face verification status is managed by the server'; end if;
  return new;
end;
$$;
drop trigger if exists protect_face_verified_at on public.profiles;
create trigger protect_face_verified_at
before update of face_verified_at on public.profiles for each row
execute function private.protect_face_verified_at();

create or replace function public.is_profile_selfie_required()
returns boolean language sql stable security definer set search_path = '' as $$
  select coalesce((select selfie_required from private.profile_verification_policy
                   where singleton), true);
$$;
revoke all on function public.is_profile_selfie_required() from public, anon;
grant execute on function public.is_profile_selfie_required() to authenticated, service_role;

create or replace function public.has_my_optional_photo_eligibility()
returns boolean language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null and exists (
    select 1 from auth.users account
    join public.profiles profile on profile.id = account.id
    join private.user_locations location on location.user_id = account.id
    where account.id = auth.uid()
      and private.has_verified_registration_contact(account.id)
      and private.has_verified_account_phone(account.id)
      and profile.status = 'active'
      and profile.country_code is not null
      and profile.residence_location_verified_at is not null
      and location.updated_at >= now() - interval '10 minutes'
      and not exists (select 1 from public.face_references ref
                      where ref.user_id = account.id)
      and not public.is_profile_selfie_required()
  );
$$;
revoke all on function public.has_my_optional_photo_eligibility() from public, anon;
grant execute on function public.has_my_optional_photo_eligibility() to authenticated, service_role;

create or replace function public.register_account_checked_profile_photo(
  owner_user uuid, storage_path_value text
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  new_photo_id uuid;
  next_order smallint;
  first_photo boolean;
begin
  if auth.role() <> 'service_role' then raise exception 'Service role required'; end if;
  if public.is_profile_selfie_required() then
    raise exception 'Selfie verification is required';
  end if;
  if owner_user is null
     or storage_path_value not like owner_user::text || '/%'
     or storage_path_value like '%..%'
     or storage_path_value !~* '[.](jpe?g|png)$' then
    raise exception 'Invalid profile photo path';
  end if;
  if not exists (
    select 1 from auth.users account
    join public.profiles profile on profile.id = account.id
    join private.user_locations location on location.user_id = account.id
    where account.id = owner_user
      and private.has_verified_registration_contact(account.id)
      and private.has_verified_account_phone(account.id)
      and profile.status = 'active'
      and profile.country_code is not null
      and profile.residence_location_verified_at is not null
      and location.updated_at >= now() - interval '10 minutes'
      and not exists (select 1 from public.face_references ref
                      where ref.user_id = account.id)
  ) then
    raise exception 'Verified contact, phone and recent residence are required';
  end if;
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtext('profile_photos:' || owner_user::text));
  select coalesce(max(display_order), -1)::smallint + 1, count(*) = 0
    into next_order, first_photo
  from public.profile_photos where user_id = owner_user;
  insert into public.profile_photos (
    user_id, storage_path, display_order, is_primary, is_verified,
    verification_method, moderation_status
  ) values (
    owner_user, storage_path_value, next_order, first_photo, false,
    'account_checks', 'visible'
  ) returning id into new_photo_id;
  return new_photo_id;
end;
$$;

create or replace function private.protect_profile_completion_verification()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if auth.role() = 'service_role'
     or current_setting('maplov.system_operation', true) in
       ('account_deletion', 'photo_moderation')
     or private.is_admin(auth.uid()) then return new; end if;
  if (old.profile_completed_at is null and new.profile_completed_at is not null)
     or (not old.is_discoverable and new.is_discoverable) then
    if new.first_name is null or new.date_of_birth is null
       or new.gender is null or new.city is null or new.country_name is null
       or new.residence_region is null or new.origin_country_name is null
       or new.origin_region is null or new.origin_city is null
       or coalesce(array_length(new.spoken_languages, 1), 0) = 0 then
      raise exception 'Complete the required profile fields first';
    end if;
    if not exists (
      select 1 from public.profile_photos photo
      where photo.user_id = new.id and photo.is_primary
        and photo.moderation_status = 'visible'
        and (
          (photo.verification_method = 'face_match' and photo.is_verified
           and exists (select 1 from public.face_references ref
                       where ref.user_id = new.id))
          or (photo.verification_method = 'account_checks'
              and not public.is_profile_selfie_required()
              and new.residence_location_verified_at is not null
              and private.has_verified_registration_contact(new.id)
              and private.has_verified_account_phone(new.id))
        )
    ) then
      raise exception 'An accepted primary photo and verified account are required';
    end if;
  end if;
  return new;
end;
$$;

-- The album is checked in full before this transaction is called. Recheck
-- its exact IDs and paths under the photo lock so no concurrent upload or
-- replacement can acquire a verified badge without a face comparison.
create or replace function public.register_indexed_face_reference_upgrade_all(
  owner_user uuid,
  country_id_value uuid,
  storage_path_value text,
  face_id_value text,
  collection_id_value text,
  external_image_id_value text,
  face_confidence_value numeric,
  consent_version_value text,
  detect_request_id_value text,
  index_request_id_value text,
  face_model_version_value text,
  lock_owner_token_value uuid,
  photos_value jsonb,
  threshold_value numeric
) returns void language plpgsql security definer set search_path = '' as $$
declare
  photo_record record;
begin
  if auth.role() <> 'service_role' then raise exception 'Service role required'; end if;
  if not exists (
    select 1 from private.face_enrollment_locks enrollment_lock
    where enrollment_lock.collection_id = collection_id_value
      and enrollment_lock.owner_token = lock_owner_token_value
      and enrollment_lock.lease_until > now()
  ) then raise exception 'The face enrollment lock is not held'; end if;
  if owner_user is null or storage_path_value not like owner_user::text || '/%'
     or external_image_id_value <> owner_user::text
     or nullif(btrim(face_id_value), '') is null
     or nullif(btrim(collection_id_value), '') is null
     or jsonb_typeof(photos_value) <> 'array'
     or jsonb_array_length(photos_value) = 0
     or threshold_value < 80 or threshold_value > 100 then
    raise exception 'Invalid profile verification request';
  end if;
  if not exists (
    select 1 from public.profiles profile
    join public.countries country on country.id = country_id_value
    where profile.id = owner_user
      and profile.profile_completed_at is not null
      and (profile.residence_country_id = country_id_value
           or profile.country_code = country.iso2)
  ) or exists (select 1 from public.face_references where user_id = owner_user)
  then raise exception 'Profile verification is unavailable'; end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtext('profile_photos:' || owner_user::text));
  if (select count(*) from public.profile_photos
      where user_id = owner_user and moderation_status = 'visible') <>
     jsonb_array_length(photos_value)
     or (select count(*) from public.profile_photos
         where user_id = owner_user and moderation_status = 'visible'
           and is_primary) <> 1 then
    raise exception 'The album changed during verification';
  end if;
  for photo_record in
    select id, storage_path, is_primary, similarity, compare_request_id
    from jsonb_to_recordset(photos_value) as x(
      id uuid, storage_path text, is_primary boolean,
      similarity numeric, compare_request_id text)
  loop
    if photo_record.similarity < threshold_value
       or not exists (
         select 1 from public.profile_photos photo
         where photo.id = photo_record.id
           and photo.user_id = owner_user
           and photo.storage_path = photo_record.storage_path
           and photo.is_primary = photo_record.is_primary
           and photo.moderation_status = 'visible'
       ) then raise exception 'A photo changed during verification'; end if;
  end loop;
  if (select count(distinct x.id) from jsonb_to_recordset(photos_value)
      as x(id uuid)) <> jsonb_array_length(photos_value) then
    raise exception 'Duplicate photo IDs';
  end if;

  insert into public.face_references (
    user_id, country_id, face_id, collection_id, external_image_id,
    storage_path, provider_request_id, index_request_id,
    face_model_version, face_confidence, consent_version, consented_at,
    indexed_at
  ) values (
    owner_user, country_id_value, face_id_value, collection_id_value,
    external_image_id_value, storage_path_value, detect_request_id_value,
    index_request_id_value, face_model_version_value, face_confidence_value,
    consent_version_value, now(), now()
  );
  insert into public.profile_photo_face_checks (
    user_id, check_type, status, similarity, threshold, provider_request_id
  ) values (
    owner_user, 'reference_selfie', 'accepted', face_confidence_value,
    99, coalesce(index_request_id_value, detect_request_id_value)
  );
  update public.profile_photos
  set is_verified = true, verification_method = 'face_match'
  where user_id = owner_user and moderation_status = 'visible';
  insert into public.profile_photo_face_checks (
    user_id, photo_id, check_type, status, similarity, threshold,
    provider_request_id
  )
  select owner_user, x.id, 'profile_photo', 'accepted', x.similarity,
         threshold_value, x.compare_request_id
  from jsonb_to_recordset(photos_value) as x(
    id uuid, storage_path text, is_primary boolean,
    similarity numeric, compare_request_id text);
  update public.profiles set is_verified = true where id = owner_user;
end;
$$;
revoke all on function public.register_indexed_face_reference_upgrade_all(
  uuid, uuid, text, text, text, text, numeric, text, text, text, text,
  uuid, jsonb, numeric
) from public, anon, authenticated;
grant execute on function public.register_indexed_face_reference_upgrade_all(
  uuid, uuid, text, text, text, text, numeric, text, text, text, text,
  uuid, jsonb, numeric
) to service_role;

commit;
