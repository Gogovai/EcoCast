// ============================================================================
// EcoCast · stripe-checkout Edge Function
// ----------------------------------------------------------------------------
// Two responsibilities on one endpoint (Stripe can only point a webhook at a
// single URL):
//
//   1. CREATE — the Flutter client POSTs { mode: 'coins'|'premium', ... }
//      with the user's JWT. Returns { url } for a Stripe Checkout Session.
//      Coin prices are resolved from `coin_package_prices` — the native
//      price row for the caller's `country_code` (falling back to the USD
//      `PriceAmount`) — so the user is charged exactly what the app shows.
//   2. WEBHOOK — Stripe POSTs signed events (no JWT). On
//      `checkout.session.completed` the user's coins are credited or their
//      Premium Verified plan activated through the service-role-only RPCs
//      (`record_stripe_coin_purchase` / `grant_premium`).
//
// Environment secrets (set via `supabase secrets set`):
//   STRIPE_SECRET_KEY          — Stripe secret key
//   STRIPE_WEBHOOK_SECRET      — webhook signing secret (`whsec_...`)
//   STRIPE_PRICE_PREMIUM_MONTHLY / STRIPE_PRICE_PREMIUM_YEARLY
//                              — recurring price ids for Premium Verified
//   APP_URL                    — success/cancel redirect base (defaults)
// ============================================================================

import Stripe from 'https://esm.sh/stripe@16.12.0?target=deno';
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const stripeSecret = Deno.env.get('STRIPE_SECRET_KEY') ?? '';
const corsHeaders = {
  'Access-Control-Allow-Origin': Deno.env.get('APP_ALLOWED_ORIGIN') ?? '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type, stripe-signature',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};
const json = (body: unknown, status = 200) => Response.json(body, { status, headers: corsHeaders });
const text = (body: string, status: number) => new Response(body, { status, headers: corsHeaders });
const webhookSecret = Deno.env.get('STRIPE_WEBHOOK_SECRET') ?? '';
const appUrl = new URL(Deno.env.get('APP_URL') || 'https://ecocast.vercel.app').origin;
const cryptoProvider = Stripe.createSubtleCryptoProvider();

let stripeClient: Stripe | null = null;
function getStripe(): Stripe {
  if (!stripeSecret) throw new Error('Stripe payments are not configured yet.');
  return stripeClient ??= new Stripe(stripeSecret, { apiVersion: '2024-06-20' });
}

async function assertRpcSuccess(name: string, args: Record<string, unknown>) {
  const { data, error } = await serviceClient.rpc(name, args);
  if (error) throw new Error(`${name} failed: ${error.message}`);
  if (data && typeof data === 'object' && 'ok' in data && data.ok === false) {
    throw new Error(`${name} rejected the operation: ${String(data.reason ?? 'unknown reason')}`);
  }
  return data;
}

const serviceClient = createClient(
  Deno.env.get('SUPABASE_URL') ?? '',
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  { auth: { persistSession: false } },
);

// Resolves the signed-in user from the client JWT (checkout-creation path).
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

