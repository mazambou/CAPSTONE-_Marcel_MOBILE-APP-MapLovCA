begin;

create extension if not exists pgtap with schema extensions;
select no_plan();

select has_function(
  'public',
  'discover_profiles_page',
  array['text', 'jsonb', 'jsonb', 'integer'],
  'Discover uses one paginated server RPC'
);
select has_table(
  'private',
  'profile_discovery_stats',
  'Discover card aggregates are maintained privately'
);
select has_index(
  'private',
  'user_locations',
  'user_locations_geography_gist_idx',
  'Nearby coordinates use a GiST geography index'
);
select ok(
  not has_table_privilege(
    'authenticated',
    'private.profile_discovery_stats',
    'SELECT'
  ),
  'clients cannot read private discovery aggregates directly'
);

create temporary table discover_test_users(
  ordinal integer primary key,
  id uuid not null unique
) on commit drop;

insert into discover_test_users(ordinal, id)
select value, gen_random_uuid() from generate_series(0, 45) value;
grant select on discover_test_users to authenticated;

insert into auth.users (
  instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
  raw_app_meta_data, raw_user_meta_data, created_at, updated_at
)
select
  '00000000-0000-0000-0000-000000000000', test_user.id,
  'authenticated', 'authenticated',
  'discover-' || test_user.ordinal || '@maplov.test', '', now(), '{}', '{}',
  now() - interval '90 days', now()
from discover_test_users test_user;

select set_config('request.jwt.claims', '{"role":"service_role"}', true);
select set_config('maplov.location_country_sync', 'true', true);
update public.profiles profile
set first_name = 'Discover ' || test_user.ordinal,
    date_of_birth = date '1990-01-01',
    gender = case when test_user.ordinal = 0 then 'Man' else 'Woman' end,
    country_name = 'Canada',
    residence_country_name = 'Canada',
    residence_region = 'Ontario',
    city = 'Toronto',
    residence_city = 'Toronto',
    origin_country_name = 'Canada',
    origin_region = 'Ontario',
    origin_city = 'Toronto',
    spoken_languages = array['English'],
    relationship_goal = 'Long-term relationship',
    is_verified = test_user.ordinal % 2 = 0,
    is_photo_verified = true,
    is_discoverable = true,
    profile_completed_at = now() - interval '80 days',
    created_at = now() - interval '90 days'
from discover_test_users test_user
where profile.id = test_user.id;

update public.dating_preferences preference
set genders = array['Woman'], required_genders = true
from discover_test_users test_user
where preference.user_id = test_user.id and test_user.ordinal = 0;

insert into private.user_locations(
  user_id, latitude, longitude, accuracy_meters, updated_at
)
select test_user.id,
       43.6532 + test_user.ordinal * 0.0001,
       -79.3832, 5, now()
from discover_test_users test_user;

insert into public.profile_photos(
  id, user_id, storage_path, display_order, is_primary,
  moderation_status, created_at
)
select gen_random_uuid(), test_user.id,
       test_user.id || '/primary.jpg', 0, true, 'visible',
       now() - interval '2 days'
from discover_test_users test_user;

-- The validated photo gate also applies to the viewer. Exercise real tier
-- ordering with the global promotion ended only inside this rolled-back test.
update private.founding_vip_promotion set ended_at=now() where singleton;
insert into public.subscriptions(user_id,tier,provider,status,current_period_start,current_period_end,is_current)
select id,case ordinal when 1 then 'platinum'::public.subscription_tier
  when 3 then 'vip'::public.subscription_tier else 'plus'::public.subscription_tier end,
  'manual','active',now(),now()+interval '1 month',true
from discover_test_users where ordinal in (1,3,4);

-- Candidate 1 has a non-primary photo with more likes. Discover must retain it
-- for the existing Most liked photos section while using the primary for cards.
insert into public.profile_photos(
  id, user_id, storage_path, display_order, is_primary,
  moderation_status, created_at
)
select gen_random_uuid(), test_user.id,
       test_user.id || '/popular.jpg', 1, false, 'visible', now()
from discover_test_users test_user where test_user.ordinal = 1;

insert into public.photo_likes(photo_id, user_id)
select photo.id, viewer.id
from public.profile_photos photo
join discover_test_users candidate on candidate.id = photo.user_id
join discover_test_users viewer on viewer.ordinal = 0
where candidate.ordinal = 1 and photo.display_order = 1;

-- Block one candidate to verify that RLS/business visibility is applied
-- before page selection.
insert into public.blocks(blocker_id, blocked_id)
select viewer.id, blocked.id
from discover_test_users viewer
join discover_test_users blocked on blocked.ordinal = 2
where viewer.ordinal = 0;

