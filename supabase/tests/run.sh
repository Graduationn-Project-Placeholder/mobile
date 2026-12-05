#!/bin/sh
# Builds a fresh test database, applies the Supabase stub, every migration in
# order and the tariff seed, then runs every *_test.sql file. Exits non-zero if
# any step fails. Run it from the repository root; connection settings come
# from the usual PG* variables. An optional argument runs only the test files
# whose name contains it.
#   docker compose -f docker-compose.test.yml run --rm sql
#   docker compose -f docker-compose.test.yml run --rm sql daily_checks
set -eu

if [ ! -d supabase/migrations ]; then
  echo "Run this from the repository root." >&2
  exit 2
fi

DB="${TEST_DATABASE:-ecowatt_test}"
ONLY="${1:-}"
PSQL="psql -X -q -v ON_ERROR_STOP=1"

$PSQL -d postgres -c "drop database if exists $DB" -c "create database $DB"
export PGDATABASE="$DB"

# Setup prints warnings and errors only; the tests print every check.
echo "== setup: Supabase stub"
PGOPTIONS="-c client_min_messages=error" $PSQL -f supabase/tests/setup/supabase_stub.sql
for m in supabase/migrations/*.sql; do
  echo "== migration: $m"
  PGOPTIONS="-c client_min_messages=warning" $PSQL -f "$m"
done
echo "== seed: tariff"
PGOPTIONS="-c client_min_messages=warning" $PSQL -f supabase/seed/tariff_brackets_egyptera_april2026.sql

failed=""
for t in supabase/tests/*"$ONLY"*_test.sql; do
  echo "== test: $t"
  if ! $PSQL -o /dev/null -f "$t"; then
    failed="$failed $t"
  fi
done

if [ -n "$failed" ]; then
  echo "FAILED:$failed"
  exit 1
fi
echo "All SQL tests passed."
