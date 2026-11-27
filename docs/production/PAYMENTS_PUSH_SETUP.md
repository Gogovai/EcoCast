# EcoCast — Payments & Push Notifications Setup

**Status:** Setup guide only. Payment credentials and live provider configuration are not provisioned in this repository; payment checkout must remain disabled until the owner configures and tests them.
This is an operational/deployment guide (dashboard work + secrets), not a
feature spec. Historical snapshots live under `SPRINT*_REPORT.md` / the
`PRODUCTION_READINESS_REPORT.md`; see `README.md` in this directory for the
document index.

This guide covers everything needed to go live with **Stripe** (coin top-ups
+ Premium Verified subscriptions), **Paystack mobile money** (GHS coin
top-ups), and **push notifications** (FCM for Android/web, APNs for iOS).
All code and migrations are in the repo; the steps below are the
dashboard/deployment work.

---

## 1. Apply the database migrations

From `flutter/supabase` (link to the target project first — see
`ENVIRONMENTS.md` for the dev/staging/prod policy):

```bash
supabase db push
```

The authoritative migrations for payments & push are:

| Migration | Contents |
|---|---|
| `20260805050000_add_payments_and_push.sql` | Stripe checkout — `subscriptions`, `push_tokens`, `record_stripe_coin_purchase` (idempotent per Stripe session), `grant_premium` — both webhook-only (service_role) |
| `20260822000000_paystack_mobile_money.sql` | Paystack mobile money — `coin_purchases` pending ledger, `record_paystack_charge`, `complete_paystack_charge` (amount-verified, exactly-once), `refund_paystack_charge` |
| `20260823000000_native_coin_pricing.sql` · `20260824000000_more_native_coin_pricing.sql` · `20260825000000_sync_pricing_region.sql` | `coin_packages` + `coin_package_prices` — the **server-side** price catalog (USD base + native regional rows) |
| `20260815000000_sprint11_notifications.sql` | `notifications` table, `notify_user` (the sole writer), `push_tokens` RLS |
| `20260827000000_push_delivery.sql` | The push pipeline — `pg_net` install, `app_secrets` (deny-all RLS), `get_app_secret`, `trg_notify_push` trigger |
| `20260826000000_fix_send_gift_split.sql` (+ `20260826020000_harden_send_gift.sql`) | Gift economy — 70/30 creator/platform split, atomic debit, rate limit (related; not payments) |

> Security: the credit/grant RPCs are `SECURITY DEFINER` and **revoked from
> `authenticated`** — app users can never credit themselves or self-grant
> premium. Only the webhooks (service_role) may call them.

---

## 2. Stripe

### 2.1 Secrets

```bash
supabase secrets set \
  STRIPE_SECRET_KEY=sk_live_... \
  STRIPE_WEBHOOK_SECRET=whsec_... \
  STRIPE_PRICE_PREMIUM_MONTHLY=price_... \
  STRIPE_PRICE_PREMIUM_YEARLY=price_... \
  APP_URL=https://ecocast.vercel.app
```

Create the two recurring **Price** objects in the Stripe dashboard for
Premium Verified (e.g. $4.99/mo and $49.99/yr) and paste their ids into the
`STRIPE_PRICE_PREMIUM_*` secrets.

**Coin pricing is resolved server-side — never from the client.** The client
only sends the coin package amount it wants (`coins`) plus its
`country_code`. `stripe-checkout` looks the package up in `coin_packages`
(by `CoinAmount`), then charges the native regional price from
`coin_package_prices` for the caller's country (falling back to the USD
`PriceAmount`). A client-supplied amount is never charged, so a caller
cannot underpay.

### 2.2 Deploy the function

```bash
supabase functions deploy stripe-checkout
```

The function is configured with `verify_jwt = false` (in `config.toml`)
because Stripe webhooks carry no JWT. The checkout-creation path
authenticates the caller's JWT server-side and rejects unauthenticated
requests, so disabling the gateway JWT check only affects the webhook path.

