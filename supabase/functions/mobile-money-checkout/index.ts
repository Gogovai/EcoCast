// Paystack coin purchases. Prices and payment references come from the server.
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const configuredKey = Deno.env.get('PAYSTACK_SECRET_KEY') ?? '';
// Test payments must never mint spendable coins in the production ledger.
const paystackSecret = configuredKey.startsWith('sk_live_') ? configuredKey : '';
const corsHeaders = {
  'Access-Control-Allow-Origin': Deno.env.get('APP_ALLOWED_ORIGIN') ?? '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-paystack-signature',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) => Response.json(body, { status, headers: corsHeaders });
const text = (body: string, status: number) => new Response(body, { status, headers: corsHeaders });
const webhookSecret = paystackSecret;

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
  const { data, error } = await client.auth.getUser(token);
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

async function createCharge(body: Record<string, unknown>, userId: string, email: string) {
  const coins = body.coins;
  if (typeof coins !== 'number' || !Number.isSafeInteger(coins) || coins < 1) {
    throw new Error('Invalid coin package');
  }
  if (String(body.country_code).toUpperCase() !== 'GH') throw new Error('Select Ghana pricing');
  const hosted = body.mode === 'checkout';
  const phone = String(body.phone ?? '').trim();
  const provider = PROVIDER_CODES[String(body.provider ?? '').toLowerCase()];
  if (!hosted && (!provider || !/^\+233[2-9]\d{8}$/.test(phone))) {
    throw new Error('Invalid Ghana mobile money details');
  }

  const { data: packages, error } = await serviceClient.rpc('get_coin_packages', { p_country: 'GH' });
  if (error) throw new Error('Pricing unavailable');
  const pkg = packages?.find((row: {CoinAmount: number; currency: string}) =>
    row.CoinAmount === coins && row.currency === 'GHS');
  const amount = Math.round(Number(pkg?.price) * 100);
  if (!Number.isSafeInteger(amount) || amount < 100) throw new Error('Package unavailable');
  if (body.amount_cents !== undefined && body.amount_cents !== amount) throw new Error('Price changed');

  // Paystack can deliver its webhook before the initiation request returns.
  const reference = 'eco-' + crypto.randomUUID();
  const { data: recorded, error: writeError } = await serviceClient.rpc('record_paystack_charge', {
    p_user_id: userId, p_coin_amount: coins, p_reference: reference, p_amount_cents: amount,
  });
  if (writeError || recorded?.ok !== true) throw new Error('Could not record purchase');
  const request = { email, amount, currency: 'GHS', reference };
  const response = await paystackJson(hosted ? '/transaction/initialize' : '/charge', {
    method: 'POST',
    body: JSON.stringify(hosted
      ? { ...request, channels: ['card'], callback_url: 'https://ecocast.vercel.app/#/wallet' }
      : { ...request, mobile_money: { provider, phone } }),
  });
  if (response.data?.reference !== reference) throw new Error('Payment reference mismatch');
  if (!hosted) return { reference, status: response.data.status ?? 'pending' };
  const url = new URL(response.data.authorization_url);
  if (url.origin !== 'https://checkout.paystack.com' || url.username || url.password) {
    throw new Error('Invalid payment destination');
  }
  return { reference, url: url.href };
}

async function processedRefundTotal(reference: string, price: number, event: Record<string, unknown>) {
  const { data: charge } = await paystackJson('/transaction/verify/' + encodeURIComponent(reference));
  if (charge?.reference !== reference || charge.currency !== 'GHS' || charge.domain !== 'live' ||
      Number(charge.amount) !== price || !Number.isSafeInteger(charge.id) || charge.id <= 0) {
    throw new Error('Refund transaction mismatch');
  }
  const seen = new Set<number>();
  let total = 0;
  let matched = false;
  for (let page = 1; ; page++) {
    const response = await paystackJson('/refund?transaction=' + charge.id + '&currency=GHS&perPage=100&page=' + page);
    if (!Array.isArray(response.data)) throw new Error('Invalid refund list');
    const before = seen.size;
    for (const row of response.data) {
      if (Number(row.transaction?.id ?? row.transaction) !== charge.id ||
          row.domain !== 'live' || row.currency !== 'GHS' || !Number.isSafeInteger(row.id) || row.id <= 0) {
        throw new Error('Refund listing mismatch');
      }
      if (seen.has(row.id)) continue;
      seen.add(row.id);
      if (row.status !== 'processed') continue;
      const amount = Number(row.amount);
      if (!Number.isSafeInteger(amount) || amount <= 0 || total + amount > price) {
        throw new Error('Invalid processed refund amount');
      }
      total += amount;
      if (amount === Number(event.amount) && (event.id == null || Number(event.id) === row.id) &&
          (!event.refund_reference || !row.reference || row.reference === event.refund_reference)) matched = true;
    }
    const lastPage = response.meta?.pageCount;
    if (lastPage != null ? page >= Number(lastPage) : response.data.length < 100) break;
    if (seen.size === before) throw new Error('Refund pagination did not advance');
  }
  if (!matched) throw new Error('Processed refund not visible yet');
  return total;
}

