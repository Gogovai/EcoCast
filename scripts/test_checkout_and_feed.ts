import assert from 'node:assert/strict';

type Handler = (request: Request) => Promise<Response>;

async function hmac(hash: string, secret: string, text: string) {
  const encoder = new TextEncoder();
  const key = await crypto.subtle.importKey('raw', encoder.encode(secret),
    { name: 'HMAC', hash }, false, ['sign']);
  const digest = await crypto.subtle.sign('HMAC', key, encoder.encode(text));
  return Array.from(new Uint8Array(digest), b => b.toString(16).padStart(2, '0')).join('');
}

// Exercise the deployed entrypoints with the real SDKs and in-memory HTTP services.
Deno.test('checkout and RSS requests', async (t) => {
  const env = {
    SUPABASE_URL: 'http://127.0.0.1:54321',
    SUPABASE_ANON_KEY: 'fixture-anon',
    SUPABASE_SERVICE_ROLE_KEY: 'fixture-service',
    STRIPE_SECRET_KEY: 'fixture-stripe',
    STRIPE_WEBHOOK_SECRET: 'fixture-webhook',
    STRIPE_PRICE_PREMIUM_MONTHLY: 'price_fixture',
    PAYSTACK_SECRET_KEY: 'fixture-paystack',
    PAYSTACK_WEBHOOK_SECRET: 'fixture-paystack-webhook',
    APP_URL: '',
  };
  const previousEnv = new Map(Object.keys(env).map(k => [k, Deno.env.get(k)]));
  const serve = Deno.serve;
  const fetch = globalThis.fetch;
  let handler: Handler;
  let episodeError = false;
  let offerError = false;
  let checkoutCalls = 0;
  let checkoutFields = new URLSearchParams();
  let paystackReference = '';
  let paystackCharges = 0;
  let paystackReversals = 0;
  let ledgerAvailable = true;
  const request = (body: object, headers: Record<string, string> = {}) =>
    new Request('http://localhost/', { method: 'POST', headers, body: JSON.stringify(body) });

  try {
    for (const [key, value] of Object.entries(env)) Deno.env.set(key, value);
    Object.defineProperty(Deno, 'serve', { value: (fn: Handler) => { handler = fn; } });
    globalThis.fetch = async (input, options) => {
      const req = new Request(input, options);
      const url = new URL(req.url);
      switch (url.pathname) {
        case '/auth/v1/user':
          return Response.json({ id: '00000000-0000-4000-8000-000000000001', email: 'tester@example.invalid' });
        case '/rest/v1/rpc/record_paystack_charge': {
          const args = await req.json();
          assert.equal(args.p_amount_cents, 1050);
          paystackReference = args.p_reference;
          return Response.json({ ok: ledgerAvailable });
        }
        case '/charge': {
          const body = await req.json();
          assert.ok(paystackReference);
          assert.equal(body.reference, paystackReference);
          assert.equal(body.currency, 'GHS');
          assert.equal(body.amount, 1050);
          paystackCharges++;
          return Response.json({ status: true, data: { reference: body.reference, status: 'pending' } });
        }
        case '/rest/v1/coin_purchases':
          assert.equal(url.searchParams.get('session_id'), 'eq.' + paystackReference);
          return Response.json([{ amount_cents: 1050 }]);
        case '/rest/v1/rpc/refund_paystack_charge':
          assert.deepEqual(await req.json(), { p_reference: paystackReference });
          paystackReversals++;
          return Response.json({ ok: true });
        case '/rest/v1/rpc/get_coin_packages': {
          assert.equal(url.searchParams.get('CoinAmount'), 'eq.100');
          assert.deepEqual(await req.json(), { p_country: 'GH' });
          if (offerError) return Response.json({ message: 'private pricing error' }, { status: 400 });
          return Response.json({ CoinAmount: 100, currency: 'GHS', price: 10.50 });
        }
        case '/v1/checkout/sessions':
          checkoutCalls++;
          checkoutFields = new URLSearchParams(await req.text());
          return Response.json({ id: 'cs_fixture', url: 'https://checkout.stripe.test/session' });
        case '/rest/v1/podcasts':
          return Response.json([{ Id: 'show-fixture', PublicId: 7, Title: 'Eco & Cast' }]);
        case '/rest/v1/episodes':
          assert.equal(url.searchParams.get('IsPremium'), 'eq.false');
          if (episodeError) return Response.json({ code: 'fixture', message: 'private database details' }, { status: 400 });
          return Response.json([{ PublicId: 8, Title: 'Sample', AudioUrl: 'https://audio.example/sample.mp3' }]);
        default:
          throw new Error('Unexpected test request: ' + url.pathname);
      }
    };

    await import('../flutter/supabase/functions/stripe-checkout/index.ts');
    await t.step('signed checkout completion for an unpaid session is acknowledged without credit', async () => {
      const body = { type: 'checkout.session.completed', data: { object: {
        client_reference_id: 'fixture', metadata: { mode: 'coins' }, payment_status: 'unpaid',
      } } };
      const ts = Math.floor(Date.now() / 1000);
      const hex = await hmac('SHA-256', env.STRIPE_WEBHOOK_SECRET, ts + '.' + JSON.stringify(body));
      const response = await handler(request(body, { 'stripe-signature': 't=' + ts + ',v1=' + hex }));
      assert.equal(response.status, 200);
      assert.equal((await response.json()).skipped, 'payment_not_paid');
    });
    await t.step('authentication errors are readable by the browser', async () => {
      const response = await handler(request({ mode: 'coins' }));
      assert.equal(response.status, 401);
      assert.ok(response.headers.get('access-control-allow-origin'));
    });
    await t.step('signed-in checkout uses the wallet offer and returns to a registered route', async () => {
      const response = await handler(request({ mode: 'coins', coins: 100, country_code: 'gh' }, { Authorization: 'Bearer fixture' }));
      assert.equal(response.status, 200, await response.text());
      assert.equal(checkoutFields.get('line_items[0][price_data][unit_amount]'), '1050');
      assert.equal(checkoutFields.get('line_items[0][price_data][currency]'), 'ghs');
      assert.equal(checkoutFields.get('success_url'), 'https://ecocast.vercel.app/#/wallet');
      assert.equal(checkoutFields.get('cancel_url'), checkoutFields.get('success_url'));
      const premium = await handler(request({ mode: 'premium' }, { Authorization: 'Bearer fixture' }));
      assert.equal(premium.status, 200, await premium.text());
      assert.equal(checkoutFields.get('success_url'), 'https://ecocast.vercel.app/#/profile');
    });
    await t.step('a pricing failure cannot create a checkout at a fallback price', async () => {
      offerError = true;
      const previousCalls = checkoutCalls;
      const response = await handler(request({ mode: 'coins', coins: 100, country_code: 'GH' }, { Authorization: 'Bearer fixture' }));
      assert.ok(response.status >= 400);
      assert.equal(checkoutCalls, previousCalls);
    });

    await import('../flutter/supabase/functions/mobile-money-checkout/index.ts');
    offerError = false;
    const mobileCheckout = (country = 'GH') => handler(request({
      mode: 'coins', country_code: country, coins: 100, provider: 'mtn', phone: 'fixture-phone',
    }, { Authorization: 'Bearer fixture' }));
    await t.step('mobile money rejects regions outside the Ghana channel', async () => {
      assert.equal((await mobileCheckout('NG')).status, 400);
      assert.equal(paystackCharges, 0);
    });
    await t.step('mobile money prices in cedis and records the reference before requesting a charge', async () => {
      const response = await mobileCheckout();
      assert.equal(response.status, 200, await response.text());
      assert.equal(paystackCharges, 1);
    });
    await t.step('partial refunds preserve the balance and full refunds use the transaction reference', async () => {
      for (const amount of [100, 1050]) {
        const body = { event: 'refund.processed', data: { transaction_reference: paystackReference, currency: 'GHS', amount } };
        const signature = await hmac('SHA-512', env.PAYSTACK_WEBHOOK_SECRET, JSON.stringify(body));
        const response = await handler(request(body, { 'x-paystack-signature': signature }));
        assert.equal(response.status, 200, await response.text());
        assert.equal(paystackReversals, amount === 1050 ? 1 : 0);
      }
    });
    await t.step('a failed ledger write prevents the mobile-money charge', async () => {
      ledgerAvailable = false;
      const response = await mobileCheckout();
      assert.ok(response.status >= 400);
      assert.equal(paystackCharges, 1);
    });

    await import('../flutter/supabase/functions/rss-feed/index.ts');
    const feed = 'http://localhost/?show=7';
    await t.step('published feed contains the enclosure and escaped title', async () => {
      const response = await handler(new Request(feed));
      assert.equal(response.status, 200);
      const body = await response.text();
      assert.match(body, /Eco &amp; Cast/);
      assert.match(body, /<enclosure url="https:\/\/audio\.example\/sample\.mp3"/);
      const head = await handler(new Request(feed, { method: 'HEAD' }));
      assert.equal(head.status, 200);
      assert.equal(await head.text(), '');
    });
    await t.step('an episode query failure cannot be cached as an empty feed', async () => {
      episodeError = true;
      const response = await handler(new Request(feed));
      assert.equal(response.status, 503);
      assert.equal(response.headers.get('cache-control'), 'no-store');
      assert.equal(await response.text(), 'Feed temporarily unavailable');
      assert.equal((await handler(request({}))).status, 405);
    });
  } finally {
    globalThis.fetch = fetch;
    Object.defineProperty(Deno, 'serve', { value: serve });
    for (const [key, value] of previousEnv) {
      if (value === undefined) Deno.env.delete(key);
      else Deno.env.set(key, value);
    }
  }
});
