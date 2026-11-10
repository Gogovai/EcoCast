#!/usr/bin/env bash
# Disposable local PostgreSQL only; never connects to a hosted project.
set -euo pipefail
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
supabase_dir="$(cd -- "$script_dir/.." && pwd)"
container_name="${ECOCAST_TEST_CONTAINER:-ecocast-episode-comments-test-${RANDOM}-$$}"
database_name="ecocast_episode_comments_${RANDOM}_$$"
if [[ -z "${ECOCAST_TEST_CONTAINER:-}" ]]; then
  docker run --rm --detach --network none --name "$container_name" \
    -e POSTGRES_HOST_AUTH_METHOD=trust postgres:17-alpine >/dev/null
  trap 'docker rm --force "$container_name" >/dev/null 2>&1 || true' EXIT
else
  trap 'docker exec "$container_name" dropdb -U postgres --if-exists "$database_name" >/dev/null 2>&1 || true' EXIT
fi
for attempt in {1..100}; do
  if docker exec "$container_name" pg_isready -U postgres >/dev/null 2>&1; then break; fi
  sleep 0.2
done
docker exec "$container_name" createdb -U postgres "$database_name"
run_sql() { docker exec -i "$container_name" psql -U postgres -d "$database_name" -v ON_ERROR_STOP=1 -X "$@"; }
run_sql < "$supabase_dir/tests/fixtures/episode_comments_bootstrap.sql" >/dev/null
run_sql < "$supabase_dir/migrations/20261110030153_secure_episode_comment_moderation.sql" >/dev/null
run_sql < "$supabase_dir/tests/episode_comment_authorization_test.sql"
