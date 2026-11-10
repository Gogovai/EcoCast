# Creator and Storage authorization regressions

Run from the repository root:

```sh
python3 flutter/supabase/scripts/run_authorization_regressions.py --prove-before
```

Docker, Python 3, and curl are required. The runner starts a disposable PostgreSQL
17 container without a published port or network, and removes it on completion.
It downloads pgTAP 1.3.4 from its pinned source URL, verifies SHA-256, and applies
the same version/OS substitutions as upstream's Makefile. No hosted database,
Supabase login, or application credentials are used.

To reuse a local PostgreSQL container when disk space is limited:

```sh
python3 flutter/supabase/scripts/run_authorization_regressions.py \
  --container ecocast-security-audit --prove-before --reapply
```

That option creates and drops a randomly named database. The container must be
local, have `psql`, and permit `postgres` to create test databases.

The harness loads the actual signup, creator activation, account deletion,
premium badge, and Storage policy definitions from the repository's migration
files. It models Supabase Auth/Storage platform primitives and the unrelated
media reference tables needed by those policies. This is a targeted SQL security
test, not a full Supabase migration-chain or Storage HTTP integration test.

Verified on PostgreSQL 17:

- Original definitions: 12 creator and 10 Storage assertions fail, demonstrating
  the reported privilege bypasses.
- Hardened definitions: all 26 creator, 28 Storage, and 5 existing premium badge
  lifecycle assertions pass.

The Storage test deletes the account through `delete_account()` and reuses the
same JWT claims. It checks private reads and uploads, updates and deletes,
cross-owner isolation, and positive owner, subscriber, reviewer, public, and
service-role access. All fixtures are rolled back. The migration governs future
authorized Storage requests; URLs signed before account deletion retain their
existing expiration.

These SQL tests can also run against a complete local Supabase database with pgTAP
installed. Never run fixture-writing tests against production.

The discovery and topic regressions use a separate lightweight SQL harness:

```sh
ECOCAST_TEST_CONTAINER=ecocast-security-audit ECOCAST_TEST_RERUN_MIGRATIONS=1 \
  bash flutter/supabase/scripts/test_discovery_security.sh
```

With `ECOCAST_TEST_CONTAINER` omitted, that script starts and removes its own
PostgreSQL container. A reused container gets a randomly named database which
is dropped on exit. `ECOCAST_TEST_RERUN_MIGRATIONS=1` checks migration reapplication.
The fixture mirrors the production podcast column grants and current function
return shapes; it models unrelated tables and Supabase Auth primitives.

Verified on PostgreSQL 17: all 48 assertions and two explicit unauthorized cache
mutation checks pass. Coverage includes contact-field allowlists, cache poison
and stale visibility checks, public category/language/creator/profile totals,
aggregated search suggestions, denied raw-search reads, and topic lifecycle
changes across show/episode publication, privacy, tags, parent moves and deletion.
The topic rebuild also removes historical private-only names. No fixture is
written to a hosted database; SQL tests roll back and the harness drops its DB.

The targeted harness does not replace a complete historical Supabase migration
replay, Storage HTTP testing, or Realtime transport testing. Existing signed URLs
retain their expiration. Revoking raw-search table reads also stops its raw
Realtime row events; public search trends remain available through the aggregate
RPC and refresh when its provider is invalidated or rebuilt.

The comment owners also verified these isolated PostgreSQL suites:

```sh
ECOCAST_TEST_CONTAINER=ecocast-audit-postgres \
  bash flutter/supabase/scripts/test_live_comment_security.sh
ECOCAST_TEST_CONTAINER=ecocast-audit-postgres \
  bash flutter/supabase/scripts/test_episode_comment_security.sh
```

Each runner creates and drops a random local database and uses no hosted
credentials. The live suite passed 39 assertions covering actor authorization,
moderation tombstones, pinning and muting. The episode suite passed 18 assertions
covering standalone episode ownership, public author profiles, feed bounds and
anonymous denial. See those owners' review notes for full comment release scope.