async function createCheckoutSession(
  body: Record<string, unknown>,
  userId: string,
): Promise<{ url: string }> {
  const mode = body.mode;
  const stripe = getStripe();
  const returnRoute = mode === 'premium' ? 'profile' : 'wallet';
  const successUrl = `${appUrl}/#/${returnRoute}`;
  const cancelUrl = successUrl;

  if (mode === 'coins') {
    const coins = Number(body.coins ?? 0);
    if (!Number.isSafeInteger(coins) || coins <= 0) {
      throw new Error('Invalid coin amount');
    }
    const country = String(body.country_code ?? 'US').toUpperCase();
    // Authoritative price from `coin_packages` + `coin_package_prices` —
    // never trust the client's amount, otherwise a caller could underpay.
    const { data: pkg } = await serviceClient
      .from('coin_packages')
      .select('"Id","PriceAmount"')
      .eq('CoinAmount', coins)
      .maybeSingle();
    if (!pkg) {
      throw new Error('Unknown coin package');
    }
    // Native regional price (GHS/NGN/KES/…), falling back to USD.
    const { data: native } = await serviceClient
      .from('coin_package_prices')
      .select('price, currency')
      .eq('package_id', pkg['Id'])
      .eq('country_code', country)
      .maybeSingle();
    const price = native ? Number(native.price) : Number(pkg['PriceAmount']);
    const currency = native ? String(native.currency).toLowerCase() : 'usd';
    const amountCents = Math.round(price * 100);
    if (!Number.isSafeInteger(amountCents) || amountCents <= 0) {
      throw new Error('Invalid coin package price');
    }
    const session = await stripe.checkout.sessions.create({
      mode: 'payment',
      client_reference_id: userId,
      metadata: { mode: 'coins', coins: String(coins), country_code: country },
      line_items: [{
        quantity: 1,
        price_data: {
          currency,
          unit_amount: amountCents,
          product_data: { name: `${coins} EcoCast Coins`, description: `Top up ${coins} coins for gifts and tips.` },
        },
      }],
      success_url: successUrl,
      cancel_url: cancelUrl,
    });
    return { url: session.url ?? '' };
  }

  if (mode === 'premium') {
    const yearly = body.yearly === true;
    const priceId = yearly
      ? Deno.env.get('STRIPE_PRICE_PREMIUM_YEARLY') ?? ''
      : Deno.env.get('STRIPE_PRICE_PREMIUM_MONTHLY') ?? '';
    if (!priceId) {
      throw new Error('Premium price is not configured');
    }
    const session = await stripe.checkout.sessions.create({
      mode: 'subscription',
      client_reference_id: userId,
      metadata: { mode: 'premium', yearly: String(yearly) },
      line_items: [{ price: priceId, quantity: 1 }],
      // user_id rides on the subscription so `customer.subscription.*`
      // webhooks can resolve the EcoCast account without a DB lookup.
      subscription_data: {
        metadata: { mode: 'premium', yearly: String(yearly), user_id: userId },
      },
      success_url: successUrl,
      cancel_url: cancelUrl,
    });
    return { url: session.url ?? '' };
  }

  throw new Error('Unknown checkout mode');
}

