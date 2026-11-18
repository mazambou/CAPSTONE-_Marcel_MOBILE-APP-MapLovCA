-- Voluntary verification happens after profile completion. Keep the existing
-- registration upload path and permit a completed active account with a
-- visible primary photo to upload its first private reference selfie.
begin;

create or replace function private.can_upload_registration_selfie(owner_user uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null
    and auth.uid() = owner_user
    and exists (
      select 1
      from public.profiles profile
      where profile.id = owner_user
        and profile.status = 'active'
        and (
          profile.profile_completed_at is null
          or (
            private.has_verified_registration_contact(owner_user)
            and private.has_verified_account_phone(owner_user)
            and exists (
              select 1
              from public.profile_photos photo
              where photo.user_id = owner_user
                and photo.is_primary
                and photo.moderation_status = 'visible'
            )
          )
        )
    )
    and not exists (
      select 1
      from public.face_references reference
      where reference.user_id = owner_user
    );
$$;

commit;
