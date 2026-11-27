// ============================================================================
// EcoCast · mobile-money-checkout Edge Function
// ----------------------------------------------------------------------------
// Paystack-powered mobile money (MTN MoMo / Vodafone Cash / AirtelTigo)
// coin purchases. Same shape as `stripe-checkout`: one endpoint with three
// responsibilities, differentiated by how the request arrives.
//
//   1. CREATE  — the Flutter client POSTs { mode:'coins', coins, provider,
//      phone, country_code } with the user's JWT. The GHS price is resolved
//      from `coin_package_prices` — the native price row for the caller's
//      country (falling back to the GH row, then USD→FX) — never the
//      client's amount. The pending row is written to `coin_purchases`
//      before starting the charge so the webhook can verify the amount
//      and credit exactly-once. Returns { reference } — the user confirms
//      by entering their PIN on the USSD/STK push.
//   2. STATUS  — POST { mode:'status', reference } with the user's JWT.
//      Returns the Paystack charge status (pending/success/failed). The
//      app polls this while waiting for the user to confirm. Ownership is
//      enforced against the `coin_purchases` ledger row.
//   3. WEBHOOK — Paystack POSTs signed events (no JWT). On `charge.success`
//      the pending purchase is completed (coins credited) via the
//      service-role-only `complete_paystack_charge` RPC; on
//      full refunds the credit is reversed via `refund_paystack_charge`.
//
// Environment secrets (set via `supabase secrets set`):
//   PAYSTACK_SECRET_KEY        — Paystack secret key (also signs webhooks)
//   PAYSTACK_WEBHOOK_SECRET    — optional; falls back to PAYSTACK_SECRET_KEY
//   PAYSTACK_FX_GHS            — USD → GHS fallback rate, used ONLY when a
//                                package has no native price row for the
//                                caller's country or GH
// ============================================================================

import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const paystackSecret = Deno.env.get('PAYSTACK_SECRET_KEY') ?? '';
const corsHeaders = {
  'Access-Control-Allow-Origin': Deno.env.get('APP_ALLOWED_ORIGIN') ?? '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-paystack-signature',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) => Response.json(body, { status, headers: corsHeaders });
const text = (body: string, status: number) => new Response(body, { status, headers: corsHeaders });
const webhookSecret = Deno.env.get('PAYSTACK_WEBHOOK_SECRET') ?? paystackSecret;
const fxGhs = Number(Deno.env.get('PAYSTACK_FX_GHS'));
const paystackBase = 'https://api.paystack.co';

const serviceClient = createClient(
  Deno.env.get('SUPABASE_URL') ?? '',
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  { auth: { persistSession: false } },
);

// Paystack `mobile_money.provider` values for the GHS mobile-money channel.
const PROVIDER_CODES: Record<string, string> = {
  mtn: 'mtn', vodafone: 'vod', vod: 'vod', tigo: 'atl', airteltigo: 'atl', atl: 'atl',
};

// Resolves the signed-in user from the client JWT (create/status paths).
async function userFromToken(token: string | null) {
  if (!token) return null;
  const client = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_ANON_KEY') ?? '',
    {
      auth: { persistSession: false, autoRefreshToken: false },
      global: { headers: { Authorization: `Bearer ${token}` } },
    },
  );
  const { data, error } = await client.auth.getUser();
  return error ? null : data.user;
}

async function paystackJson(path: string, init?: RequestInit) {
  const res = await fetch(`${paystackBase}${path}`, {
    ...init,
    headers: {
      Authorization: `Bearer ${paystackSecret}`,
      'Content-Type': 'application/json',
      ...(init?.headers ?? {}),
    },
  });
  const json = await res.json().catch(() => null);
  if (!res.ok || !json?.status) {
    throw new Error(json?.message ?? `Paystack request failed (${res.status})`);
  }
  return json;
}