select set_config(
  'request.jwt.claims',
  jsonb_build_object(
    'sub', (select id from discover_test_users where ordinal = 0),
    'role', 'authenticated'
  )::text,
  true
);
set local role authenticated;

create temporary table first_discover_page on commit drop as
select * from public.discover_profiles_page(
  'Discover',
  jsonb_build_object(
    'genders', jsonb_build_array('Woman'),
    'minimum_age', 18,
    'maximum_age', 80,
    'distance_km', 50,
    'location_mode', 'near_me',
    'required_location', false
  ),
  null,
  30
);

select is(
  (select count(*)::integer from first_discover_page),
  30,
  'the first Discover page contains 30 profiles'
);
select is((select (item_cursor->>'tier')::integer from first_discover_page
  order by (item_cursor->>'tier')::integer desc limit 1),3,
  'Platinum candidates are ranked first');
select is((select array_agg(rank order by position) from (
  select (page.item_cursor->>'tier')::integer as rank, row_number() over () as position
  from public.discover_profiles_page('Discover',
    '{"genders":["Woman"],"minimum_age":18,"maximum_age":80,"location_mode":"near_me","required_location":false}',null,20) page
  limit 4
) ranked),array[3,2,1,0], 'Discovery returns Platinum, VIP, Plus, Free in order');
select ok(
  (select bool_and(has_more) from first_discover_page),
  'the first page announces another page'
);
select ok(
  not exists (
    select 1 from first_discover_page page
    join discover_test_users blocked
      on blocked.id = (page.item->>'id')::uuid
    where blocked.ordinal = 2
  ),
  'blocked profiles are excluded before pagination'
);
select ok(
  exists (
    select 1 from first_discover_page page
    join discover_test_users candidate
      on candidate.id = (page.item->>'id')::uuid
    where candidate.ordinal = 1
      and page.item->'primary_photo'->>'storage_path' like '%/primary.jpg'
      and page.item->'popular_photo'->>'storage_path' like '%/popular.jpg'
  ),
  'the primary and distinct most-liked photos are returned together'
);

create temporary table second_discover_page on commit drop as
select * from public.discover_profiles_page(
  'Discover',
  jsonb_build_object(
    'genders', jsonb_build_array('Woman'),
    'minimum_age', 18,
    'maximum_age', 80,
    'distance_km', 50,
    'location_mode', 'near_me',
    'required_location', false
  ),
  (select item_cursor from first_discover_page
   order by (item_cursor->>'tier')::integer,
            (item_cursor->>'boost')::integer,
            (item_cursor->>'popularity')::bigint,
            (item_cursor->>'new')::integer,
            (item_cursor->>'engagement')::integer,
            (item_cursor->>'compatibility')::integer,
            (item_cursor->>'created')::bigint,
            (item_cursor->>'verified')::integer,
            item_cursor->>'id'
   limit 1),
  30
);

select is(
  (select count(*)::integer from second_discover_page),
  14,
  'the cursor returns the remaining profiles'
);
select ok(
  not exists (
    select 1 from first_discover_page first_page
    join second_discover_page second_page
      on first_page.item->>'id' = second_page.item->>'id'
  ),
  'cursor pages never overlap'
);

select is(
  (
    select count(*)::integer
    from public.discover_profiles_page(
      'Discover',
      jsonb_build_object(
        'genders', jsonb_build_array('Woman'),
        'minimum_age', 18,
        'maximum_age', 80,
        'verified_only', true,
        'location_mode', 'near_me',
        'required_location', false
      ),
      null,
      30
    )
  ),
  21,
  'verified-only filtering happens before LIMIT'
);

-- Full cohorts and small pages exercise a tie across a page boundary.
create temporary table verified_discovery_first on commit drop as
select * from public.discover_profiles_page('Discover',jsonb_build_object('genders',jsonb_build_array('Woman'),'minimum_age',18,'maximum_age',80,'distance_km',50,'location_mode','near_me','required_location',false),null,60)
with ordinality;
-- Keep the established page-size cap of 40; collect the final four on page 2.
create temporary table verified_discovery_cohort on commit drop as
select * from verified_discovery_first
union all
select item,item_cursor,has_more,ordinality+40 from public.discover_profiles_page('Discover',
jsonb_build_object('genders',jsonb_build_array('Woman'),'minimum_age',18,'maximum_age',80,'distance_km',50,'location_mode','near_me','required_location',false),
(select item_cursor from verified_discovery_first order by ordinality desc limit 1),40) with ordinality;
select is((select count(*)::integer from verified_discovery_cohort),44,'The verified tie-break neither adds nor removes candidates');
select ok(exists(select 1 from verified_discovery_cohort a join verified_discovery_cohort b
 on a.item_cursor-'id'-'verified'=b.item_cursor-'id'-'verified'
 where a.item->>'is_verified'='true' and b.item->>'is_verified'='false'),'Fixtures include verified/unverified profiles with every prior priority equal');