### 2.3 Webhook endpoint

In the Stripe dashboard → Developers → Webhooks, add an endpoint:

```
https://<project-ref>.supabase.co/functions/v1/stripe-checkout
```

Subscribe to **`checkout.session.completed`**, **`checkout.session.async_payment_succeeded`**, **`charge.refunded`**, **`customer.subscription.created`**, **`customer.subscription.updated`**, and **`customer.subscription.deleted`**, and
copy the signing secret (`whsec_...`) into `STRIPE_WEBHOOK_SECRET`.

- `checkout.session.completed` → credits coins via
  `record_stripe_coin_purchase` (idempotent per Stripe session) or grants
  Premium via `grant_premium`; the payment intent is linked so refunds can
  be traced.
- `charge.refunded` (full refund) → reverses the credit via
  `refund_stripe_coin_purchase` (looks up the original `coin_purchases`
  ledger row by payment intent).

### 2.4 Client flow (already implemented)

- Wallet / verification page calls `PaymentRepository.createCoinCheckout` /
  `createPremiumCheckout` → Edge Function returns `{ url }` → opened in the
  OS browser. Stripe returns coin purchases to `APP_URL/#/wallet` and
  premium purchases to `APP_URL/#/profile`.
- The webhook credits coins or grants Premium on completion; the wallet
  snapshot updates via Realtime.
- If the function or secrets aren't deployed, the app surfaces
  `PaymentUnavailableException` ("Payments are not configured yet") instead
  of crashing.

---

## 3. Paystack / mobile money (GHS)

### 3.1 Secrets

```bash
supabase secrets set \
  PAYSTACK_SECRET_KEY=sk_live_... \
  PAYSTACK_FX_GHS="$PAYSTACK_FX_GHS"
```

- `PAYSTACK_SECRET_KEY` — the Paystack secret key (also used to sign
  webhooks when `PAYSTACK_WEBHOOK_SECRET` is unset).
- `PAYSTACK_WEBHOOK_SECRET` — optional; falls back to `PAYSTACK_SECRET_KEY`.
- `PAYSTACK_FX_GHS` — USD→GHS fallback rate, used **only** when a package
  has no GHS price row for the caller's country or Ghana. Configure the rate
  before offering USD-priced packages through mobile money.

**GHS pricing is resolved server-side too.** The client sends `coins`,
`provider` (`mtn` | `vodafone` | `tigo`), `phone`, and `country_code` — the
amount is never client-supplied. `mobile-money-checkout` resolves the price
from `coin_package_prices` (native GHS row for the caller's country → the
GH row → USD×FX fallback) and charges that in pesewas.

### 3.2 config.toml — webhook without JWT

```toml
[functions.mobile-money-checkout]
verify_jwt = false
```

Paystack's webhook carries no Supabase JWT; the function verifies the
`x-paystack-signature` itself (HMAC-SHA-512 over the raw body) before
processing anything, so disabling the gateway JWT check is safe. The create
and status paths still authenticate the caller's JWT.

### 3.3 Deploy the function

```bash
supabase functions deploy mobile-money-checkout
```

### 3.4 Webhook endpoint

In the Paystack dashboard → Settings → API Keys & Webhooks, set the webhook
URL:

```
https://<project-ref>.supabase.co/functions/v1/mobile-money-checkout
```

Events handled:

- `charge.success` → `complete_paystack_charge` — verifies the webhook
  amount against the pending `coin_purchases` ledger row (amount mismatch is
  rejected; the charge stays pending) and credits coins **exactly once**
  (already-completed rows are no-ops on replay).
- A full `refund.processed` reverses the credit or closes a pending purchase.
  Partial refunds produce a reconciliation warning. The operator must reconcile
  the coin balance for those refunds.

### 3.5 Client flow (already implemented)

- Wallet page → `PaymentRepository.createMobileMoneyCheckout` → the function
  writes the pending ledger row and initiates the Paystack charge, returning
  `{ reference }`; the user confirms on the USSD/STK push.
