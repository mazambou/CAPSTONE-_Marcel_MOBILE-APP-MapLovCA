-- Safe administrative views and independent, audited manual grants. No promotion changes.
begin;
create function public.admin_billing_subscriptions(search_value text default '') returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if not private.is_full_admin(auth.uid()) then raise exception 'Administrator required'; end if;
 return coalesce((select jsonb_agg(x order by x->>'created_at' desc) from (
 select jsonb_build_object('id',s.id,'user_id',s.user_id,'tier',s.tier,'provider',s.provider,'recorded_status',s.status,
 'status',case when s.current_period_end<=now() then 'expired' else s.status end,
 'effective',s.status in ('active','cancelled') and coalesce(s.current_period_start,s.created_at)<=now() and (s.current_period_end is null or s.current_period_end>now())
   and (s.is_current or s.provider in ('google','apple','stripe','paypal','flutterwave')),
 'effective_tier',private.current_subscription_tier(s.user_id),'is_current',s.is_current,'current_period_end',s.current_period_end,'current_period_start',s.current_period_start,
 'auto_renew_enabled',case when s.provider='manual' then false else s.auto_renew_enabled end,'created_at',s.created_at,
 'environment',s.receipt_metadata->>'environment','source_purpose',s.receipt_metadata->>'purpose','source_type',s.receipt_metadata->>'source',
 'promotion_key',s.receipt_metadata->>'promotion_key','display_name',p.first_name,'email',u.email) x
 from public.subscriptions s join public.profiles p on p.id=s.user_id join auth.users u on u.id=s.user_id
 where nullif(btrim(search_value),'') is null or p.first_name ilike '%'||search_value||'%' or u.email ilike '%'||search_value||'%'
 order by s.created_at desc limit 500) rows),'[]'::jsonb);
end $$;
revoke all on function public.admin_billing_subscriptions(text) from public,anon;
grant execute on function public.admin_billing_subscriptions(text) to authenticated;
create function public.admin_grant_billing_subscription(user_id_value uuid,tier_value text,expires_at_value timestamptz,reason_value text,target_id_value uuid default null)
returns uuid language plpgsql security definer set search_path='' as $$
declare target public.subscriptions%rowtype; result_id uuid;
begin
 if not private.is_full_admin(auth.uid()) then raise exception 'Administrator required'; end if;
 if length(btrim(coalesce(reason_value,''))) not between 5 and 1000 then raise exception 'A specific reason is required'; end if;
 perform pg_advisory_xact_lock(hashtextextended('maplov-entitlement:'||user_id_value::text,0));
 if not exists(select 1 from public.profiles where id=user_id_value and status='active') then raise exception 'Active account required'; end if;
 if target_id_value is not null then
   select * into target from public.subscriptions where id=target_id_value and user_id=user_id_value for update;
   if target.id is null or target.provider<>'manual' or tier_value<>'free' or
     array[target.receipt_metadata->>'purpose',target.receipt_metadata->>'source',target.receipt_metadata->>'promotion_key'] &&
     array['founding_vip_first_1000','founding_vip_1000','founding_vip_promotion','welcome_vip_first_1000'] then
     raise exception 'Only the specifically selected administrative grant may be ended';
   end if;
   update public.subscriptions set status='expired',is_current=false,current_period_end=least(coalesce(current_period_end,now()),now()),updated_at=now() where id=target.id;
   result_id:=target.id;
 else
   if tier_value not in ('plus','vip','platinum') or expires_at_value is null or expires_at_value<now()+interval '1 minute' or expires_at_value>now()+interval '10 years' then raise exception 'Invalid tier or expiry'; end if;
   insert into public.subscriptions(user_id,tier,provider,status,current_period_start,current_period_end,is_current,auto_renew_enabled,receipt_metadata)
   values(user_id_value,tier_value::public.subscription_tier,'manual','active',now(),expires_at_value,not exists(select 1 from public.subscriptions where user_id=user_id_value and is_current),false,
     jsonb_build_object('purpose','administrative_grant','granted_by',auth.uid(),'reason',btrim(reason_value))) returning id into result_id;
 end if;
 insert into public.admin_actions(admin_id,action,target_type,target_id,reason,metadata)
 values(auth.uid(),case when target_id_value is null then 'billing_grant_created' else 'billing_grant_ended' end,'subscription',result_id,btrim(reason_value),
 jsonb_build_object('user_id',user_id_value,'tier',tier_value,'expires_at',expires_at_value));
 return result_id;
