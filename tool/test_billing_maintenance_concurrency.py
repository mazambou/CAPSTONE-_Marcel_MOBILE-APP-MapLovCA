"""Exercise real concurrent SQL only on a dedicated local Docker test database."""
import argparse
import concurrent.futures
import hashlib
import json
import subprocess
import uuid
from datetime import datetime, timezone

parser = argparse.ArgumentParser()
parser.add_argument('--database', required=True)
parser.add_argument('--container', default='supabase_db_CAPSTONE-_Marcel_MOBILE-APP-MapLovCA')
args = parser.parse_args()
if not args.database.startswith('maplov_google_billing_') or not args.database.replace('_', '').isalnum():
    parser.error('An isolated maplov_google_billing_* database is required')

def query(sql):
    return subprocess.run(['docker', 'exec', args.container, 'psql', '-U', 'supabase_admin',
        '-d', args.database, '-At', '-v', 'ON_ERROR_STOP=1', '-c', sql], capture_output=True, text=True)

def require(sql):
    result = query(sql)
    if result.returncode:
        raise RuntimeError(result.stderr)
    return result.stdout.strip().splitlines()[-1]

owner = str(uuid.uuid4())
service = "select set_config('request.jwt.claims','{\"role\":\"service_role\"}',false);"
member = "select set_config('request.jwt.claims','" + json.dumps({'role': 'authenticated', 'sub': owner}) + "',false);"
require(service + f"""insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,
    raw_app_meta_data,raw_user_meta_data,created_at,updated_at) values(
    '00000000-0000-0000-0000-000000000000','{owner}','authenticated','authenticated',
    'monthly-concurrency-{owner}@maplov.test','',now(),'{{}}',
    '{{"first_name":"Concurrent monthly fixture","date_of_birth":"1990-01-01"}}',now(),now());
    insert into public.subscriptions(user_id,tier,provider,status,current_period_start,current_period_end,is_current)
    values('{owner}','platinum','manual','active',now(),now()+interval '1 year',true);""")
with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
    results = list(pool.map(lambda _: query(service + 'select public.allocate_platinum_monthly_benefits();'), range(16)))
assert all(result.returncode == 0 for result in results), 'Concurrent allocation failed'
assert require(f"select count(*)||':'||max(super_likes_remaining) from private.platinum_monthly_allocations where user_id='{owner}';") == '1:30'
assert require(f"select super_likes_balance from public.user_consumable_balances where user_id='{owner}';") == '30'
print('PASS: 16 simultaneous workers -> one monthly grant, four Boosts and thirty Super Likes')

# Verified RTDN-shaped receipt application races with the monthly worker.
rtdn = dict(kind='subscription',token='monthly-rtdn-'+str(uuid.uuid4()),productId='maplov_platinum',
    basePlanId='platinum-yearly',tier='platinum',status='active',environment='sandbox',
    verifiedAt=datetime.now(timezone.utc).isoformat(),periodStart=datetime.now(timezone.utc).isoformat(),
    periodEnd=datetime(datetime.now(timezone.utc).year+1,12,1,tzinfo=timezone.utc).isoformat(),
    orderId='GPA.local.rtdn.'+str(uuid.uuid4()),quantity=1,refundedQuantity=0,
    autoRenewEnabled=True,obfuscatedAccountId=hashlib.sha256(owner.encode()).hexdigest(),needsFinalization='none')
rtdn_json=json.dumps(rtdn).replace("'", "''")
rtdn_sql=service+f"select public.apply_google_play_purchase('{rtdn_json}'::jsonb,'{owner}',true,false,'monthly-concurrency-{owner}@maplov.test');"
with concurrent.futures.ThreadPoolExecutor(max_workers=16) as pool:
    raced=list(pool.map(lambda i: query(rtdn_sql if i%2 else service+'select public.allocate_platinum_monthly_benefits();'),range(16)))
assert all(r.returncode==0 for r in raced), 'RTDN/Cron race failed'
assert require(f"select count(*) from private.platinum_monthly_allocations where user_id='{owner}';")=='1'
assert require(f"select super_likes_balance from public.user_consumable_balances where user_id='{owner}';")=='30'
print('PASS: 16 concurrent Cron/verified RTDN applications -> one monthly lot without duplicate credits')

request_id = str(uuid.uuid4())
with concurrent.futures.ThreadPoolExecutor(max_workers=12) as pool:
    results = list(pool.map(lambda _: query(member + f"select public.activate_my_platinum_boost('{request_id}');"), range(12)))
assert all(result.returncode == 0 for result in results), 'Concurrent idempotent activation failed'
assert len({result.stdout.strip().splitlines()[-1] for result in results}) == 1
assert require(f"select boosts_remaining from private.platinum_monthly_allocations where user_id='{owner}';") == '3'
print('PASS: 12 simultaneous same-request activations -> one 30-minute Boost')

snapshot = dict(kind='one_time',token='monthly-mixed-mock-'+str(uuid.uuid4()),productId='boost_30min',
    purchaseOptionId='boost-30min',status='active',environment='sandbox',
    verifiedAt=datetime.now(timezone.utc).isoformat(),periodStart=datetime.now(timezone.utc).isoformat(),
    orderId='monthly-mixed-order-'+str(uuid.uuid4()),quantity=1,refundedQuantity=0,
    obfuscatedAccountId=hashlib.sha256(owner.encode()).hexdigest(),needsFinalization='none')
encoded = json.dumps(snapshot).replace("'", "''")
commands = [service+f"select public.apply_google_play_purchase('{encoded}'::jsonb,'{owner}',true,false,'monthly-concurrency-{owner}@maplov.test');",
    member+f"select public.activate_my_platinum_boost('{uuid.uuid4()}');"]
with concurrent.futures.ThreadPoolExecutor(max_workers=2) as pool:
    mixed = list(pool.map(query, commands))
assert all(result.returncode == 0 for result in mixed), 'Mixed paid/included Boost activation failed'
assert require(f"select count(*) from (select starts_at,lag(expires_at) over(order by starts_at) as previous_end from public.payment_entitlements where user_id='{owner}' and entitlement_kind='boost') slots where previous_end>starts_at;") == '0'
print('PASS: simultaneous purchased and included Boosts stack without overlapping or replacing each other')

with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
    results = list(pool.map(lambda _: query(member + f"select public.activate_my_platinum_boost('{uuid.uuid4()}');"), range(8)))
assert sum(result.returncode == 0 for result in results) == 2
assert require(f"select boosts_remaining from private.platinum_monthly_allocations where user_id='{owner}';") == '0'
assert require(f"select count(*) from private.platinum_boost_activations where user_id='{owner}';") == '4'
print('PASS: concurrent distinct activations cannot spend more than four monthly Boosts')
print('Fabricated fixtures retained only in the dedicated local test database')
