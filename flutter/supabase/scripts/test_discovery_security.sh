#!/usr/bin/env bash
# Execute only against a disposable local PostgreSQL container; never a hosted DB.
set -euo pipefail
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
supabase_dir="$(cd -- "$script_dir/.." && pwd)"
container_name="${ECOCAST_TEST_CONTAINER:-ecocast-discovery-test-${RANDOM}-$$}"
test_database="ecocast_discovery_${RANDOM}_$$"
if [[ -z "${ECOCAST_TEST_CONTAINER:-}" ]]; then
  docker run --rm --detach --network none --name "$container_name" \
    -e POSTGRES_HOST_AUTH_METHOD=trust postgres:17-alpine >/dev/null
  trap 'docker rm --force "$container_name" >/dev/null 2>&1 || true' EXIT
  for attempt in {1..100}; do
    if docker exec "$container_name" pg_isready -U postgres >/dev/null 2>&1; then break; fi
    sleep 0.2
  done
else
  # Reuse a local harness on small development disks, but isolate all data/DDL.
  trap 'docker exec "$container_name" dropdb -U postgres --if-exists "$test_database" >/dev/null 2>&1 || true' EXIT
fi
docker exec "$container_name" createdb -U postgres "$test_database"
run_sql() { docker exec -i "$container_name" psql -U postgres -d "$test_database" -v ON_ERROR_STOP=1 -X "$@"; }
run_sql < "$supabase_dir/tests/fixtures/discovery_bootstrap.sql" >/dev/null
for migration in \
  20261018061959_aggregate_public_trending_searches.sql \
  20261109170113_protect_personal_feed_and_discovery_aggregates.sql \
  20261109171228_protect_public_topic_aggregates.sql; do
  run_sql < "$supabase_dir/migrations/$migration" >/dev/null
  # The pending files must be safe to reapply after a failed transaction/review.
  if [[ "${ECOCAST_TEST_RERUN_MIGRATIONS:-0}" == 1 ]]; then
    run_sql < "$supabase_dir/migrations/$migration" >/dev/null
  fi
done
run_sql < "$supabase_dir/tests/discovery_authorization_test.sql"
