#!/bin/sh
# Formats, lints, type-checks and tests the Edge Functions. Same steps in CI.
#   docker compose -f docker-compose.test.yml run --rm deno
#   docker compose -f docker-compose.test.yml run --rm deno detect   (only test files matching "detect")
set -eu
cd "$(dirname "$0")"
ONLY="${1:-}"
deno fmt --check
deno lint
deno check */index.ts
if [ -n "$ONLY" ]; then
  deno test --no-prompt $(ls */*"$ONLY"*_test.ts)
else
  deno test --no-prompt
fi