/// Creates a pending mobile-money charge. The price is resolved server-side
/// from `coin_package_prices` (native GHS for the caller's country) with a
/// USD → GHS FX fallback.
async function createCharge(
  body: Record<string, unknown>,
  userId: string,
  email: string,
): Promise<{ reference: string; status: string }> {
  const coins = Number(body.coins ?? 0);
  const provider = String(body.provider ?? '').toLowerCase();
  const phone = String(body.phone ?? '').trim();
  const countryCode = String(body.country_code ?? 'GH').toUpperCase();
  if (countryCode !== 'GH') throw new Error('Mobile money is available in Ghana only');
  if (!Number.isSafeInteger(coins) || coins <= 0) throw new Error('Invalid coin amount');
  const paystackProvider = PROVIDER_CODES[provider];
  if (!paystackProvider) throw new Error('Unsupported mobile money provider');
  if (!phone) throw new Error('Phone number is required');

  const { data: pkg, error: priceError } = await serviceClient
    .rpc('get_coin_packages', { p_country: countryCode })
    .eq('CoinAmount', coins)
    .maybeSingle<{ price: number; currency: string }>();
  if (priceError) throw new Error('Mobile-money prices are temporarily unavailable');
  if (!pkg) throw new Error('Unknown coin package');
  if (pkg.currency !== 'GHS' && pkg.currency !== 'USD') throw new Error('Unsupported mobile-money price currency');
  if (pkg.currency === 'USD' && (!Number.isFinite(fxGhs) || fxGhs <= 0)) {
    throw new Error('Paystack FX rate is not configured');
  }
  const amountMinor = Math.round(pkg.price * (pkg.currency === 'USD' ? fxGhs : 1) * 100);
  if (!Number.isSafeInteger(amountMinor) || amountMinor < 100) throw new Error('Invalid mobile-money charge amount');

  const reference = crypto.randomUUID();
  const { data: ledgerResult, error: ledgerError } = await serviceClient.rpc('record_paystack_charge', {
    p_user_id: userId,
    p_coin_amount: coins,
    p_reference: reference,
    p_amount_cents: amountMinor,
  });
  if (ledgerError || ledgerResult?.ok !== true) {
    throw new Error('Could not record the pending mobile-money charge');
  }

  const charge = await paystackJson('/charge', {
    method: 'POST',
    body: JSON.stringify({
      email,
      reference,
      amount: amountMinor,
      currency: 'GHS',
      mobile_money: { provider: paystackProvider, phone },
      metadata: { mode: 'coins', coins, user_id: userId, provider, phone },
    }),
  });

  if (charge.data?.reference !== reference) throw new Error('Unexpected mobile-money charge reference');

  return {
    reference,
    status: String(charge.data?.status ?? 'pending'),
    ...(charge.data?.display_text ? { display_text: String(charge.data.display_text) } : {}),
  } as { reference: string; status: string };
}

async function chargeStatus(reference: string): Promise<{ reference: string; status: string }> {
  const json = await paystackJson(`/transaction/verify/${encodeURIComponent(reference)}`);
  const status = json.data?.status as string | undefined;
  const known = ['pending', 'success', 'failed', 'abandoned', 'timeout'];
  return {
    reference,
    // Unknown/transient states are reported as pending so the app keeps polling.
    status: known.includes(status ?? '') ? (status as string) : 'pending',
  };
}

