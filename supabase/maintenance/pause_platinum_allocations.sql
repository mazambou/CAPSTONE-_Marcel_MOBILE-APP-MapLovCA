-- Emergency operational rollback, manual opt-in only. No data is removed.
-- Run in the same session after: SET maplov.allow_platinum_pause = 'on';
begin;
do $$ begin
 if current_setting('maplov.allow_platinum_pause',true) is distinct from 'on' then
   raise exception 'Explicit operational opt-in required';
 end if;
end $$;
alter table public.subscriptions disable trigger sync_platinum_subscription;
create or replace function public.allocate_platinum_monthly_benefits(limit_value integer default 100)
returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if auth.role() is distinct from 'service_role' then raise exception 'Service role required'; end if;
 return jsonb_build_object('checked',0,'granted',0,'paused',true);
end $$;
commit;
-- Resume via a reviewed compensating migration restoring the validated wrapper
-- and enabling sync_platinum_subscription. Keep allocations, audit events,
-- spent counters, independent purchases and migration history intact.
