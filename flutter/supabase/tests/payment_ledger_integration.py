#!/usr/bin/env python3
"""Run real migration/RPC/concurrency checks in an EMPTY isolated Postgres DB.

Requires an existing local Docker Postgres container. No network requests or
hosted Supabase credentials are used. Example:
  python3 supabase/tests/payment_ledger_integration.py --container ecocast-security-audit --database ecocast_payments_audit
The named database must be dedicated to this test; its public/auth schemas are
reset, then populated only with synthetic fixtures derived from repo migrations.
"""
import argparse
from concurrent.futures import ThreadPoolExecutor
import json
from pathlib import Path
import re
import subprocess
import threading

parser = argparse.ArgumentParser()
parser.add_argument('--container', required=True)
parser.add_argument('--database', required=True)
args = parser.parse_args()
if not args.database.startswith('ecocast_payments'):
    parser.error('Use a dedicated ecocast_payments* database')
root = Path(__file__).resolve().parents[1]
migrations = root / 'migrations'
command = ['docker', '--host=unix:///var/run/docker.sock', 'exec', '-i', args.container,
           'psql', '-X', '-qAt', '-U', 'postgres', '-d', args.database, '-v', 'ON_ERROR_STOP=1']

def sql(query):
    p = subprocess.run(command, input=query, text=True, capture_output=True)
    if p.returncode: raise RuntimeError(p.stderr)
    return p.stdout.strip()

def source(name):
    return (migrations / name).read_text()

def function(text, name):
    return re.search(r'CREATE OR REPLACE FUNCTION public\.' + name + r'\([\s\S]*?\n\$\$;', text).group()

def table(text, name):
    return re.search(r'CREATE TABLE IF NOT EXISTS public\.' + name + r' \([\s\S]*?\n\);', text).group()

baseline = source('20260803000000_legacy_schema_baseline.sql')
economy = source('20260804060000_connect_creator_economy.sql')
legacy = source('20260813000000_sprint9_wallet.sql')
setup = '''DROP SCHEMA IF EXISTS public CASCADE; DROP SCHEMA IF EXISTS auth CASCADE;
CREATE SCHEMA public; CREATE SCHEMA auth;
DO $$ BEGIN
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon; END IF;
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated; END IF;
 IF NOT EXISTS(SELECT FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role; END IF;
END $$;
GRANT USAGE ON SCHEMA public TO anon,authenticated,service_role;
CREATE TABLE auth.users(id uuid PRIMARY KEY);
CREATE FUNCTION auth.uid() RETURNS uuid LANGUAGE sql STABLE AS $$SELECT nullif(current_setting('request.jwt.claim.sub',true),'')::uuid$$;
GRANT USAGE ON SCHEMA auth TO authenticated;
'''
for name in ['users','coins','creator_wallets','wallet_transactions','withdrawals','platform_revenue','gift_transactions','gift_catalog','live_audio_rooms']:
    setup += table(baseline, name) + '\n'
setup += 'ALTER TABLE users ADD COLUMN email text, ADD COLUMN username text, ADD COLUMN full_name text, ADD COLUMN role text;\n'
setup += 'ALTER TABLE coins ADD COLUMN "Diamonds" integer NOT NULL DEFAULT 0;\n'
setup += 'ALTER TABLE coins ADD CHECK("Balance">=0);\n'
setup += 'ALTER TABLE creator_wallets ADD CHECK("AvailableBalance">=0), ADD CHECK("PendingBalance">=0);\n'
setup += table(economy, 'payout_methods') + '\n' + function(economy, 'ensure_wallet') + '\n'
setup += function(economy, 'is_admin') + '\n'
setup += 'ALTER TABLE live_audio_rooms ADD COLUMN "GiftsEnabled" boolean NOT NULL DEFAULT true;\n'
setup += source('20260826020000_harden_send_gift.sql')
setup += legacy[legacy.index('CREATE TABLE IF NOT EXISTS public.coin_purchases'):]
setup += function(legacy, 'request_withdrawal') + '\n'
setup += source('20260822000000_paystack_mobile_money.sql')
setup += source('20261109170229_harden_payment_settlement_and_withdrawal_retries.sql')
sql(setup)
uid = '11111111-1111-4111-8111-111111111111'
other = '22222222-2222-4222-8222-222222222222'
method = '33333333-3333-4333-8333-333333333333'
admin = '99999999-9999-4999-8999-999999999999'
sql(f"""INSERT INTO auth.users VALUES('{uid}'),('{other}'),('{admin}');
INSERT INTO users(id,email,username,full_name,role) VALUES('{uid}','payments@fixture.local','payment_fixture','Payments Fixture','creator'),('{other}','other@fixture.local','other_fixture','Other Fixture','creator'),('{admin}','admin@fixture.local','admin_fixture','Admin Fixture','admin');
SELECT set_config('request.jwt.claim.sub','{uid}',false); SELECT ensure_wallet();
INSERT INTO payout_methods("Id","UserId","Type","Name","Detail") VALUES('{method}','{uid}','bank','Fixture bank','Synthetic account');
UPDATE creator_wallets SET "AvailableBalance"=100 WHERE "CreatorId"='{uid}';""")

