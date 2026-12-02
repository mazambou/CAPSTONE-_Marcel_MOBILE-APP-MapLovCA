begin;
create extension if not exists pgtap with schema extensions;
select no_plan();
select is((select count(*)::integer from public.profiles p where p.status<>'deleted'
  and not exists(select 1 from public.garden_albums a where a.owner_id=p.id)),0,
  'Migration backfills all existing non-deleted accounts without albums');
select set_config('request.jwt.claims','{"role":"service_role"}',true);
insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
values('00000000-0000-0000-0000-000000000000','00000000-0000-4000-8000-000000009501',
  'authenticated','authenticated','default-garden@maplov.test','',now(),'{}',
  '{"first_name":"Default garden fixture","date_of_birth":"1990-01-01"}',now(),now());
select is((select count(*)::integer from public.garden_albums where owner_id='00000000-0000-4000-8000-000000009501'),1,
  'Auth signup creates one real default private album');
select is((select title from public.garden_albums where owner_id='00000000-0000-4000-8000-000000009501'),'Secret album',
  'The default album has the expected title');
select is((select count(*)::integer from public.garden_photos where owner_id='00000000-0000-4000-8000-000000009501'),0,
  'A new account starts with zero private photos');
select private.ensure_default_secret_album('00000000-0000-4000-8000-000000009501');
select is((select count(*)::integer from public.garden_albums where owner_id='00000000-0000-4000-8000-000000009501'),1,
  'Repeated initialization cannot create duplicate albums');

-- Existing populated and renamed albums must survive without an extra album.
update public.garden_albums set title='Personal memories' where owner_id='00000000-0000-4000-8000-000000009501';
insert into public.garden_photos(album_id,owner_id,storage_path,display_order)
select id,owner_id,'default-album-fixture/private.jpg',0 from public.garden_albums where owner_id='00000000-0000-4000-8000-000000009501';
select private.ensure_default_secret_album('00000000-0000-4000-8000-000000009501');
select is((select title from public.garden_albums where owner_id='00000000-0000-4000-8000-000000009501'),'Personal memories',
  'An existing album is preserved without renaming or duplication');
select is((select count(*)::integer from public.garden_photos where owner_id='00000000-0000-4000-8000-000000009501'),1,
  'Existing private photos are preserved');

delete from public.garden_albums where owner_id='00000000-0000-4000-8000-000000009501';
select private.ensure_default_secret_album('00000000-0000-4000-8000-000000009501');
select is((select count(*)::integer from public.garden_albums where owner_id='00000000-0000-4000-8000-000000009501'),1,
  'Backfill initialization gives an existing account with no albums one empty album');
select is((select count(*)::integer from public.garden_photos where owner_id='00000000-0000-4000-8000-000000009501'),0,
  'Backfill never invents or copies private photos');
update public.profiles set status='deleted' where id='00000000-0000-4000-8000-000000009501';
delete from public.garden_albums where owner_id='00000000-0000-4000-8000-000000009501';
select private.ensure_default_secret_album('00000000-0000-4000-8000-000000009501');
select is((select count(*)::integer from public.garden_albums where owner_id='00000000-0000-4000-8000-000000009501'),0,
  'Deleted accounts are not recreated by the backfill');
select ok(not has_function_privilege('authenticated','private.ensure_default_secret_album(uuid)','EXECUTE'),
  'Clients cannot initialize another account garden through a callable helper');
select ok(not has_function_privilege('anon','private.initialize_profile_secret_garden()','EXECUTE'),
  'The signup trigger function is not exposed anonymously');
select set_config('request.jwt.claims','{}',true);
select lives_ok($$insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,
  raw_app_meta_data,raw_user_meta_data,created_at,updated_at)
  values('00000000-0000-0000-0000-000000000000','00000000-0000-4000-8000-000000009502',
  'authenticated','authenticated','default-garden-signup@maplov.test','',now(),'{}',
  '{"first_name":"Signup fixture","date_of_birth":"1990-01-01"}',now(),now())$$,
  'A normal Auth signup without a service-role claim still succeeds');
select is((select count(*)::integer from public.garden_albums where owner_id='00000000-0000-4000-8000-000000009502'),1,
  'The normal signup also receives its empty default album');
select * from finish();
rollback;
