// Exercises actual Edge handlers + SDK HTTP boundaries. All outbound requests
// are intercepted, and unknown hosts/routes fail the test.
import { hmacSha512Hex } from './payment_validation.ts';
function assert(value: unknown, message = 'Assertion failed'): asserts value { if (!value) throw new Error(message); }
Deno.env.set('SUPABASE_URL', 'https://payments-fixture.supabase.co');
Deno.env.set('SUPABASE_SERVICE_ROLE_KEY', 'fixture-service-key');
Deno.env.set('SUPABASE_ANON_KEY', 'fixture-anon-key');
Deno.env.set('PAYSTACK_SECRET_KEY', 'fixture-paystack-key');
Deno.env.set('STRIPE_SECRET_KEY', 'sk_test_fixture');
Deno.env.set('STRIPE_WEBHOOK_SECRET', 'whsec_fixture');
Deno.env.delete('PAYSTACK_WEBHOOK_SECRET');
const originalFetch = globalThis.fetch;
let requestRoute: (url: URL, init?: RequestInit) => Promise<Response>;
globalThis.fetch = (input, init) => requestRoute(new URL(input instanceof Request ? input.url : String(input)), init);
const { handler: mobile } = await import('../mobile-money-checkout/index.ts');
const { handler: stripe } = await import('../stripe-checkout/index.ts');
const user = { id: '11111111-1111-4111-8111-111111111111', email: 'fixture@example.test', aud: 'authenticated', role: 'authenticated' };
let calls: string[];
let reference: string;
let state: string;
let settleError: boolean;
let chargedAmount: number;
let currency: string;
let quoteError: boolean;
let foreignOwner: boolean;
let legacyQuote: boolean;
const ok = (data: unknown, status = 200) => Promise.resolve(Response.json(data, { status }));
function setup() {
  calls = []; reference = 'ecocast-fixture'; state = 'pending'; settleError = false; chargedAmount = 14500; currency = 'GHS'; quoteError = false; foreignOwner = false; legacyQuote = false;
  requestRoute = (url, init) => {
    const body = init?.body ? JSON.parse(String(init.body)) : {};
    if (url.hostname === 'payments-fixture.supabase.co') {
      if (url.pathname === '/auth/v1/user') return ok(user);
      if (url.pathname === '/rest/v1/coin_packages') return ok({ Id: 'package-fixture', PriceAmount: 145 });
      if (url.pathname === '/rest/v1/coin_package_prices') return ok({ price: 145, currency });
      if (url.pathname === '/rest/v1/coin_purchases') return ok({ session_id: reference, user_id: foreignOwner ? 'other-owner' : user.id, provider: 'paystack', coin_amount: 100, amount_cents: legacyQuote ? 0 : 14500, currency: legacyQuote ? null : 'GHS', status: state });
      if (url.pathname === '/rest/v1/rpc/record_payment_purchase') {
        calls.push('record'); reference = body.p_reference;
        assert(body.p_amount_cents === 14500);
        return ok({ ok: !quoteError, reason: quoteError ? 'test-ledger-unavailable' : undefined });
      }
      if (url.pathname === '/rest/v1/rpc/complete_payment_purchase') {
        calls.push('settle');
        if (settleError) return ok({ message: 'fixture database unavailable' }, 503);
        return ok({ ok: true, credited: true });
      }
      if (url.pathname === '/rest/v1/rpc/record_verified_stripe_purchase') {
        calls.push('verified-record');
        assert(body.p_user_id === user.id && body.p_coin_amount === 100);
        return ok({ ok: !quoteError && body.p_amount_cents === 14500 && body.p_currency === 'GHS', already_refunded: state === 'refunded' });
      }
      if (url.pathname === '/rest/v1/rpc/refund_payment_purchase') {
        calls.push('refund');
        assert(['re_fixture', '5000000002'].includes(body.p_refund_id) && body.p_amount_cents === 5000 && body.p_currency === 'GHS');
        return ok({ ok: !settleError });
      }
    }
    if (url.hostname === 'api.paystack.co') {
      if (url.pathname === '/charge') { calls.push('charge'); assert(calls.includes('record')); assert(body.reference === reference); assert(body.currency === 'GHS'); return ok({ status: true, data: { reference, status: 'pay_offline' } }); }
      if (url.pathname === `/transaction/verify/${reference}`) { calls.push('verify'); return ok({ status: true, data: { reference, status: 'success', amount: chargedAmount, currency } }); }
      if (url.pathname === '/refund/5000000002') { calls.push('verify-paystack-refund'); return ok({ status: true, data: { status: 'processed', amount: 5000, currency: 'GHS', transaction: { id: 5000000001 } } }); }
      if (url.pathname === '/transaction/5000000001') { calls.push('verify-paystack-transaction'); return ok({ status: true, data: { reference } }); }
    }
    if (url.hostname === 'api.stripe.com') {
      if (url.pathname === '/v1/checkout/sessions') return ok({ id: 'cs_fixture', url: 'https://checkout.stripe.com/c/pay_fixture' });
      if (url.pathname === '/v1/checkout/sessions/cs_fixture') {
        calls.push('verify-stripe');
        return ok({ id: 'cs_fixture', client_reference_id: user.id, payment_status: 'paid', amount_total: chargedAmount, currency,
          metadata: { mode: 'coins', coins: '100' }, payment_intent: 'pi_fixture' });
      }
      if (url.pathname === '/v1/refunds') {
        calls.push('verify-refunds');
        assert(url.searchParams.get('charge') === 'ch_fixture');
        return ok({ object: 'list', has_more: false, data: [{ id: 're_fixture', status: 'succeeded', amount: 5000, currency: 'ghs' }] });
      }
    }
    throw new Error(`Unexpected outbound request: ${url}`);
  };
}
function app(body: unknown) { return new Request('https://edge-fixture.test', { method: 'POST', headers: { authorization: 'Bearer fixture-jwt', 'content-type': 'application/json' }, body: JSON.stringify(body) }); }
async function stripeEvent(type: string, object: unknown) {
  const payload = JSON.stringify({ id: 'evt_fixture', type, data: { object } });
  const timestamp = Math.floor(Date.now() / 1000);
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode('whsec_fixture'), { name: 'HMAC', hash: 'SHA-256' }, false, ['sign']);
  const signature = [...new Uint8Array(await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(`${timestamp}.${payload}`)))].map((byte) => byte.toString(16).padStart(2, '0')).join('');
  return new Request('https://edge-fixture.test', { method: 'POST', headers: { 'stripe-signature': `t=${timestamp},v1=${signature}` }, body: payload });
}
function session(status = 'paid') { return { id: 'cs_fixture', client_reference_id: user.id, payment_status: status, metadata: { mode: 'coins', coins: '100' } }; }
Deno.test('Paystack records quote before initiating any charge', async () => {
  setup();
  const response = await mobile(app({ mode: 'coins', coins: 100, provider: 'mtn', phone: '+233241234567', country_code: 'GH', request_id: '44444444-4444-4444-8444-444444444444' }));
  const body = await response.json();
  assert(response.status === 200 && body.reference.startsWith('ecocast-'));
  assert(calls.join(',') === 'record,charge');
});
Deno.test('Paystack never charges if pending ledger write fails', async () => {
  setup(); quoteError = true;
  const response = await mobile(app({ mode: 'coins', coins: 100, provider: 'mtn', phone: '+233241234567', country_code: 'GH', request_id: '44444444-4444-4444-8444-444444444444' }));
  assert(response.status === 400 && !calls.includes('charge'));
});
Deno.test('Paystack charge timeout preserves the recorded reference for reconciliation', async () => {
  setup();
  const route = requestRoute;
  requestRoute = (url, init) => { if (url.pathname === '/charge') { calls.push('charge-timeout'); throw new Error('Provider timeout'); } return route(url, init); };
  const response = await mobile(app({ mode: 'coins', coins: 100, provider: 'mtn', phone: '+233241234567', country_code: 'GH', request_id: '44444444-4444-4444-8444-444444444444' }));
  const body = await response.json();
  assert(response.status === 200 && body.reference === reference && body.status === 'pending');
  assert(calls.join(',') === 'record,charge-timeout');
});
Deno.test('Paystack rejects NGN pricing rather than silently billing it as GHS', async () => {
  setup(); currency = 'NGN';
  const response = await mobile(app({ mode: 'coins', coins: 100, provider: 'mtn', phone: '+233241234567', country_code: 'GH', request_id: '44444444-4444-4444-8444-444444444444' }));
  assert(response.status === 400 && calls.length === 0);
});
Deno.test('Paystack status succeeds only after verified ledger completion', async () => {
  setup();
  const response = await mobile(app({ mode: 'status', reference }));
  const body = await response.json();
  assert(response.status === 200 && body.status === 'success' && body.credited === true);
  assert(calls.join(',') === 'verify,settle');
});
Deno.test('Provider success plus ledger failure never announces coins arrived', async () => {
  setup(); settleError = true;
  const response = await mobile(app({ mode: 'status', reference }));
  const body = await response.json();
  assert(response.status !== 200 && body.status !== 'success' && body.credited !== true);
});
Deno.test('Provider amount or currency mismatch never calls settlement', async () => {
  for (const mismatch of ['amount', 'currency']) {
    setup(); if (mismatch === 'amount') chargedAmount = 14000; else currency = 'NGN';
    const response = await mobile(app({ mode: 'status', reference }));
    assert(response.status === 400 && !calls.includes('settle'));
  }
});
Deno.test('A different user cannot poll a payment reference', async () => {
  setup(); foreignOwner = true;
  const response = await mobile(app({ mode: 'status', reference }));
  assert(response.status === 404 && calls.length === 0);
});
Deno.test('Forged Paystack webhook makes no provider or ledger request', async () => {
  setup();
  const response = await mobile(new Request('https://edge-fixture.test', { method: 'POST', headers: { 'x-paystack-signature': '0'.repeat(128) }, body: '{"event":"charge.success"}' }));
  assert(response.status === 401 && calls.length === 0);
});
Deno.test('Valid Paystack webhook still verifies payment and propagates ledger failure for retries', async () => {
  setup(); settleError = true;
  const payload = JSON.stringify({ event: 'charge.success', data: { reference, amount: 1 } });
  const response = await mobile(new Request('https://edge-fixture.test', { method: 'POST', headers: { 'x-paystack-signature': await hmacSha512Hex(payload, 'fixture-paystack-key') }, body: payload }));
  assert(response.status === 500 && calls.join(',') === 'verify,settle');
});
Deno.test('Paystack signed refund verifies large provider IDs and exact partial amount', async () => {
  setup();
  const payload = JSON.stringify({ event: 'refund.processed', data: { id: 5000000002, amount: 1 } });
  const response = await mobile(new Request('https://edge-fixture.test', { method: 'POST', headers: { 'x-paystack-signature': await hmacSha512Hex(payload, 'fixture-paystack-key') }, body: payload }));
  assert(response.status === 200 && calls.join(',') === 'verify-paystack-refund,verify-paystack-transaction,refund');
});
Deno.test('Stripe checkout stores authoritative amount and currency before returning browser URL', async () => {
  setup();
  const route = requestRoute;
  requestRoute = (url, init) => {
    if (url.hostname === 'api.stripe.com') {
      calls.push('stripe');
      const body = new URLSearchParams(String(init?.body));
      assert(body.get('line_items[0][price_data][unit_amount]') === '14500');
      assert(body.get('line_items[0][price_data][currency]') === 'ghs');
      return ok({ id: 'cs_fixture', url: 'https://checkout.stripe.com/c/pay_fixture' });
    }
    return route(url, init);
  };
  const response = await stripe(app({ mode: 'coins', coins: 100, amount_cents: 14500, country_code: 'GH' }));
  assert(response.status === 200 && (await response.json()).url.startsWith('https://checkout.stripe.com/'));
  assert(calls.join(',') === 'stripe,record');
});
Deno.test('Stripe stale client quote is rejected before checkout creation', async () => {
  setup();
  const response = await stripe(app({ mode: 'coins', coins: 100, amount_cents: 1, country_code: 'GH' }));
  assert(response.status === 400 && calls.length === 0);
});
Deno.test('Forged Stripe webhook makes no provider or ledger request', async () => {
  setup();
  const response = await stripe(new Request('https://edge-fixture.test', { method: 'POST', headers: { 'stripe-signature': `t=${Math.floor(Date.now() / 1000)},v1=${'0'.repeat(64)}` }, body: '{}' }));
  assert(response.status === 400 && calls.length === 0);
});
Deno.test('Stripe unpaid checkout completion does not grant coins', async () => {
  setup();
  const response = await stripe(await stripeEvent('checkout.session.completed', session('unpaid')));
  assert(response.status === 200 && calls.length === 0);
});
Deno.test('Stripe asynchronous paid session is retrieved and bound before the ledger grants coins', async () => {
  setup();
  const response = await stripe(await stripeEvent('checkout.session.async_payment_succeeded', session()));
  assert(response.status === 200 && calls.join(',') === 'verify-stripe,verified-record,settle');
});
Deno.test('Stripe wrong paid amount or failed ledger makes the provider retry', async () => {
  for (const failure of ['amount', 'ledger']) {
    setup(); if (failure === 'amount') chargedAmount = 14000; else settleError = true;
    const response = await stripe(await stripeEvent('checkout.session.completed', session()));
    assert(response.status === 500);
    assert(failure !== 'amount' || !calls.includes('settle'));
  }
});
Deno.test('Stripe partial refund uses provider refund id and amount, never charge total', async () => {
  setup(); reference = 'cs_fixture'; state = 'completed';
  const response = await stripe(await stripeEvent('charge.refunded', { id: 'ch_fixture', payment_intent: 'pi_fixture', amount_refunded: 14500 }));
  assert(response.status === 200 && calls.join(',') === 'verify-refunds,refund');
});
Deno.test('Historic Stripe refund reconciles only a retrieved paid session and preserves an old full reversal', async () => {
  for (const status of ['completed', 'refunded']) {
    setup(); reference = 'cs_fixture'; state = status; legacyQuote = true;
    const response = await stripe(await stripeEvent('charge.refunded', { id: 'ch_fixture', payment_intent: 'pi_fixture' }));
    assert(response.status === 200);
    assert(calls.join(',') === (status === 'refunded' ? 'verify-stripe,verified-record' : 'verify-stripe,verified-record,verify-refunds,refund'));
  }
});
Deno.test('payment handlers fail closed when credentials are absent', async () => {
  setup(); Deno.env.delete('SUPABASE_SERVICE_ROLE_KEY');
  try {
    assert((await stripe(app({ mode: 'coins', coins: 100 }))).status === 503);
    assert((await mobile(app({ mode: 'coins', coins: 100 }))).status === 503);
    assert(calls.length === 0);
  } finally { Deno.env.set('SUPABASE_SERVICE_ROLE_KEY', 'fixture-service-key'); }
});
Deno.test('restore provider boundary fetch', () => { globalThis.fetch = originalFetch; });
