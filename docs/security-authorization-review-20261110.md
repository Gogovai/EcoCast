# EcoCast authorization differential review — 2026-11-10

> Subsequent release update: the feed/privacy, creator and Storage migrations were applied after Supabase confirmation; their local filenames match hosted versions `20261110104816`, `20261110104854` and `20261110104944`, with identical reviewed SQL bytes. The public-topic migration was declined at confirmation and remains pending. See [the production post-check record](production/SECURITY_DEPLOYMENT_2026-11-10.md). The review/preflight statements below describe their original pre-apply point in time.

## Decision and scope

The four security migrations below are verified locally and ready for independent
release review. No production mutations, deploys, commits or pushes were performed
by this review. The baseline is branch `fix/general-audit-security-release-20261109`,
HEAD `9e85bc2`; the four files are pending additions, totaling 674 SQL lines.

| Severity of unresolved confirmed findings in these four files | Count |
| --- | ---: |
| Critical / high / medium / low | 0 |

The change is high risk because it governs signup, paid badges, Storage and
privileged discovery functions. Confidence is high for the tested authorization
paths, conditional for a complete production release because platform HTTP and
Realtime transports and the full historical migration chain were not replayed.
Payment, comment and Scripture migrations have separate owners and are outside
this decision.

## Changes and blast radius

| Migration | Concrete effect | Direct application consumers |
| --- | --- | --- |
| `20261110104816_protect_personal_feed_and_discovery_aggregates.sql` | Cache only ranking IDs/scores, recheck current visibility on each feed read, use explicit public projections, limit public aggregate counts and search suggestions | Seven RPCs; nine callsites across podcast/live/profile/creator repositories |
| `20261110104854_secure_creator_authorization.sql` | Signup always provisions Listener; only safe creator settings columns remain client writable | Signup trigger; creator profile upsert at `creator_profile_repository.dart:542`; eight creator-profile reads remain allowed |
| `20261110104944_require_existing_account_for_storage_access.sql` | Restrictive policy requires the JWT subject to still exist in Auth, in addition to existing owner/subscriber/reviewer permissions | Every authenticated Storage operation; anon public reads and service-role access retain their existing permissions |
| `20261109171228_protect_public_topic_aggregates.sql` | Hide raw search counters, restrict topic maintenance and rebuild public-only tags; refresh on visibility, publication, tag, parent and deletion changes | Three maintenance functions and two triggers; search, topic and trending RPC consumers |

Historical context: the original signup function came from `20260804000000_connect_user_profiles.sql`;
topic maintenance from `20260807000000_sprint3_discover.sql`; public profile stats
and search were extended in subsequent migrations. The original broad grants and
definer functions allowed metadata-selected creator privileges, owner-selected
verification fields, stale deleted-account Storage access and private aggregate
information. New migrations preserve historical files and existing users.
The review checked current callers, underlying policy/function definitions and
the actual production catalog, rather than relying only on the new SQL text.

## Verification

Only disposable local PostgreSQL 17 databases were used for fixture writes.
Every test database was dropped; fixture tests use rollback as well.

| Regression set | Before fix | After fix, including migration reapplication |
| --- | --- | --- |
| Creator authorization | 12 expected failures demonstrate the bypasses | 26 passed |
| Deleted-account Storage | 10 expected failures demonstrate the stale-JWT access | 28 passed |
| Existing premium badge lifecycle | Existing behavior retained | 5 passed |
| Feed/discovery/topics/raw-search privacy | Targeted original defects reproduced in prior audit | 48 assertions plus two explicit unauthorized cache mutation denials passed |

All four migrations were applied twice in the local harness. Actual production
definitions of the seven discovery RPCs and three topic maintenance functions
were also replayed into an isolated fixture before applying the new definitions
twice: all 48 assertions and two mutation denials passed. This checks replacement
signature compatibility against current production, in addition to the fixture.
A separate two-session PostgreSQL test changed both public parents to private
while sharing tags in reversed array order; no stale private topic counts or
deadlock remained. Tag advisory locks now use deterministic tag order.

