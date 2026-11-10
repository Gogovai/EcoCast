import { assertPaidCharge, hmacSha512Hex, mobileMoneyPrice, positiveInteger, priceMinor, providerId, verifyPaystackSignature } from './payment_validation.ts';
function assert(value: unknown, message = 'Assertion failed'): asserts value { if (!value) throw new Error(message); }
function rejects(call: () => unknown) { let rejected = false; try { call(); } catch { rejected = true; } assert(rejected, 'Expected rejection'); }
Deno.test('Ghana mobile money requires explicit native GHS price and has no guessed FX fallback', () => {
  assert(mobileMoneyPrice('GH', { currency: 'GHS', price: '145.00' }) === 14500);
  rejects(() => mobileMoneyPrice('NG', { currency: 'NGN', price: 13500 }));
  rejects(() => mobileMoneyPrice('GH', { currency: 'NGN', price: 13500 }));
  rejects(() => mobileMoneyPrice('GH', null));
  rejects(() => mobileMoneyPrice('GH', { currency: 'GHS', price: NaN }));
});
Deno.test('integer/currency validation does not round an invalid charge into a valid quote', () => {
  for (const value of [null, 0, -1, 2.5, NaN, Infinity, 2147483648]) rejects(() => positiveInteger(value, 'coins'));
  assert(priceMinor('9.99', 'USD') === 999);
  assert(priceMinor(100, 'JPY') === 100);
  assert(priceMinor(36800, 'UGX') === 3680000);
  rejects(() => priceMinor(1.5, 'UGX'));
  rejects(() => priceMinor(1.001, 'GHS'));
  rejects(() => priceMinor(1, 'unknown'));
});
Deno.test('provider success requires exact reference, amount and currency', () => {
  const purchase = { session_id: 'test-ref', amount_cents: 14500, currency: 'GHS' };
  const charge = { reference: 'test-ref', amount: 14500, currency: 'GHS', status: 'success' };
  assertPaidCharge(charge, purchase);
  for (const change of [{ amount: 0 }, { amount: 14000 }, { currency: 'NGN' }, { reference: 'other' }, { status: 'pending' }]) rejects(() => assertPaidCharge({ ...charge, ...change }, purchase));
});
Deno.test('Paystack transaction/refund IDs retain their range without relaxing monetary limits', () => {
  assert(providerId(5000000001, 'transaction') === '5000000001');
  assert(providerId('9007199254740993', 'refund') === '9007199254740993');
  for (const value of [0, -1, true, 1.5, Number.MAX_SAFE_INTEGER + 1, '../refund']) rejects(() => providerId(value, 'provider id'));
  rejects(() => positiveInteger(5000000001, 'amount'));
});
Deno.test('Paystack legacy signature uses the API secret and detects body tampering', async () => {
  const payload = '{"event":"charge.success"}';
  const signature = await hmacSha512Hex(payload, 'api-test-key');
  const headers = new Headers({ 'x-paystack-signature': signature });
  assert(await verifyPaystackSignature(payload, headers, 'api-test-key', ''));
  assert(!await verifyPaystackSignature(payload + ' ', headers, 'api-test-key', ''));
  assert(!await verifyPaystackSignature(payload, headers, 'wrong', ''));
  assert(!await verifyPaystackSignature(payload, headers, 'api-test-key', 'whsec_configured'));
});
Deno.test('Paystack timestamped signature supports rotation and rejects replay/downgrade/duplicate timestamps', async () => {
  const payload = '{"event":"charge.success"}';
  const now = 1794243600;
  const digest = await hmacSha512Hex(`${now}.${payload}`, 'whsec_test');
  const header = `t=${now},v1=whk_old:${'0'.repeat(128)},v1=whk_current:${digest}`;
  assert(await verifyPaystackSignature(payload, new Headers({ 'paystack-signature': header }), 'api', 'whsec_test', now));
  assert(!await verifyPaystackSignature(payload, new Headers({ 'paystack-signature': header }), 'api', 'whsec_test', now + 301));
  assert(!await verifyPaystackSignature(payload, new Headers({ 'paystack-signature': header + `,t=${now}` }), 'api', 'whsec_test', now));
  assert(!await verifyPaystackSignature(payload, new Headers({ 'paystack-signature': 'invalid', 'x-paystack-signature': await hmacSha512Hex(payload, 'api') }), 'api', 'whsec_test', now));
});