async function handleWebhook(event: { event: string; data: Record<string, unknown> }) {
  const data = event.data ?? {};
  if (event.event === 'charge.success') {
    const reference = data.reference as string | undefined;
    const amount = Number(data.amount ?? 0);
    if (!reference) return { received: true, skipped: 'no_reference' };
    if (data.domain !== 'live' || data.currency !== 'GHS' || data.status !== 'success' ||
        !Number.isSafeInteger(amount) || amount <= 0) throw new Error('Invalid settlement');
    const { data: completion, error } = await serviceClient.rpc('complete_paystack_charge', {
      p_reference: reference,
      p_amount_cents: amount,
    });
    if (error || completion?.ok !== true) throw new Error(`Paystack completion was not recorded: ${error?.message ?? completion?.reason ?? 'unknown ledger error'}`);
    return { received: true };
  }

  if (event.event === 'refund.processed') {
    const tx = data.transaction as Record<string, unknown> | undefined;
    const reference = String(data.transaction_reference ?? tx?.reference ?? data.reference ?? '');
    if (!reference) throw new Error('Refund missing transaction reference');
    const { data: purchase, error: lookupError } = await serviceClient.from('coin_purchases')
      .select('amount_cents,status').eq('provider', 'paystack').eq('session_id', reference).maybeSingle();
    if (lookupError) throw new Error('Refund lookup unavailable');
    if (!purchase) return { received: true, skipped: 'unknown_purchase' };
    if (purchase.status === 'pending') throw new Error('Refund arrived before settlement');
    if (data.currency !== 'GHS' || data.domain !== 'live' ||
        !Number.isSafeInteger(Number(data.amount)) || Number(data.amount) <= 0) {
      throw new Error('Invalid refund notification');
    }
    const total = await processedRefundTotal(reference, purchase.amount_cents, data);
    const { data: refund, error } = await serviceClient.rpc('reconcile_paystack_refund', {
      p_reference: reference, p_total_cents: total,
    });
    if (error || refund?.ok !== true) throw new Error(`Paystack refund was not recorded: ${error?.message ?? refund?.reason ?? 'unknown ledger error'}`);
    return { received: true };
  }

  return { received: true, skipped: event.event };
}

async function validSignature(payload: Uint8Array<ArrayBuffer>, signature: string, secret: string) {
  if (!/^[0-9a-f]{128}$/i.test(signature)) return false;
  const signatureBytes = Uint8Array.from(signature.match(/../g)!, byte => parseInt(byte, 16));
  const key = await crypto.subtle.importKey('raw', new TextEncoder().encode(secret),
    { name: 'HMAC', hash: 'SHA-512' }, false, ['verify']);
  return crypto.subtle.verify('HMAC', key, signatureBytes, payload);
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return text('Method not allowed', 405);
  const signature = req.headers.get('x-paystack-signature');

  // â”€â”€ Webhook path (signed events from Paystack) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  if (signature) {
    if (!webhookSecret) {
      return text('Webhook secret is not configured', 500);
    }
    const payload = new Uint8Array(await req.arrayBuffer());
    if (!await validSignature(payload, signature, webhookSecret)) {
      return text('Webhook signature verification failed', 400);
    }
    let event: { event: string; data: Record<string, unknown> };
    try {
      event = JSON.parse(new TextDecoder().decode(payload));
    } catch (err) {
      return text(`Invalid webhook payload: ${(err as Error).message}`, 400);
    }
    try {
      const result = await handleWebhook(event);
      return json(result);
    } catch (err) {
      console.error('Paystack webhook reconciliation failed', (err as Error).message);
      return json({ error: 'Settlement needs reconciliation' }, 500);
    }
  }

  // â”€â”€ App paths (signed-in app user) â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
  try {
    const token = req.headers.get('authorization')?.replace('Bearer ', '') ?? null;
    const user = await userFromToken(token);
    if (!user) {
      return json({ error: 'Not authenticated' }, 401);
    }
    const body = await req.json();

    if (body.mode === 'availability') return json({ coins: Boolean(paystackSecret) });

    if (body.mode === 'status') {
      const reference = String(body.reference ?? '');
      if (!reference) throw new Error('Missing reference');
      // Ownership check: only the user who initiated the charge may poll it.
      const { data: purchase, error: purchaseError } = await serviceClient
        .from('coin_purchases')
        .select('user_id,status').eq('provider', 'paystack')
        .eq('session_id', reference)
        .maybeSingle();
      if (purchaseError) throw purchaseError;
      if (!purchase || purchase.user_id !== user.id) {
        return json({ error: 'Not found' }, 404);
      }
      if (purchase.status === 'completed') return json({ reference, status: 'success' });
      if (purchase.status !== 'pending') return json({ reference, status: 'failed' });
      // A delayed webhook must not leave an approved payment stuck on the phone.
      const verified = await paystackJson('/transaction/verify/' + encodeURIComponent(reference));
      const charge = verified.data;
      if (charge?.reference !== reference) throw new Error('Payment reference mismatch');
      if (charge.status === 'success') {
        await handleWebhook({event: 'charge.success', data: charge});
        return json({ reference, status: 'success' });
      }
      const failed = ['failed', 'abandoned', 'timeout'].includes(charge.status);
      return json({ reference, status: failed ? 'failed' : 'pending' });
    }

    if (body.mode === 'coins' || body.mode === 'checkout') {
      if (!user.email) throw new Error('Account has no email for Paystack');
      if (!paystackSecret) return json({ error: 'Mobile-money payments are not configured yet.' }, 503);
      return json(await createCharge(body, user.id, user.email));
    }

    throw new Error('Unknown mode');
  } catch (err) {
    return json({ error: (err as Error).message }, 400);
  }
});