Repeatable commands and fixture limitations are recorded in
`flutter/supabase/tests/AUTHORIZATION_REGRESSIONS.md`. `git diff --check` passed.
No Flutter command was run by this reviewer.

## Read-only production compatibility preflight

Project `rxhtbajuimtfnjbqhfji` (EcoCast) was inspected through read-only catalog
queries on 2026-11-10. Production is PostgreSQL 17.6. None of these four versions
is already applied; the latest recorded version is `20261109100823`.
Required relation columns, existing function argument/return signatures,
`hashtags UNIQUE(tag)`, cache `PRIMARY KEY(user_id)`, creator profile columns and
the current Storage policy shapes match the migration assumptions.
No explicit column ACL exists on any of the four privilege-targeted tables, so
table revocations do not leave an unexpected client column grant behind.
Schema `ecocast_private` and its helper are currently absent.

Safe counts at preflight: recommendation cache 0 rows, hashtag index 0 rows,
raw search trends 3 rows. No recommendations, search text, account records or
other user data were exported. Catalog-only prior definitions, grants and
policies are saved at `/tmp/ecocast-security-catalog-before-20261110.json`;
prior discovery/topic definitions are additionally saved as SQL at
`/tmp/ecocast-security-prior-functions-20261110.sql`. These temporary files should
be retained by the release owner until post-release verification is complete.

## Production sequence and recovery

1. Independently review the exact four SQL files and confirm no concurrent
   catalog/migration change since the preflight. Capture fresh catalog DDL/ACL
   state if another release has touched them. Review payment/comment/Scripture
   separately; do not include those files in an unrelated privacy rollout.
2. Apply each migration transactionally through the normal migration mechanism,
   in timestamp order. The feed/privacy migration intentionally deletes only the derived
   recommendation cache; it regenerates on reads. `171228` rebuilds only the
   derived hashtag index. No source media, searches, listening data, users or
   billing records are deleted or rewritten.
3. Inspect post-change catalog permissions, function definitions, Storage policy
   and security advisors. Use read-only public RPC smoke checks for expected
   response shapes; verify sign-in/signup, creator settings upsert, owner upload,
   subscriber/reviewer reads and stale-account denial with controlled staging
   accounts. Do not run these fixture-writing SQL tests on production.
4. A failed migration transaction rolls back its function, policy, privilege and
   derived-index changes together. If recovery is needed after a successful
   migration, use the saved catalog definitions and ACLs for a reviewed forward
   repair. Do not blindly restore the known insecure old privileges/functions.
   The cache can remain empty and regenerate; the hashtag index can be rebuilt
   from current sources. There is no need to export or restore private cache
   payloads. Dropping the new Storage restrictive policy reopens deleted-account
   access and is a security-reducing emergency action, not a routine rollback.

## Compatibility limits and retained behavior

- Current legitimate creator/admin roles and existing badges are preserved.
  Previously forged roles or badges are not retroactively revoked; an authorized
  investigation would need to distinguish legitimate historical approvals.
- Existing Storage signed URLs retain their expiry; a policy change cannot
  revoke a signature already issued. The liveness helper verifies account
  existence, not individual session revocation or administrative suspension.
- Raw `search_trends` Realtime row events cease when client SELECT is revoked.
  The application still receives safe aggregated search trends through the RPC;
  refresh follows provider invalidation/rebuild. The obsolete raw subscription
  should be removed by the provider owner during final integration.
- Room titles and room metadata are already public discovery concepts; the
  preexisting `live_sessions` profile count is retained. No new private room
  publication model was invented during this focused patch.
- Topic counting remains a row-trigger aggregate optimized for the app's current
  catalog size. PostgreSQL can abort conflicting multi-row transactions with a
  deadlock under adversarial update order; aborted transactions roll back all
  source/index changes. Deterministic advisory tag order covers the tested
  shared-tag concurrency path, but this is not a general workload/load test.

Review techniques: focused differential review, one-hop caller inventory,
security-definer/search-path and least-privilege review, malformed/null/extreme
parameter probes, stale authorization/cache probes, before/after regression
proofs, migration reapplication and read-only production catalog comparison.

