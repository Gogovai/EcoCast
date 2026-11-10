# Payment rollout and creator payout policy

Coin purchases and creator payouts use different units. The native coin store
quotes real provider amounts and currencies; gifts, super chats, and fan-club
shares attribute 70% of spent coin units to the creator and 30% to the platform.
Those earning credits are not USD or another fiat currency.

The payment migration preserves historical balances and requests. It returns
`earnings_unit=coin_credits`, no cash currency, and `payouts_enabled=false` in
wallet snapshots. New withdrawals and administrative approval fail with
`payouts_not_configured`. Retrying a previously accepted request returns the
original request without a second debit. An administrator can reject a pending
legacy request to return its reserved credits exactly once.

`creator_payout_configuration` is empty by default and accessible only to the
service role. It can record an owner-approved currency, currency precision,
minor units per earning credit, and historical reconciliation version. There is
deliberately no enable flag. Inserting a policy or adding provider credentials
does not activate cash payouts.

Before any future payout activation, obtain the owner's explicit redemption
policy and review a separate migration that reconciles historical earning
balances and pending requests without guessing rates or rewriting history.
The enabled flow must bind a cash currency and immutable rate to each withdrawal,
store the credit quantity consumed, use that same quantity for reserve returns,
and verify the payout destination and provider settlement. Neither coin-package
prices nor provider API credentials establish a redemption policy.

Deploy the payment migration and both matching Edge handlers together while
checkout is paused. The migration revokes retired settlement RPCs; an older
handler must not run against the replacement ledger. Restore checkout only
after signed test-mode webhook settlement, refund retries, and configured
native prices have been verified. Publish the matching client to show earning
credits and the payout lock. Old clients remain unable to create or approve
cash withdrawals because the database gate is authoritative.

Local verification (synthetic fixtures only):

```sh
python3 supabase/tests/payment_ledger_integration.py --container ecocast-security-audit --database ecocast_payments_audit
deno test --allow-env supabase/functions/_shared/payment_validation_test.ts supabase/functions/_shared/payment_boundaries_test.ts
flutter test --concurrency=1 test/wallet_payment_safety_test.dart test/send_gift_split_test.dart
```

No migration, deployment, provider charge, refund, transfer, or payout is
authorized by this document; it describes the later coordinated rollout.