async function handleWebhook(event: { event: string; data: Record<string, unknown> }) {
  const data = event.data ?? {};
  if (event.event === 'charge.success') {
    const reference = data.reference as string | undefined;
    const amount = Number(data.amount ?? 0);
    if (!reference) return { received: true, skipped: 'no_reference' };
    if (data.currency !== 'GHS' || !Number.isSafeInteger(amount) || amount <= 0) {
      throw new Error('Unexpected charge currency or amount');
    }
    const { data: completion, error } = await serviceClient.rpc('complete_paystack_charge', {
      p_reference: reference,
      p_amount_cents: amount,
    });
    if (error || completion?.ok !== true) throw new Error(`Paystack completion was not recorded: ${error?.message ?? completion?.reason ?? 'unknown ledger error'}`);
    return { received: true };
  }

  if (event.event === 'refund.processed') {
    const tx = data.transaction as Record<string, unknown> | undefined;
    const reference = data.transaction_reference ?? tx?.reference ?? data.reference;
    if (typeof reference !== 'string' || !reference) throw new Error('Missing refund transaction reference');
    const { data: purchase, error: lookupError } = await serviceClient.from('coin_purchases')
      .select('amount_cents').eq('session_id', reference).eq('provider', 'paystack').maybeSingle();
    if (lookupError || !purchase) throw new Error('Refund purchase could not be verified');
    const amount = Number(data.amount);
    if (data.currency !== 'GHS' || !Number.isSafeInteger(amount) || amount <= 0 || amount > purchase.amount_cents) {
      throw new Error('Unexpected refund currency or amount');
    }
    // The ledger reverses whole coin packs. Preserve the balance for manual
    // reconciliation when the merchant issues a partial monetary refund.
    if (amount < purchase.amount_cents) {
      console.warn('Partial Paystack refund requires reconciliation', reference);
      return { received: true, skipped: 'partial_refund' };
    }
    const { data: refund, error } = await serviceClient.rpc('refund_paystack_charge', { p_reference: reference });
    if (error || refund?.ok !== true) throw new Error(`Paystack refund was not recorded: ${error?.message ?? refund?.reason ?? 'unknown ledger error'}`);
    return { received: true };
  }

  return { received: true, skipped: event.event };
}

async function hmacSha512Hex(payload: string, secret: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    'raw',
    new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-512' },
    false,
    ['sign'],
  );
  const sig = await crypto.subtle.sign('HMAC', key, new TextEncoder().encode(payload));
  return [...new Uint8Array(sig)].map((b) => b.toString(16).padStart(2, '0')).join('');
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return text('Method not allowed', 405);
  const signature = req.headers.get('x-paystack-signature');

  // ── Webhook path (signed events from Paystack) ────────────────────────
  if (signature) {
    if (!webhookSecret) {
      return text('Webhook secret is not configured', 500);
    }
    const payload = await req.text();
    const digest = await hmacSha512Hex(payload, webhookSecret);
    if (digest !== signature) {
      return text('Webhook signature verification failed', 400);
    }
    let event: { event: string; data: Record<string, unknown> };
    try {
      event = JSON.parse(payload);
    } catch (err) {
      return text(`Invalid webhook payload: ${(err as Error).message}`, 400);
    }
    try {
      const result = await handleWebhook(event);
      return json(result);
    } catch (err) {
      return json({ error: `Webhook handling failed: ${(err as Error).message}` }, 500);
    }
  }

  // ── App paths (signed-in app user) ────────────────────────────────────
  try {
    const token = req.headers.get('authorization')?.replace('Bearer ', '') ?? null;
    const user = await userFromToken(token);
    if (!user) {
      return json({ error: 'Not authenticated' }, 401);
    }
    const body = await req.json();

    if (body.mode === 'status') {
      const reference = String(body.reference ?? '');
      if (!reference) throw new Error('Missing reference');
      // Ownership check: only the user who initiated the charge may poll it.
      const { data: purchase, error: purchaseError } = await serviceClient
        .from('coin_purchases')
        .select('user_id')
        .eq('session_id', reference)
        .maybeSingle();
      if (purchaseError) throw purchaseError;
      if (!purchase || purchase.user_id !== user.id) {
        return json({ error: 'Not found' }, 404);
      }
      return json(await chargeStatus(reference));
    }

    if (body.mode === 'coins') {
      if (!user.email) throw new Error('Account has no email for Paystack');
      if (!paystackSecret) return json({ error: 'Mobile-money payments are not configured yet.' }, 503);
      return json(await createCharge(body, user.id, user.email));
    }

    throw new Error('Unknown mode');
  } catch (err) {
    return json({ error: (err as Error).message }, 400);
  }
});
