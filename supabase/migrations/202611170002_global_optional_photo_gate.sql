-- Replace the older Québec-only photo trigger and retain the existing
-- African phone-verification exemption for the global optional path.
begin;

create or replace function private.optional_photo_phone_ready(
  owner_user uuid, residence_code text
) returns boolean language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from auth.users account
    where account.id = owner_user
      and coalesce(nullif(account.phone, ''),
                   nullif(account.raw_user_meta_data ->> 'phone_number', ''),
                   nullif(account.raw_app_meta_data ->> 'maplov_contact_phone', ''))
          is not null
      and (
        private.has_verified_account_phone(owner_user)
        or upper(coalesce(residence_code, '')) = any (array[
          'DZ','AO','BJ','BW','BF','BI','CV','CM','CF','TD','KM','CG','CD',
          'CI','DJ','EG','GQ','ER','SZ','ET','GA','GM','GH','GN','GW','KE',
          'LS','LR','LY','MG','MW','ML','MR','MU','MA','MZ','NA','NE','NG',
          'RW','ST','SN','SC','SL','SO','ZA','SS','SD','TZ','TG','TN','UG',
          'ZM','ZW','EH'
        ])
      )
  );
$$;
revoke all on function private.optional_photo_phone_ready(uuid, text)
  from public, anon, authenticated;

create or replace function private.optional_photo_eligible(
  owner_user uuid, fresh_location boolean
) returns boolean language sql stable security definer set search_path = '' as $$
  select not public.is_profile_selfie_required() and exists (
    select 1 from auth.users account
    join public.profiles profile on profile.id = account.id
    join private.user_locations location on location.user_id = account.id
    where account.id = owner_user
      and profile.status = 'active'
      and profile.country_code is not null
      and profile.residence_location_verified_at is not null
      and private.has_verified_registration_contact(account.id)
      and private.optional_photo_phone_ready(account.id, profile.country_code)
      and (not fresh_location
           or location.updated_at >= now() - interval '10 minutes')
      and not exists (select 1 from public.face_references ref
                      where ref.user_id = account.id)
  );
$$;
revoke all on function private.optional_photo_eligible(uuid, boolean)
  from public, anon, authenticated;

create or replace function public.has_my_optional_photo_eligibility()
returns boolean language sql stable security definer set search_path = '' as $$
  select auth.uid() is not null
    and private.optional_photo_eligible(auth.uid(), true);
$$;

create or replace function private.require_quebec_for_account_photo()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.verification_method = 'account_checks'
     and (tg_op = 'INSERT'
          or new.verification_method is distinct from old.verification_method)
     and not private.optional_photo_eligible(new.user_id, true)
  then raise exception 'Optional photo eligibility is required'; end if;
  return new;
end;
$$;

create or replace function public.register_account_checked_profile_photo(
  owner_user uuid, storage_path_value text
) returns uuid language plpgsql security definer set search_path = '' as $$
declare
  new_photo_id uuid;
  next_order smallint;
  first_photo boolean;
begin
  if auth.role() <> 'service_role' then raise exception 'Service role required'; end if;
  if owner_user is null
     or storage_path_value not like owner_user::text || '/%'
     or storage_path_value like '%..%'
     or storage_path_value !~* '[.](jpe?g|png)$' then
    raise exception 'Invalid profile photo path';
  end if;
  if not private.optional_photo_eligible(owner_user, true) then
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
              and private.optional_photo_eligible(new.id, false))
        )
    ) then
      raise exception 'An accepted primary photo and verified account are required';
    end if;
  end if;
  return new;
end;
$$;

commit;
