-- MANUAL TEMPLATE ONLY. Not a migration; never executed automatically.
-- Run only after authorization, in the isolated test project first.
-- Explicit session opt-in is mandatory and credentials stay in Vault.
begin;
do $$ begin
  if current_setting('maplov.authorize_billing_schedule',true) is distinct from 'yes' then
    raise exception 'Billing schedule installation requires explicit authorization';
  end if;
  if not exists(select 1 from vault.decrypted_secrets where name='maplov_billing_maintenance_url')
    or not exists(select 1 from vault.decrypted_secrets where name='maplov_billing_service_role') then
    raise exception 'Configure the isolated endpoint and server bearer in Vault first';
  end if;
end $$;
select cron.schedule('maplov-billing-maintenance','*/5 * * * *', $job$
  select net.http_post(
    url:=(select decrypted_secret from vault.decrypted_secrets where name='maplov_billing_maintenance_url'),
    headers:=jsonb_build_object('Content-Type','application/json','Authorization','Bearer '||
      (select decrypted_secret from vault.decrypted_secrets where name='maplov_billing_service_role')),
    body:='{"task":"all"}'::jsonb,timeout_milliseconds:=120000
  );
$job$);
commit;