def rpc(name, *values):
    def literal(value):
        if value is None: return 'NULL'
        if isinstance(value, (int,float)): return str(value)
        return "'" + str(value).replace("'", "''") + "'"
    return json.loads(sql('SELECT '+name+'('+','.join(map(literal,values))+');').splitlines()[-1])

def expect(value, label):
    assert value, label
    print('PASS', label)

def record(provider, ref, coins=100, amount=1000, currency='GHS'):
    return rpc('record_payment_purchase', provider, ref, uid, coins, amount, currency)

def complete(provider, ref, amount=1000, currency='GHS', intent=None):
    return rpc('complete_payment_purchase', provider, ref, amount, currency, intent)

def balance(): return int(sql(f'''SELECT "Balance" FROM coins WHERE "UserId"='{uid}';'''))

def parallel(call, count=12):
    barrier = threading.Barrier(count)
    def execute(_):
        barrier.wait()
        return call()
    with ThreadPoolExecutor(max_workers=count) as pool:
        return list(pool.map(execute, range(count)))

expect(record('paystack','ps-first')['ok'], 'server quote recorded')
expect(not record('paystack','ps-first', coins=200)['ok'], 'reference cannot change coin amount')
expect(not record('paystack','ps-invalid',currency='NGN')['ok'], 'Ghana provider rejects NGN quote')
expect(not complete('stripe','ps-first')['ok'], 'provider mismatch rejected')
expect(not complete('paystack','ps-first',amount=0)['ok'], 'zero amount rejected')
expect(not complete('paystack','ps-first',amount=900)['ok'], 'underpayment rejected')
expect(not complete('paystack','ps-first',currency='NGN')['ok'], 'currency mismatch rejected')
expect(balance()==0, 'invalid settlements credit no coins')
results = parallel(lambda: complete('paystack','ps-first'))
expect(all(r['ok'] for r in results) and sum(not r.get('already',False) for r in results)==1, 'concurrent provider callbacks settle exactly once')
expect(balance()==100, 'concurrent completion grants one coin package')
expect(int(sql("SELECT count(*) FROM wallet_transactions WHERE \"Description\"='paystack:ps-first'"))==1, 'one top-up ledger entry')
results = parallel(lambda: rpc('refund_payment_purchase','paystack','ps-first','refund-1',250,'GHS'))
expect(all(r['ok'] for r in results) and balance()==75, 'concurrent partial refund reverses once')
expect(not rpc('refund_payment_purchase','paystack','ps-first','refund-1',500,'GHS')['ok'], 'refund id cannot change amount')
expect(not rpc('refund_payment_purchase','paystack','ps-first','refund-bad',900,'GHS')['ok'], 'excess refund rejected')
sql(f'''UPDATE coins SET "Balance"=0,"TotalSpent"=75 WHERE "UserId"='{uid}';''')
expect(rpc('refund_payment_purchase','paystack','ps-first','refund-2',750,'GHS')['ok'], 'refund after spent recorded')
expect(balance()==0 and int(sql(f'''SELECT "RefundDebt" FROM coins WHERE "UserId"='{uid}';'''))==75, 'spent refunded coins retained as debt')
expect(record('stripe','cs-next',100,1000,'USD')['ok'] and complete('stripe','cs-next',1000,'USD','pi-next')['ok'], 'Stripe settlement uses same atomic ledger')
expect(balance()==25 and int(sql(f'''SELECT "RefundDebt" FROM coins WHERE "UserId"='{uid}';'''))==0, 'new top-up repays refund debt before spendable credit')
expect(not complete('stripe','cs-next',1000,'USD','pi-other')['ok'], 'payment intent cannot be rebound')
expect(not rpc('record_verified_stripe_purchase','cs-next',uid,100,900,'USD','pi-next')['ok'], 'verified Stripe callback cannot change an existing quote')
before=balance()
sql(f"INSERT INTO coin_purchases(user_id,session_id,coin_amount,provider,status) VALUES('{uid}','cs-historic',20,'stripe','completed'); UPDATE coins SET \"Balance\"=\"Balance\"+20 WHERE \"UserId\"='{uid}';")
expect(rpc('record_verified_stripe_purchase','cs-historic',uid,20,2000,'USD','pi-historic')['ok'], 'historic Stripe quote comes from verified provider snapshot')
expect(complete('stripe','cs-historic',2000,'USD','pi-historic')['already'] and balance()==before+20, 'historic Stripe reconciliation never repeats its original credit')
expect(rpc('refund_payment_purchase','stripe','cs-historic','re-historic',1000,'USD')['ok'] and balance()==before+10, 'historic Stripe purchase supports a proportional refund')
sql(f"INSERT INTO coin_purchases(user_id,session_id,coin_amount,provider,status,refunded_at) VALUES('{uid}','cs-old-refund',20,'stripe','refunded',now());")
expect(rpc('record_verified_stripe_purchase','cs-old-refund',uid,20,2000,'USD','pi-old-refund')['already_refunded'], 'historic full Stripe refund remains fully reversed')
expect(rpc('refund_payment_purchase','stripe','cs-old-refund','re-old-redelivery',2000,'USD')['already'] and balance()==before+10, 'historic refund redelivery never reverses coins twice')
expect(rpc('record_verified_stripe_purchase','cs-pre-migration',uid,10,1000,'USD','pi-pre-migration')['ok'], 'paid pre-migration checkout can create its missing ledger')
expect(complete('stripe','cs-pre-migration',1000,'USD','pi-pre-migration')['ok'] and balance()==before+20, 'pre-migration checkout credits exactly once after verified recording')
sql(f'''UPDATE coins SET "Balance"=25 WHERE "UserId"='{uid}';''')
expect(record('paystack','ps-early')['ok'], 'early refund fixture')
expect(rpc('refund_payment_purchase','paystack','ps-early','refund-early',500,'GHS')['ok'], 'refund before completion retained')
expect(complete('paystack','ps-early')['ok'] and balance()==75, 'out of order settlement credits net coins')
expect(not rpc('record_payment_purchase','paystack','ps-first',other,100,1000,'GHS')['ok'], 'owner cannot change on replay')
expect(sql("SELECT has_function_privilege('authenticated','public.complete_payment_purchase(text,text,integer,text,text)','EXECUTE')")=='f', 'clients cannot settle payments')
expect(sql("SELECT has_function_privilege('authenticated','public.record_paystack_charge(uuid,integer,text,integer)','EXECUTE')")=='f', 'legacy credit path revoked')