## Independent payment boundary review

The release owner subsequently requested an independent final review of
`20261109170229_harden_payment_settlement_and_withdrawal_retries.sql`, both payment
Edge handlers, and `_shared/payment_validation.ts`. No confirmed new security
regression was found in this scope. This is a code/security assessment; financial
deployment still requires the payment owner's coordinated SQL/Edge/client rollout.
The payment owner reports 40 actual PostgreSQL checks and 27 Deno checks passed;
their source and assertions were inspected without redundantly rerunning them.

- At migration lines 179–186, all four ledger RPCs revoke PUBLIC, anon and
  authenticated EXECUTE and grant only service_role. In particular,
  `record_verified_stripe_purchase` cannot be reached directly by the app.
  It locks the purchase, preserves its owner/coin amount/existing known quote and
  intent, and never credits coins itself (lines 54–81). Existing completed and
  fully refunded rows retain their status and are not credited twice.
- The Stripe handler verifies webhook signatures before processing; paid coin
  sessions are retrieved from Stripe and bound to the account, mode, coin
  metadata, provider amount/currency and intent before ledger settlement
  (`stripe-checkout/index.ts:270`). Historical refunds retrieve and validate the
  paid session before filling an unknown quote (`:197`). Refund identities and
  amounts come from Stripe's refund API, not caller-provided charge totals.
- The Paystack handler verifies the legacy or timestamped HMAC boundary, resolves
  app users through Auth, scopes status requests to the stored owner, records
  server-owned Ghana quotes before initiating charges, and re-fetches successful
  charges/refunds from Paystack before settlement. The shared timestamped parser
  rejects stale/duplicate timestamps and does not fall back to a legacy header
  when a dedicated signing secret is configured.
- Settlement and refund use the same purchase-then-wallet lock order. Provider
  refund IDs are unique, cumulative refunded amount is bounded, reversal uses
  cumulative proportional coins, pre-settlement refunds reduce later credit, and
  spent reversed coins are retained as debt against later top-ups. Withdrawals
  lock the caller's wallet and bind the request UUID to its original amount and
  owned payout method, preventing retries from spending the balance twice.
- Read-only production catalog checks confirmed no explicit column ACLs on the
  seven targeted financial tables, matching legacy RPC signatures and existing
  nonnegative coin/creator-wallet constraints. No financial rows were read or
  mutated by this review.

The eight ledger callsites in the two Edge handlers plus the client withdrawal
call now use the new RPC contracts. Legacy settlement RPCs lose service-role
EXECUTE (migration lines 187–191), and the old withdrawal RPC loses authenticated
EXECUTE; applying the SQL independently of current deployed callers interrupts
those callers. This is a known rollout dependency, not a newly discovered
authorization bypass. History checked: the prior payment handlers were last
changed by `bdc0bcb` (payment webhook/type repairs). No changes were made to the
payment owner's frozen source during this independent review.

## Final payout-unit correction

A later review found that the historical 70/30 gift attribution stores coin
credits in creator balances; it never establishes a cash redemption rate.
The final payment migration therefore preserves balances and existing requests,
returns explicit credit units with no cash currency, and rejects new cash
withdrawals and administrative approval even when a configuration row exists.
Legacy request replay is read-only. Rejection locks the original request and
returns its reserved credits once. Client table mutation and legacy withdrawal
RPC access remain revoked. Wallet/analytics displays identify credits; the admin
view withholds unverified and mixed-currency totals and disables approval.

A separate final read-only review of these SQL/client boundaries found no
confirmed material bypass. The payment owner's final isolated PostgreSQL run
passed 53 checks, including concurrent reserve return and the actual 500-coin
gift producing 350 earning credits without declaring cash value; the unchanged
provider handlers passed 27 Deno checks. These are local results, not actual
transfers. Enabling payouts requires an approved redemption currency/rate,
historical reconciliation and a separately reviewed conversion/activation
release; credentials or a configuration flag alone cannot activate this path.