- The app polls `{ mode: 'status', reference }` (ownership-scoped to the
  initiating user) until success/failure.

---

## 4. Push notifications

The delivery chain is fully implemented and verified end-to-end:

```
DB event → notify_user → notifications row
     ↓  trg_notify_push (AFTER INSERT, best-effort)
pg_net (async HTTP, service-role secret)
     ↓
push-notify  (Bearer PUSH_NOTIFY_SECRET — users cannot call it)
     ↓
FCM (Android/web) · APNs (iOS) → device
```

### 4.1 Server secrets

```bash
supabase secrets set \
  FCM_SERVER_KEY=AAAA... \
  APNS_KEY_ID=... \
  APNS_TEAM_ID=... \
  APNS_AUTH_KEY="-----BEGIN PRIVATE KEY-----..." \
  APNS_BUNDLE_ID=com.ecocast.ecocast \
  APNS_SANDBOX=true
```

- `FCM_SERVER_KEY` — Firebase Cloud Messaging server key (Android/web
  delivery). Until this is set, the pipeline runs and returns a per-device
  `fcm-not-configured` failure instead of crashing.
- `APNS_*` — Apple push credentials. `APNS_AUTH_KEY` is the **.p8 private
  key contents** (PKCS#8, `BEGIN PRIVATE KEY`). It lives **only** as a
  Supabase project secret — never in Git or Flutter source.
- `APNS_SANDBOX=true` for dev builds (uses `api.sandbox.push.apple.com`).
- `PUSH_NOTIFY_SECRET` — a dedicated push secret (generated at setup, stored
  in the `app_secrets` DB table) so the database never holds the
  service-role key. The function accepts it **or** the service-role key.

### 4.2 Deploy the function

```bash
supabase functions deploy push-notify
```

### 4.3 Client (already implemented — `fcm_service.dart`)

The app wires everything automatically at startup (after Supabase init):

1. `Firebase.initializeApp()` — graceful if `google-services.json` is not
   yet present (push activates automatically once it is dropped in).
2. Request `POST_NOTIFICATIONS` permission (Android 13+).
3. Get the device token and call
   `register_push_token(token, 'android' | 'ios')` — **only once an
   authenticated Supabase user exists** (the RPC is auth-scoped).
4. Token refresh (`onTokenRefresh`) → re-registers.
5. Sign-out → `unregister_push_token`.

Config files:

- **Android:** `flutter/android/app/google-services.json` (Firebase console,
  Android package **`com.ecocast.ecocast`**). The Gradle
  `google-services` plugin applies automatically when the file exists.
- **iOS:** `flutter/ios/Runner/GoogleService-Info.plist`; the Push
  capability + `aps-environment` entitlements are already in
  `Runner.entitlements` (development) / `Runner-Release.entitlements`
  (production), and `remote-notification` is in `Info.plist`.

---

## 5. Verification checklist

- [ ] Linked to the correct Supabase project (see `ENVIRONMENTS.md` — never
      run dev SQL tests against production)
- [ ] `supabase db push` applied (payments/push migrations from §1)
- [ ] Stripe: secrets + price ids set; `stripe-checkout` deployed; webhook
      created for `checkout.session.completed` + `charge.refunded`
- [ ] Paystack: secrets set; `mobile-money-checkout` deployed;
      `verify_jwt = false` in `config.toml`; webhook created in Paystack
      dashboard; invalid-signature and amount-mismatch rejection tested;
      replay confirmed no double credit
- [ ] FCM server key set; `push-notify` deployed; `PUSH_NOTIFY_SECRET`
      provisioned in `app_secrets`
- [ ] `google-services.json` / `GoogleService-Info.plist` added
- [ ] APNs: `.p8` key + Key ID + Team ID provisioned as secrets (never in
      Git); `APNS_SANDBOX=true` for dev
- [ ] Google / Apple OAuth providers enabled in the Supabase dashboard
