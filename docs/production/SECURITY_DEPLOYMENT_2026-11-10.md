# Security deployment record — 10 November 2026

Project: EcoCast (`rxhtbajuimtfnjbqhfji`). Three independent patches were applied
through Supabase `apply_migration` after its required confirmations succeeded.
The earlier expired request did not execute. The public-topic patch was later
declined at confirmation and remains pending; the tool provided no further
reason. No payment, comment, Scripture, Edge Function or frontend release is
claimed by this record.

| Hosted version / local file prefix | Patch | Reviewed SQL SHA-256 |
| --- | --- | --- |
| `20261110104816` | `protect_personal_feed_and_discovery_aggregates` | `83f015b93b0c48362bf805eb41eadaa8631e67a51a8a0b91406ded6c58642125` |
| `20261110104854` | `secure_creator_authorization` | `d89ac7b910b6fe285854e480b3757d72551c3fbbf50f56192e6d367bfdbe2e3b` |
| `20261110104944` | `require_existing_account_for_storage_access` | `7868f272bac0236c4377623a6d752fcf780a8b0c617d68e754cd6905a30cc0ea` |

Supabase generated these versions. The three local migration files were renamed
to match, and the local regression runners/review references were updated.
Their reviewed SQL bytes and hashes are unchanged. Pending migrations have
earlier timestamps; do not blindly push all pending contracts or mark them
applied through migration-history repair. Use a reviewed coordinated rollout.

## Hosted post-checks

Read-only catalog checks confirmed:

- All three names/versions appear in the hosted migration ledger. The declined
  public-topic migration does not.
- Anonymous and authenticated roles cannot SELECT the recommendation cache;
  authenticated INSERT/UPDATE/DELETE is also denied. Personal feed EXECUTE is
  allowed for authenticated and denied for anonymous callers.
- Authenticated creator-profile verification UPDATE and premium verification
  INSERT are denied. Safe social-links UPDATE remains granted. The signup
  trigger definition assigns Listener; clients cannot invoke it as an RPC.
- `storage_requires_current_auth_user` is RESTRICTIVE, applies to authenticated
  callers for ALL operations, and checks the current-account helper in both
  USING and WITH CHECK. Helper execution is authenticated-only.
- The pending topic protection is still needed: authenticated raw
  `search_trends` SELECT remains granted.

Read-only SQL smoke calls returned 15 category rows, 2 language rows, a 2-row
creator sample and an array-shaped featured-collections response. Anonymous
EXECUTE remains granted for public category and featured-collection RPCs. Only
counts/types and catalog permissions were inspected; no account/search/media
records were exported. SQL calls do not establish actual signup, PostgREST,
Storage HTTP or Realtime transport acceptance. Controlled-account checks remain
part of release acceptance.

## Advisor result and remaining release work

The post-change security advisor returned **139 WARN findings, 0 ERROR**:

- 1 [extension in public](https://supabase.com/docs/guides/database/database-linter?lint=0014_extension_in_public).
- 19 [anonymous-callable SECURITY DEFINER](https://supabase.com/docs/guides/database/database-linter?lint=0028_anon_security_definer_function_executable).
- 118 [authenticated-callable SECURITY DEFINER](https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable).
- 1 [leaked-password protection disabled](https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection).

Callable-function warnings require individual permission/query review; the
count alone does not establish a vulnerability. The declined topic patch and
the four coordinated payment/comment/Scripture migrations remain unapplied.
Creator coin-credit payout safeguards are in the reviewed branch, pending that
coordinated release. See the [complete audit and remaining acceptance
criteria](FULL_APP_AUDIT_2026-11-10.md), including the historic public recording
draft, real host/listener and provider tests, hosting and licensed media.
