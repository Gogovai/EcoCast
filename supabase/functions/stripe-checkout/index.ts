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
const webhookSecret = Deno.env.get('STRIPE_WEBHOOK_SECRET') ?? '';
const appUrl = Deno.env.get('APP_URL') ?? 'https://ecocast.app';

let stripeClient: Stripe | null = null;

function getStripeClient(): Stripe {
  if (!stripeSecret) throw new Error('Stripe is not configured yet.');
  stripeClient ??= new Stripe(stripeSecret, { apiVersion: '2024-06-20' });
  return stripeClient;
}

const serviceClient = createClient(
  Deno.env.get('SUPABASE_URL') ?? '',
  Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  { auth: { persistSession: false } },
);

function assertRpcSuccess(label: string, result: { data: unknown; error: { message: string } | null }) {
  if (result.error) throw new Error(`${label} failed: ${result.error.message}`);
  if (result.data && typeof result.data === 'object' &&
      (result.data as Record<string, unknown>).ok === false) {
    const reason = (result.data as Record<string, unknown>).reason;
    throw new Error(`${label} rejected: ${String(reason ?? 'unknown_reason')}`);
  }
  return result.data;
}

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
  const { data, error } = await client.auth.getUser();
  return error ? null : data.user;
}

async function createCheckoutSession(
  body: Record<string, unknown>,
  userId: string,
): Promise<{ url: string }> {
  const mode = body.mode;
  const successUrl = `${appUrl}/payment/success?session_id={CHECKOUT_SESSION_ID}`;
  const cancelUrl = `${appUrl}/payment/cancel`;

  if (mode === 'coins') {
    const coins = Number(body.coins ?? 0);
    if (coins <= 0) {
      throw new Error('Invalid coin amount');
    }
    const country = String(body.country_code ?? 'US').toUpperCase();
    // Authoritative price from `coin_packages` + `coin_package_prices` —
    // never trust the client's amount, otherwise a caller could underpay.
    const { data: pkg } = await serviceClient
      .from('coin_packages')
      .select('"Id","PriceAmount"')
      .eq('"CoinAmount"', coins)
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
    if (amountCents <= 0) {
      throw new Error('Invalid coin package price');
    }
    const session = await getStripeClient().checkout.sessions.create({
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
    const session = await getStripeClient().checkout.sessions.create({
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
      const refunded = await serviceClient.rpc('refund_stripe_coin_purchase', {
        p_payment_intent: charge.payment_intent,
      });
      assertRpcSuccess('refund_stripe_coin_purchase', refunded);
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
    const synced = await serviceClient.rpc('sync_subscription', {
      p_user_id: userId,
      p_plan: sub.metadata?.yearly === 'true' ? 'premium_verified_yearly' : 'premium_verified',
      p_status: sub.status ?? 'active',
      p_current_period_end: periodEnd,
      p_stripe_subscription: sub.id,
      p_stripe_customer: sub.customer ?? null,
    });
    assertRpcSuccess('sync_subscription', synced);
    return { received: true };
  }

  if (event.type === 'customer.subscription.deleted') {
    const sub = event.data.object as { id: string };
    const revoked = await serviceClient.rpc('revoke_premium_by_subscription', {
      p_stripe_subscription: sub.id,
    });
    assertRpcSuccess('revoke_premium_by_subscription', revoked);
    return { received: true };
  }

  if (event.type !== 'checkout.session.completed') {
    return { received: true, skipped: event.type };
  }
  const session = event.data.object as Stripe.Checkout.Session;
  const userId = session.client_reference_id;
  const metadata = session.metadata ?? {};
  if (!userId) return { received: true, skipped: 'no_user' };

  if (metadata.mode === 'coins') {
    const recorded = await serviceClient.rpc('record_stripe_coin_purchase', {
      p_user_id: userId,
      p_coin_amount: Number(metadata.coins ?? 0),
      p_stripe_session: session.id,
    });
    assertRpcSuccess('record_stripe_coin_purchase', recorded);
    // Link the payment intent so `charge.refunded` can find this credit.
    if (session.payment_intent) {
      const linked = await serviceClient.rpc('record_coin_purchase_payment_intent', {
        p_session_id: session.id,
        p_payment_intent: session.payment_intent as string,
      });
      assertRpcSuccess('record_coin_purchase_payment_intent', linked);
    }
  } else if (metadata.mode === 'premium') {
    const periodEnd = session.current_period_end
      ? new Date(session.current_period_end * 1000).toISOString()
      : null;
    const granted = await serviceClient.rpc('grant_premium', {
      p_user_id: userId,
      p_plan: metadata.yearly === 'true' ? 'premium_verified_yearly' : 'premium_verified',
      p_stripe_session: session.id,
      p_period_end: periodEnd,
      p_stripe_subscription: (session.subscription as string) ?? null,
      p_stripe_customer: (session.customer as string) ?? null,
      p_status: (session.subscription_status as string) ?? 'active',
    });
    assertRpcSuccess('grant_premium', granted);
  }
  return { received: true };
}

Deno.serve(async (req) => {
  const signature = req.headers.get('stripe-signature');

  // ── Webhook path (signed events from Stripe) ─────────────────────────
  if (signature) {
    if (!stripeSecret || !webhookSecret) {
      return Response.json({ error: 'Stripe webhook credentials are not configured yet.' }, { status: 503 });
    }
    let event: Stripe.Event;
    try {
      const payload = await req.text();
      event = getStripeClient().webhooks.constructEvent(payload, signature, webhookSecret);
    } catch (err) {
      return new Response(
        `Webhook signature verification failed: ${(err as Error).message}`,
        { status: 400 },
      );
    }
    try {
      const result = await handleWebhookEvent(event);
      return Response.json(result);
    } catch (err) {
      return Response.json(
        { error: `Webhook handling failed: ${(err as Error).message}` },
        { status: 500 },
      );
    }
  }

  // ── Checkout creation path (signed-in app user) ──────────────────────
  if (!stripeSecret) {
    return Response.json({ error: 'Stripe is not configured yet.' }, { status: 503 });
  }
  try {
    const token = req.headers.get('authorization')?.replace('Bearer ', '') ?? null;
    const user = await userFromToken(token);
    if (!user) {
      return Response.json({ error: 'Not authenticated' }, { status: 401 });
    }
    const body = await req.json();
    const { url } = await createCheckoutSession(body, user.id);
    return Response.json({ url });
  } catch (err) {
    return Response.json(
      { error: (err as Error).message },
      { status: 400 },
    );
  }
});