select ok(not exists(select 1 from verified_discovery_cohort a join verified_discovery_cohort b
 on a.item_cursor-'id'-'verified'=b.item_cursor-'id'-'verified'
 where a.item->>'is_verified'='false' and b.item->>'is_verified'='true' and a.ordinality<b.ordinality),'Verified profiles precede unverified profiles only within exact priority ties');
select ok(not exists(select 1 from (
 select array[(item_cursor->>'tier')::bigint,(item_cursor->>'boost')::bigint,(item_cursor->>'popularity')::bigint,
 (item_cursor->>'new')::bigint,(item_cursor->>'engagement')::bigint,(item_cursor->>'compatibility')::bigint,(item_cursor->>'created')::bigint] priorities,
 lag(array[(item_cursor->>'tier')::bigint,(item_cursor->>'boost')::bigint,(item_cursor->>'popularity')::bigint,
 (item_cursor->>'new')::bigint,(item_cursor->>'engagement')::bigint,(item_cursor->>'compatibility')::bigint,(item_cursor->>'created')::bigint]) over(order by ordinality) prior
 from verified_discovery_cohort) ranks where prior<priorities),'Tier, Boost, popularity, recency, engagement, compatibility and creation priorities remain unchanged');
select ok((select bool_and(item_cursor?'verified' and (item_cursor->>'verified')::integer=case when item->>'is_verified'='true' then 1 else 0 end) from verified_discovery_cohort),'New cursors contain the actual verified tie-break');
create function pg_temp.walk_discovery(legacy boolean) returns table(profile_id uuid,cursor_out jsonb,seq integer)
language plpgsql as $$
declare boundary jsonb; r record; more boolean; received integer; pages integer:=0;
begin
 seq:=0;
 boundary:=case when legacy then '{"tier":4,"boost":1,"popularity":9223372036854775807,"new":1,"engagement":2147483647,"compatibility":2147483647,"created":9223372036854775807,"id":"ffffffff-ffff-ffff-ffff-ffffffffffff"}'::jsonb else null end;
 loop
  received:=0; more:=false; pages:=pages+1;
  for r in select * from public.discover_profiles_page('Discover',jsonb_build_object('genders',jsonb_build_array('Woman'),'minimum_age',18,'maximum_age',80,'distance_km',50,'location_mode','near_me','required_location',false),boundary,3) loop
   profile_id:=(r.item->>'id')::uuid; cursor_out:=r.item_cursor; seq:=seq+1; received:=received+1;
   boundary:=r.item_cursor; more:=r.has_more; return next;
  end loop;
  exit when received=0 or not more;
  if pages>100 then raise exception 'Unstable discovery pagination'; end if;
 end loop;
end $$;
create temporary table new_cursor_walk on commit drop as select * from pg_temp.walk_discovery(false);
create temporary table legacy_cursor_walk on commit drop as select * from pg_temp.walk_discovery(true);
select is((select count(distinct profile_id)::integer from new_cursor_walk),44,'Small verified-order pages return the entire cohort without omissions');
select is((select count(*)::integer-count(distinct profile_id)::integer from new_cursor_walk),0,'Verified-order pages have no duplicate profile');
select is((select array_agg(profile_id order by seq) from new_cursor_walk),(select array_agg((item->>'id')::uuid order by ordinality) from verified_discovery_cohort),'Small pages reproduce the exact full-cohort ordering');
select is((select count(*)::integer from legacy_cursor_walk),44,'In-flight legacy cursors still return every candidate');
select is((select count(distinct profile_id)::integer from legacy_cursor_walk),44,'Legacy pages have no overlap');
select ok((select bool_and(not(cursor_out?'verified')) from legacy_cursor_walk),'Legacy chains retain the legacy protocol until the next fresh search');
select is((select array_agg(profile_id order by seq) from legacy_cursor_walk),
 (select array_agg((item->>'id')::uuid order by (item_cursor->>'tier')::integer desc,(item_cursor->>'boost')::integer desc,
 (item_cursor->>'popularity')::bigint desc,(item_cursor->>'new')::integer desc,(item_cursor->>'engagement')::integer desc,
 (item_cursor->>'compatibility')::integer desc,(item_cursor->>'created')::bigint desc,(item_cursor->>'id')::uuid desc) from verified_discovery_cohort),
 'Legacy chains preserve their original ordering rather than silently switching mid-pagination');

select * from finish();
rollback;