async function handleWebhookEvent(event: Stripe.Event) {
  // Full refunds reverse the credited coins exactly-once (server-side
  // lookup by payment intent against the coin_purchases ledger).
  if (event.type === 'charge.refunded') {
    const charge = event.data.object as Stripe.Charge;
    const isFullRefund = charge.amount_refunded >= charge.amount;
    if (isFullRefund && charge.payment_intent) {
      await assertRpcSuccess('refund_stripe_coin_purchase', {
        p_payment_intent: charge.payment_intent,
      });
    }
    return { received: true };
  }

  // ── Premium subscription lifecycle ──────────────────────────────────
  // Renewals / status changes / cancellations must reach the DB or premium
  // access never expires (the pre-existing bug: only checkout.completed was
  // handled). The user is resolved from the subscription metadata written at
  // checkout-creation time.
  if (
    event.type === 'customer.subscription.updated' ||
    event.type === 'customer.subscription.created'
  ) {
    const sub = event.data.object as {
      id: string;
      metadata: Record<string, string>;
      status?: string;
      current_period_end?: number | null;
      customer?: string | null;
    };
    const userId = sub.metadata?.user_id;
    if (!userId) return { received: true, skipped: 'no_user' };
    const periodEnd = sub.current_period_end
      ? new Date(sub.current_period_end * 1000).toISOString()
      : null;
    await assertRpcSuccess('sync_subscription', {
      p_user_id: userId,
      p_plan: sub.metadata?.yearly === 'true' ? 'premium_verified_yearly' : 'premium_verified',
      p_status: sub.status ?? 'active',
      p_current_period_end: periodEnd,
      p_stripe_subscription: sub.id,
      p_stripe_customer: sub.customer ?? null,
    });
    return { received: true };
  }

  if (event.type === 'customer.subscription.deleted') {
    const sub = event.data.object as { id: string };
    await assertRpcSuccess('revoke_premium_by_subscription', {
      p_stripe_subscription: sub.id,
    });
    return { received: true };
  }

  if (event.type !== 'checkout.session.completed' &&
      event.type !== 'checkout.session.async_payment_succeeded') {
    return { received: true, skipped: event.type };
  }
  const session = event.data.object as Stripe.Checkout.Session;
  const userId = session.client_reference_id;
  const metadata = session.metadata ?? {};
  if (!userId) return { received: true, skipped: 'no_user' };

  if (metadata.mode === 'coins') {
    // Checkout completion alone does not prove an asynchronous payment settled.
    // Stripe may emit checkout.session.completed while payment_status is unpaid.
    // Credit only paid sessions, including later async_payment_succeeded events.
    if (session.payment_status !== 'paid') {
      return { received: true, skipped: 'payment_not_paid' };
    }
    await assertRpcSuccess('record_stripe_coin_purchase', {
      p_user_id: userId,
      p_coin_amount: Number(metadata.coins ?? 0),
      p_stripe_session: session.id,
    });
    // Link the payment intent so `charge.refunded` can find this credit.
    if (session.payment_intent) {
      await assertRpcSuccess('record_coin_purchase_payment_intent', {
        p_session_id: session.id,
        p_payment_intent: session.payment_intent as string,
      });
    }
  } else if (metadata.mode === 'premium') {
    const stripe = getStripe();
    const subscriptionId = typeof session.subscription === 'string'
      ? session.subscription
      : session.subscription?.id;
    if (!subscriptionId) throw new Error('Stripe Checkout completed without a subscription id.');
    const subscription = await stripe.subscriptions.retrieve(subscriptionId);
    const periodEnd = new Date(subscription.current_period_end * 1000).toISOString();
    await assertRpcSuccess('grant_premium', {
      p_user_id: userId,
      p_plan: metadata.yearly === 'true' ? 'premium_verified_yearly' : 'premium_verified',
      p_stripe_session: session.id,
      p_period_end: periodEnd,
      p_stripe_subscription: subscription.id,
      p_stripe_customer: typeof session.customer === 'string' ? session.customer : session.customer?.id ?? null,
      p_status: subscription.status,
    });
  }
  return { received: true };
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return text('Method not allowed', 405);
  const signature = req.headers.get('stripe-signature');

  // ── Webhook path (signed events from Stripe) ─────────────────────────
  if (signature) {
    if (!webhookSecret) {
      return text('Webhook secret is not configured', 500);
    }
    let event: Stripe.Event;
    try {
      const payload = await req.text();
      event = await getStripe().webhooks.constructEventAsync(
        payload, signature, webhookSecret, undefined, cryptoProvider,
      );
    } catch {
      return text('Invalid webhook signature', 400);
    }
    try {
      const result = await handleWebhookEvent(event);
      return json(result);
    } catch (err) {
      return json({ error: `Webhook handling failed: ${(err as Error).message}` }, 500);
    }
  }

  // ── Checkout creation path (signed-in app user) ──────────────────────
  try {
    const token = req.headers.get('authorization')?.replace('Bearer ', '') ?? null;
    const user = await userFromToken(token);
    if (!user) {
      return Response.json({ error: 'Not authenticated' }, { status: 401 });
    }
    if (!stripeSecret) return json({ error: 'Payments are not configured yet.' }, 503);
    const body = await req.json();
    const { url } = await createCheckoutSession(body, user.id);
    return json({ url });
  } catch (err) {
    return json({ error: (err as Error).message }, 400);
  }
});