def withdraw(request, amount=60, selected=method):
    query=f"SELECT set_config('request.jwt.claim.sub','{uid}',false); SET ROLE authenticated; SELECT request_wallet_withdrawal({amount},'{selected}','{request}');"
    return json.loads(sql(query).splitlines()[-1])
request='44444444-4444-4444-8444-444444444444'
expect(sql('SELECT count(*) FROM creator_payout_configuration')=='0', 'no guessed payout currency or redemption rate is seeded')
results=parallel(lambda: withdraw(request))
expect(all(r.get('reason')=='payouts_not_configured' for r in results), 'concurrent new withdrawals fail closed without a cash policy')
expect(sql(f'''SELECT "AvailableBalance"||':'||"PendingBalance" FROM creator_wallets WHERE "CreatorId"='{uid}';''')=='100:0', 'disabled withdrawals never reserve coin credits as cash')
expect(sql('SELECT count(*) FROM withdrawals')=='0', 'disabled withdrawals create no payout requests')
expect(sql("SELECT has_table_privilege('authenticated','creator_payout_configuration','INSERT')")=='f', 'app users cannot configure payout currency or value')
expect(sql("SELECT has_table_privilege('service_role','creator_payout_configuration','INSERT')")=='t', 'payout policy is owned by the service role')
sql("INSERT INTO creator_payout_configuration(payout_currency,currency_minor_units,minor_units_per_coin_credit) VALUES('ZZZ',2,123.45);")
expect(withdraw(request).get('reason')=='payouts_not_configured', 'a policy row alone cannot enable unreconciled cash payouts')
sql("UPDATE creator_payout_configuration SET legacy_reconciliation_version='synthetic-test-version';")
expect(withdraw(request).get('reason')=='payouts_not_configured', 'even a claimed reconciliation version cannot activate missing conversion code')

