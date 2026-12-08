-- Manual preflight only; does not repair production data.
begin transaction read only;
select version from supabase_migrations.schema_migrations order by version desc limit 5;
select a.id,a.user_id,a.starts_at,a.ends_at,a.expires_at,a.boosts_remaining,a.super_likes_remaining,
  (select count(*) from private.platinum_monthly_allocations x where x.user_id=a.user_id) user_lots,
  (select count(*) from public.super_like_consumptions c where c.user_id=a.user_id and c.consumed_at>=a.created_at) subsequent_spends,
  (select count(*) from private.platinum_boost_activations b join public.payment_entitlements e on e.id=b.entitlement_id where e.platinum_allocation_id=a.id) used_boosts,
  s.status source_status,s.current_period_end source_end
from private.platinum_monthly_allocations a left join public.subscriptions s on s.id=a.subscription_id;
select id,user_id,current_period_end,receipt_metadata->>'purpose' source
from public.subscriptions where provider='manual' and is_current;
select member_threshold,registered_count,ended_at from private.founding_vip_promotion;
rollback;
