# EcoCast — deferred owner-only credentials and provider release steps

**Checkpoint:** 2026-11-07. No secrets were generated, guessed, exposed, or committed during the web-first remediation. This file is only a secure handoff checklist; never put real credentials, webhook signatures, tokens, keystores or passwords in the repository.

## Paystack + Mobile Money (owner later)

**Location:** EcoCast production **Supabase project** `rxhtbajuimtfnjbqhfji` → Project Settings → Edge Functions → Secrets. The Edge Function `mobile-money-checkout` is active (v34) with existing signed webhook verification, but **no sandbox success/refund test was performed in this remediation**.

- Configure the Paystack **secret key** (`PAYSTACK_SECRET_KEY`) securely in the relevant environment when the merchant account is ready. Retain all existing signing/HMAC checks; do not paste keys into Flutter, GitHub source or chats.
- Confirm any app-required FX, pricing, beneficiary, currency and webhook settings against the Paystack integration setup in [PAYMENTS_PUSH_SETUP.md](PAYMENTS_PUSH_SETUP.md), the source and the provider dashboard. Do not invent country/currency values.
- Configure the Paystack webhook to the Supabase endpoint `https://rxhtbajuimtfnjbqhfji.supabase.co/functions/v1/mobile-money-checkout` from the merchant dashboard, using the provider-required signed request.
- After credentials exist, use **sandbox only** to test pending → success, failed charge, duplicated `charge.success`, delayed retry, refunded transactions and idempotent coin balance updates; verify provider receipts vs `coin_purchases`, `coins` and wallets.
- `stripe-checkout` is a separate provider; changing Paystack keys does not validate Stripe flows.

## Android Play Store (owner later)

**Location:** Owner's Google Play Console and local Android signing setup, not Supabase SQL.

- Create/select the Play Console app, package id, privacy declarations, policies and store listing.
- Keep **Android keystore**, key aliases, signing passwords, service-account JSON, Firebase private keys and Play Console credentials out of Git. Use a secure password manager or deployment secrets manager.
- When ready in VS Code: install the Flutter/Android toolchain, verify package/app identity, generate or configure an upload key and `android/key.properties` as described in the existing [PLAY_STORE_CHECKLIST.md](PLAY_STORE_CHECKLIST.md), build signed AAB, run release tests and submit in Play Console. Never generate a production upload key inside this repo on an untrusted machine.
- iOS App Store signing, APNs, native builds and Windows distribution are outside the current web-first scope.

## Do not confuse these with web-release blockers

Flutter `flutter analyze`, `flutter test`, web build and browser E2E **do not require** the Paystack merchant secret or Play signing key. Stage and fix normal web/backend paths first. Real LiveKit Cloud worker deployment **does** require separate LiveKit service access, and Google OAuth approval may require Google Cloud settings. The authenticated privacy migration, financial Super Chat restoration and private recording storage require staging validation even though the Paystack key is deferred.

**Never certify payments as working solely because an Edge Function is active.**