end $$;
revoke all on function public.admin_grant_billing_subscription(uuid,text,timestamptz,text,uuid) from public,anon;
grant execute on function public.admin_grant_billing_subscription(uuid,text,timestamptz,text,uuid) to authenticated;
create or replace function public.admin_set_manual_subscription(user_id_value uuid,tier_value text,active_value boolean,reason_value text default null)
returns uuid language plpgsql security definer set search_path='' as $$
begin
 if not active_value or tier_value='free' then raise exception 'Select the exact administrative grant to end'; end if;
 return public.admin_grant_billing_subscription(user_id_value,tier_value,now()+interval '30 days',reason_value,null);
end $$;
alter function public.admin_billing_transactions(integer) rename to admin_billing_transactions_core;
alter function public.admin_billing_transactions_core(integer) set schema private;
revoke all on function private.admin_billing_transactions_core(integer) from public,anon,authenticated,service_role;
create function public.admin_billing_transactions(limit_value integer default 300) returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 if not private.is_full_admin(auth.uid()) then raise exception 'Administrator required'; end if;
 return coalesce((select jsonb_agg(x||jsonb_build_object('display_name',p.first_name,'email',u.email,
   'record_kind',case when x->>'event_type' in ('purchase','renewal','refund') and x->>'order_id' is not null then 'financial_transaction' else 'historical_event' end,
   'revenue_eligible',coalesce((x->>'revenue_eligible')::boolean,false) and occurrence=1 and coalesce(x->>'order_state','')<>'PARTIALLY_REFUNDED' and coalesce((x->>'refunded_quantity')::integer,0)=0))
 from (select x,row_number() over(partition by x->>'provider',coalesce(x->>'order_id',x->>'id')
 order by case when x->>'event_type' in ('purchase','renewal') then 0 else 1 end,x->>'created_at') occurrence
 from jsonb_array_elements(private.admin_billing_transactions_core(limit_value)) x) rows
 left join public.profiles p on p.id=(x->>'user_id')::uuid left join auth.users u on u.id=p.id),'[]'::jsonb);
end $$;
revoke all on function public.admin_billing_transactions(integer) from public,anon;
grant execute on function public.admin_billing_transactions(integer) to authenticated;
alter function public.admin_billing_maintenance() rename to admin_billing_maintenance_core;
alter function public.admin_billing_maintenance_core() set schema private;
revoke all on function private.admin_billing_maintenance_core() from public,anon,authenticated,service_role;
create function public.admin_billing_maintenance() returns jsonb language plpgsql security definer set search_path='' as $$
declare result jsonb;
begin
 if not private.is_full_admin(auth.uid()) then raise exception 'Administrator required'; end if;
 result:=private.admin_billing_maintenance_core();
 return result||jsonb_build_object('allocations',coalesce((select jsonb_agg(x) from (
 select jsonb_build_object('id',a.id,'user_id',a.user_id,'display_name',p.first_name,'email',u.email,'state',a.benefit_state,
 'starts_at',a.starts_at,'ends_at',a.ends_at,'expires_at',a.expires_at,'unused_policy',a.unused_policy,
 'boosts_granted',4,'super_likes_granted',30,'boosts_remaining',a.boosts_remaining,'super_likes_remaining',a.super_likes_remaining,
 'boosts_used',a.boosts_used,'super_likes_used',case when a.recovery_review then null else a.super_likes_used end,'boosts_unavailable',a.boosts_unavailable,
 'super_likes_unavailable',a.super_likes_unavailable,'recovery_review',a.recovery_review) x
 from private.platinum_monthly_allocations a join public.profiles p on p.id=a.user_id join auth.users u on u.id=p.id order by a.created_at desc limit 100) r),'[]'::jsonb));
end $$;
revoke all on function public.admin_billing_maintenance() from public,anon;
grant execute on function public.admin_billing_maintenance() to authenticated;

-- New independent administrative grants are explicit sources. Existing manual
-- promotion/test records retain their original is_current semantics unchanged.
do $$ declare sig text; definition text; patched text; begin
 foreach sig in array array['private.actual_subscription_tier(uuid)','private.platinum_live_source(uuid)','private.allocate_platinum_monthly_benefits_core(integer)','public.admin_billing_subscriptions(text)'] loop
  definition:=pg_get_functiondef(sig::regprocedure);
  patched:=replace(definition,
    '(s.is_current or s.provider in (''google'',''apple'',''stripe'',''paypal'',''flutterwave''))',
    '(s.is_current or (s.provider=''manual'' and s.receipt_metadata->>''purpose''=''administrative_grant'') or s.provider in (''google'',''apple'',''stripe'',''paypal'',''flutterwave''))');
  if definition=patched then raise exception 'Unknown source predicate: %',sig; end if;
  execute patched;
 end loop;
end $$;
commit;