# An accepted pre-migration request is preserved exactly. Its retry returns the
# original record even while new cash payouts and approval are disabled.
legacy_id='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
sql(f'''INSERT INTO withdrawals("Id","CreatorId","WalletId","Amount","Status","Note","RequestId","PayoutMethodId")
 SELECT '{legacy_id}','{uid}',"Id",60,'pending','Synthetic legacy reserve','{request}','{method}' FROM creator_wallets WHERE "CreatorId"='{uid}';
 UPDATE creator_wallets SET "AvailableBalance"=40,"PendingBalance"=60 WHERE "CreatorId"='{uid}';''')
results=parallel(lambda: withdraw(request))
expect(all(r['ok'] and r.get('already') for r in results) and {r['id'] for r in results}=={legacy_id}, 'concurrent accepted-withdrawal retries preserve one legacy request')
expect(sql(f'''SELECT "AvailableBalance"||':'||"PendingBalance" FROM creator_wallets WHERE "CreatorId"='{uid}';''')=='40:60', 'accepted-request retries never debit credits again')
expect(not withdraw(request,61)['ok'], 'withdrawal retry cannot change amount')
expect(not withdraw(request,60,'66666666-6666-4666-8666-666666666666')['ok'], 'withdrawal retry cannot change its saved destination')
try:
    sql(f"SELECT set_config('request.jwt.claim.sub','{admin}',false); SET ROLE authenticated; SELECT approve_withdrawal('{legacy_id}',NULL);")
    raise AssertionError('Unreconciled withdrawal approval must fail')
except RuntimeError as error:
    expect('payouts_not_configured' in str(error), 'admin cannot approve unreconciled credits as cash')
expect(sql(f'''SELECT "Status" FROM withdrawals WHERE "Id"='{legacy_id}';''')=='pending', 'blocked approval preserves the original legacy request')
def reject():
    return json.loads(sql(f"SELECT set_config('request.jwt.claim.sub','{admin}',false); SET ROLE authenticated; SELECT reject_withdrawal('{legacy_id}',NULL);").splitlines()[-1])
results=parallel(reject)
expect(sum(r['ok'] for r in results)==1, 'concurrent admin rejection returns a legacy reserve exactly once')
expect(sql(f'''SELECT "AvailableBalance"||':'||"PendingBalance" FROM creator_wallets WHERE "CreatorId"='{uid}';''')=='100:0', 'rejection conserves the original reserved earning credits')

# Execute the existing authoritative gift RPC, rather than mirroring its math.
room='bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb'
gift='cccccccc-cccc-4ccc-8ccc-cccccccccccc'
sql(f'''SELECT set_config('request.jwt.claim.sub','{other}',false); SELECT ensure_wallet();
 UPDATE coins SET "Balance"=500 WHERE "UserId"='{uid}';
 INSERT INTO gift_catalog("Id","Name","Description","Icon","Animation","CoinCost","Rarity","Category","Status")
 VALUES('{gift}','Synthetic gift','Fixture','star','none',500,'common','fixture','active');
 INSERT INTO live_audio_rooms("Id","HostCreatorId","Title","Category","Language","Status")
 VALUES('{room}','{other}','Synthetic room','fixture','en','live');''')
sent=json.loads(sql(f"SELECT set_config('request.jwt.claim.sub','{uid}',false); SET ROLE authenticated; SELECT send_gift('{room}','{gift}',1);").splitlines()[-1])
expect(sent['ok'] and sent['creator_share']==350, '500-coin gift retains its 350-credit creator attribution')
expect(sql(f'''SELECT "CreatorShare"||':'||"PlatformShare" FROM gift_transactions WHERE "GiftId"='{gift}';''')=='350.00:150.00', 'gift attribution preserves 70/30 coin units without declaring a cash value')
snapshot=json.loads(sql(f"SELECT set_config('request.jwt.claim.sub','{other}',false); SET ROLE authenticated; SELECT get_wallet_snapshot();").splitlines()[-1])
expect(snapshot['available']==350 and snapshot['earnings_unit']=='coin_credits' and snapshot['currency'] is None, 'wallet snapshot explicitly identifies credits and no cash currency')
expect(snapshot['payouts_enabled'] is False and snapshot['payout_policy_status']=='activation_required', 'wallet snapshot keeps payouts disabled even when a policy row is present')
print('All payment PostgreSQL integration checks passed.')
