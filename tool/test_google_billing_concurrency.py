"""Local Docker SQL concurrency test. Uses only fabricated accounts/receipts.

It deliberately refuses databases outside the dedicated test namespace and
never connects to the linked Supabase project. Fixtures remain in that isolated
test database; no existing user data is deleted.
"""
import argparse
import concurrent.futures
import hashlib
import json
import subprocess
import uuid
from datetime import datetime, timezone


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--database', required=True)
    parser.add_argument('--container', default='supabase_db_CAPSTONE-_Marcel_MOBILE-APP-MapLovCA')
    args = parser.parse_args()
    if not args.database.startswith('maplov_google_billing_') or not args.database.replace('_', '').isalnum():
        parser.error('Only an isolated maplov_google_billing_* database is allowed')

    def query(sql):
        return subprocess.run(['docker', 'exec', args.container, 'psql', '-U', 'supabase_admin',
            '-d', args.database, '-At', '-v', 'ON_ERROR_STOP=1', '-c', sql], text=True, capture_output=True)

    owner, other = str(uuid.uuid4()), str(uuid.uuid4())
    token = 'concurrency-mock-' + str(uuid.uuid4())
    seed = "select set_config('request.jwt.claims','{\"role\":\"service_role\"}',false);"
    for user_id in [owner, other]:
        seed += f"""insert into auth.users(instance_id,id,aud,role,email,encrypted_password,email_confirmed_at,
          raw_app_meta_data,raw_user_meta_data,created_at,updated_at) values(
          '00000000-0000-0000-0000-000000000000','{user_id}','authenticated','authenticated',
          'concurrency-{user_id}@maplov.test','',now(),'{{}}',
          '{{"first_name":"Concurrency fixture","date_of_birth":"1990-01-01"}}',now(),now());"""
    seeded = query(seed)
    if seeded.returncode:
        raise RuntimeError('Could not initialize local fixture: ' + seeded.stderr)
    snapshot = dict(kind='one_time', token=token, productId='super_likes_5', purchaseOptionId='super-likes-5',
        status='active', environment='sandbox', verifiedAt=datetime.now(timezone.utc).isoformat(),
        periodStart=datetime.now(timezone.utc).isoformat(), orderId='mock-order-' + token,
        obfuscatedAccountId=hashlib.sha256(owner.encode()).hexdigest(), quantity=1, refundedQuantity=0,
        needsFinalization='consume')
    literal = json.dumps(snapshot).replace("'", "''")

    def apply(user_id):
        return query("select set_config('request.jwt.claims','{\"role\":\"service_role\"}',false);"
            f"select public.apply_google_play_purchase('{literal}'::jsonb,'{user_id}',true,false,'concurrency-{user_id}@maplov.test');")

    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        results = list(pool.map(apply, [owner] * 16))
    if any(result.returncode for result in results):
        raise AssertionError('At least one same-owner retry failed')
    verified = query(f"select count(*)||':'||(select super_likes_balance from public.user_consumable_balances where user_id='{owner}') "
        f"from public.one_time_purchases where user_id='{owner}' and provider='google';")
    if verified.returncode or verified.stdout.strip() != '1:5':
        raise AssertionError('Concurrent retries did not produce exactly one purchase and five credits')
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        attacks = list(pool.map(apply, [other] * 8))
    if any(result.returncode == 0 for result in attacks):
        raise AssertionError('A cross-account replay was accepted')
    print('PASS: 16 simultaneous same-token retries -> one purchase, five credits')
    print('PASS: 8 simultaneous cross-account claims rejected')
    print('Mock fixtures retained only in the isolated local test database')


if __name__ == '__main__':
    main()
