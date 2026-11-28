-- Separate transaction: PostgreSQL requires a new enum value to be committed
-- before another migration can use it.
alter type public.subscription_tier add value if not exists 'platinum';
