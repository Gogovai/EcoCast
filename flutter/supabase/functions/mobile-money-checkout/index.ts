// Paystack Ghana mobile money. Quotes and credits are server-owned; a provider
// success is reported to the app only after the coin ledger has committed.
import { createClient, type SupabaseClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { assertPaidCharge, mobileMoneyPrice, positiveInteger, providerId, verifyPaystackSignature } from '../_shared/payment_validation.ts';

const corsHeaders = {
  'Access-Control-Allow-Origin': Deno.env.get('APP_ALLOWED_ORIGIN') ?? '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, x-paystack-signature, paystack-signature',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) => Response.json(body, { status, headers: corsHeaders });
const secret = () => Deno.env.get('PAYSTACK_SECRET_KEY') ?? '';
let service: SupabaseClient | undefined;
const db = () => service ??= createClient(Deno.env.get('SUPABASE_URL') ?? '', Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '', { auth: { persistSession: false } });
const PROVIDER_CODES: Record<string, string> = { mtn: 'mtn', vodafone: 'vod', vod: 'vod', tigo: 'atl', airteltigo: 'atl', atl: 'atl' };
async function rpc(name: string, args: Record<string, unknown>) {
  const { data, error } = await db().rpc(name, args);
  if (error || data?.ok !== true) throw new Error(`Payment ledger rejected ${name}: ${error?.message ?? data?.reason ?? 'invalid response'}`);
  return data;
}
async function paystack(path: string, body?: Record<string, unknown>) {
  if (!secret()) throw new Error('Mobile money is not configured yet');
  const response = await fetch(`https://api.paystack.co${path}`, {
    method: body ? 'POST' : 'GET',
    headers: { Authorization: `Bearer ${secret()}`, 'Content-Type': 'application/json' },
    ...(body ? { body: JSON.stringify(body) } : {}),
    signal: AbortSignal.timeout(15000),
  });
  const result = await response.json().catch(() => null);
  if (!response.ok || result?.status !== true || !result.data) throw new Error('The mobile money provider could not confirm this request');
  return result.data;
}
async function purchase(reference: string) {
  const { data, error } = await db().from('coin_purchases').select('session_id,user_id,provider,amount_cents,currency,status').eq('session_id', reference).eq('provider', 'paystack').maybeSingle();
  if (error) throw error;
  return data;
}
async function settle(reference: string) {
  const row = await purchase(reference);
  if (!row) throw new Error('Purchase not found');
  if (row.status === 'refunded') return { reference, status: 'failed', credited: false };
  if (row.status === 'completed' || row.status === 'partially_refunded') return { reference, status: 'success', credited: true };
  const charge = await paystack(`/transaction/verify/${encodeURIComponent(reference)}`);
  if (charge.status !== 'success') {
    return { reference, status: ['failed', 'abandoned', 'timeout'].includes(charge.status) ? 'failed' : 'pending', credited: false };
  }
  assertPaidCharge(charge, row);
  const result = await rpc('complete_payment_purchase', {
    p_provider: 'paystack', p_reference: reference,
    p_amount_cents: positiveInteger(charge.amount, 'charge amount'), p_currency: String(charge.currency).toUpperCase(),
  });
  return { reference, status: result.credited ? 'success' : 'failed', credited: result.credited === true };
}
async function createCharge(body: Record<string, unknown>, user: { id: string; email?: string }) {
  const coins = positiveInteger(body.coins, 'coin amount');
  const country = String(body.country_code ?? '').toUpperCase();
  const provider = PROVIDER_CODES[String(body.provider ?? '').toLowerCase()];
  const phone = String(body.phone ?? '').trim();
  const requestId = String(body.request_id ?? '');
  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(requestId)) throw new Error('Missing payment request id');
  if (!provider) throw new Error('Unsupported mobile money provider');
  if (!/^\+233[2-9][0-9]{8}$/.test(phone)) throw new Error('Enter a valid Ghana mobile number');
  if (!user.email) throw new Error('Account email is required');
  const { data: pkg, error: packageError } = await db().from('coin_packages').select('"Id"').eq('"CoinAmount"', coins).eq('Status', 'active').maybeSingle();
  if (packageError) throw packageError;
  if (!pkg) throw new Error('Unknown coin package');
  const { data: price, error: priceError } = await db().from('coin_package_prices').select('price,currency').eq('package_id', pkg.Id).eq('country_code', 'GH').maybeSingle();
  if (priceError) throw priceError;
  const amount = mobileMoneyPrice(country, price);
  if (body.amount_cents !== undefined && body.amount_cents !== amount) throw new Error('The package price changed. Reload the coin store.');
  const reference = `ecocast-${user.id}-${requestId}`;
  // Record BEFORE calling Paystack. Even an immediate webhook or a lost API
  // response now has a durable, owner-scoped reference to reconcile.
  await rpc('record_payment_purchase', {
    p_provider: 'paystack', p_reference: reference, p_user_id: user.id,
    p_coin_amount: coins, p_amount_cents: amount, p_currency: 'GHS',
  });
  try {
    const charge = await paystack('/charge', {
      reference, email: user.email, amount, currency: 'GHS', mobile_money: { provider, phone },
      metadata: { mode: 'coins', user_id: user.id },
    });
    if (charge.reference !== reference) throw new Error('The mobile money reference could not be confirmed');
    // Return our recorded reference even on a provider timeout. The app polls
    // this same purchase and must not automatically initiate another charge.
    return { reference, status: 'pending' };
  } catch (_) {
    return { reference, status: 'pending' };
  }
}
async function webhook(event: { event?: string; data?: Record<string, unknown> }) {
  const data = event.data ?? {};
  if (event.event === 'charge.success') {
    const reference = String(data.reference ?? '');
    if (!reference) throw new Error('Missing charge reference');
    await settle(reference); // Verify with Paystack; never trust event metadata.
  } else if (event.event === 'refund.processed') {
    const refundId = providerId(data.id, 'refund id');
    const refund = await paystack(`/refund/${refundId}`);
    if (refund.status !== 'processed') throw new Error('Refund is not processed');
    const transactionId = typeof refund.transaction === 'object' ? refund.transaction?.id : refund.transaction;
    const transaction = await paystack(`/transaction/${providerId(transactionId, 'transaction id')}`);
    const reference = String(transaction.reference ?? '');
    await rpc('refund_payment_purchase', {
      p_provider: 'paystack', p_reference: reference, p_refund_id: String(refundId),
      p_amount_cents: positiveInteger(refund.amount, 'refund amount'), p_currency: String(refund.currency).toUpperCase(),
    });
  }
  return { received: true };
}
export async function handler(req: Request): Promise<Response> {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return json({ error: 'Method not allowed' }, 405);
  if (!secret() || !Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') || !Deno.env.get('SUPABASE_URL')) return json({ error: 'Mobile money is not configured yet.' }, 503);
  if (req.headers.has('x-paystack-signature') || req.headers.has('paystack-signature')) {
    const payload = await req.text();
    if (!await verifyPaystackSignature(payload, req.headers, secret(), Deno.env.get('PAYSTACK_WEBHOOK_SECRET') ?? '')) return json({ error: 'Invalid webhook signature' }, 401);
    try { return json(await webhook(JSON.parse(payload))); }
    catch (_) { return json({ error: 'Webhook could not be recorded' }, 500); }
  }
  try {
    const authorization = req.headers.get('authorization') ?? '';
    const token = authorization.match(/^Bearer\s+(.+)$/i)?.[1];
    if (!token) return json({ error: 'Not authenticated' }, 401);
    const { data: { user }, error } = await db().auth.getUser(token);
    if (error || !user) return json({ error: 'Not authenticated' }, 401);
    const body = await req.json();
    if (body?.mode === 'status') {
      const reference = String(body.reference ?? '');
      const row = await purchase(reference);
      if (!row || row.user_id !== user.id) return json({ error: 'Not found' }, 404);
      return json(await settle(reference));
    }
    if (body?.mode === 'coins') return json(await createCharge(body, user));
    return json({ error: 'Unknown mode' }, 400);
  } catch (err) { return json({ error: (err as Error).message }, 400); }
}
if (import.meta.main) Deno.serve(handler);
