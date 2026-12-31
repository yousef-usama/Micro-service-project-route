#!/usr/bin/env bash
# Runs a command up to 3 times, for registry calls that fail now and then.
set -uo pipefail
for attempt in 1 2 3; do
  "$@" && exit 0
  code=$?
  echo "attempt $attempt failed with exit code $code: $1 ${2:-}" >&2
  [ "$attempt" = 3 ] || sleep "${RETRY_DELAY:-15}"
done
exit "$code"
