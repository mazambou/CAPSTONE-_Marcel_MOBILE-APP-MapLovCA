-- Expose only the review flag, without the moderator's notes or case details.
drop policy if exists profile_moderation_cases_owner_read
on public.profile_moderation_cases;

create or replace function public.my_profile_under_review()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select auth.uid() is not null and exists (
    select 1 from public.profile_moderation_cases
    where profile_id = auth.uid() and status = 'under_review'
  );
$$;

revoke all on function public.my_profile_under_review() from public, anon;
grant execute on function public.my_profile_under_review() to authenticated;
