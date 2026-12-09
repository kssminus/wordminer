#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."

container="$(docker run --pull=never --rm --detach --network none \
  -e POSTGRES_HOST_AUTH_METHOD=trust "${WORDMINER_TEST_POSTGRES_IMAGE:-postgres:17-alpine}")"
trap 'docker rm -f "$container" >/dev/null 2>&1 || true' EXIT
psql_test() { docker exec -i "$container" psql -X -v ON_ERROR_STOP=1 -U postgres "$@"; }
for ((i=0; i<30; i++)); do
  if psql_test -Atc "select 1 from pg_database where datname = 'postgres'" >/dev/null 2>&1 &&
     docker exec "$container" pg_isready -h 127.0.0.1 -U postgres >/dev/null 2>&1; then break; fi
  sleep 1
done

psql_test -q -c 'create role anon nologin; create role authenticated nologin; create role service_role nologin bypassrls;'
for file in supabase/migrations/*.sql; do psql_test -q < "$file"; done
psql_test -q < tests/ranked-quiz.sql

# Independent connections submit the same attempt and hold the winner's
# transaction open long enough for the other connection to contend with it.
run_submission() {
  local alias="$1" payload_column="$2" proof_digit="$3"
  psql_test -Aqt -c "begin; select public.wordminer_leaderboard(
    'submit', $payload_column, session_hash, repeat('$proof_digit',64)
    ) from wordminer_test_concurrency where alias = '$alias'; select pg_sleep(1); commit;"
}
run_race() {
  run_submission "$1" payload f & first=$!
  run_submission "$1" "$2" e & second=$!
  wait "$first" || return 1
  wait "$second" || return 1
}
sequence_before="$(psql_test -Aqt -c 'select last_value from wordminer_private.attainment_order;')"
exact="$(run_race parallelexact payload)"
if [[ "$(printf '%s\n' "$exact" | awk '/"ok": true, "score": 10, "total": 10/{n++} END{print n+0}')" != "2" ]]; then
  printf 'Exact concurrent submissions returned different results: %s\n' "$exact" >&2
  exit 1
fi
different="$(run_race paralleldistinct wrong_payload)"
if [[ "$(printf '%s\n' "$different" | awk '/"ok": true/{n++} END{print n+0}')" != "1" ||
      "$(printf '%s\n' "$different" | awk '/"error": "attempt_used"/{n++} END{print n+0}')" != "1" ]]; then
  printf 'Different concurrent submissions did not produce one grade and one conflict: %s\n' "$different" >&2
  exit 1
fi
write_check="$(psql_test -Aqt -c "
  select count(*) = 2 and bool_and(b.score = a.submitted_score and
      (select count(*) from wordminer_test_attempt_updates t where t.attempt_id = a.id) = 1)
    and (select last_value from wordminer_private.attainment_order) = $sequence_before + 2
  from wordminer_test_concurrency c join wordminer_private.attempts a on c.attempt_id = a.id
  join wordminer_private.bests b on b.owner_id = c.owner_id and b.course = a.course;")"
if [[ "$write_check" != "t" ]]; then
  echo 'Expected just one attempt write and one best write per race' >&2
  exit 1
fi
echo 'Concurrent identical submissions returned the same grade, and different answers returned attempt_used; each race scored once.'
